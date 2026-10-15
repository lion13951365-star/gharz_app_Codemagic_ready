import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-owner-recovery-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

const normalizePhone = (value: string) => {
  let phone = value.trim().replace(/[\s-]/g, "");
  const persian = "۰۱۲۳۴۵۶۷۸۹";
  const arabic = "٠١٢٣٤٥٦٧٨٩";
  for (let i = 0; i < 10; i++) {
    phone = phone.split(persian[i]).join(String(i));
    phone = phone.split(arabic[i]).join(String(i));
  }
  if (phone.startsWith("+98")) return phone;
  if (phone.startsWith("0")) return "+98" + phone.slice(1);
  return phone.startsWith("+") ? phone : "+98" + phone;
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const expectedSecret = Deno.env.get("PRIMARY_MANAGER_RESET_SECRET");
  const suppliedSecret = req.headers.get("x-owner-recovery-secret");
  if (!expectedSecret || !suppliedSecret || suppliedSecret.length !== expectedSecret.length ||
      suppliedSecret !== expectedSecret) {
    return json({ error: "دسترسی بازیابی معتبر نیست" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) return json({ error: "پیکربندی سرور کامل نیست" }, 500);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "درخواست نامعتبر است" }, 400);
  }

  const phone = normalizePhone(String(body.phone ?? ""));
  const password = String(body.password ?? "");
  const fullName = String(body.full_name ?? "مدیر اصلی صندوق").trim() || "مدیر اصلی صندوق";
  if (phone.replace(/\D/g, "").length < 10 || password.length < 8) {
    return json({ error: "شماره معتبر و رمز حداقل ۸ کاراکتری لازم است" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const loginEmail = phone.replace(/\D/g, "") + "@phone.gharz.invalid";

  // Reuse the existing account linked to this phone when possible, so historical
  // rows and the user's identity remain stable. Otherwise reuse its synthetic
  // login email or create a new auth account.
  const { data: profile, error: profileLookupError } = await admin
    .from("profiles").select("id").eq("phone", phone).maybeSingle();
  if (profileLookupError) return json({ error: "بررسی حساب قبلی انجام نشد", diagnostic: profileLookupError.message, code: profileLookupError.code }, 500);

  let userId: string | null = profile?.id ?? null;
  if (!userId) {
    const { data: users, error: usersError } = await admin.auth.admin.listUsers({ page: 1, perPage: 1000 });
    if (usersError) return json({ error: "بررسی حساب ورود انجام نشد" }, 500);
    const existing = users.users.find((u) => (u.email ?? "").toLowerCase() === loginEmail.toLowerCase());
    userId = existing?.id ?? null;
  }

  if (userId) {
    const { error } = await admin.auth.admin.updateUserById(userId, {
      email: loginEmail,
      password,
      email_confirm: true,
      user_metadata: { phone, full_name: fullName, must_change_password: false },
    });
    if (error) return json({ error: "بازیابی حساب ورود انجام نشد" }, 409);
  } else {
    const { data, error } = await admin.auth.admin.createUser({
      email: loginEmail,
      password,
      email_confirm: true,
      user_metadata: { phone, full_name: fullName, must_change_password: false },
    });
    if (error || !data.user) return json({ error: "ساخت حساب مدیر اصلی انجام نشد" }, 409);
    userId = data.user.id;
  }

  const { error: saveProfileError } = await admin.from("profiles").upsert({
    id: userId, phone, full_name: fullName,
  });
  if (saveProfileError) return json({ error: "ثبت مشخصات مدیر اصلی انجام نشد" }, 409);

  const { data: result, error: takeoverError } = await admin.rpc("reset_primary_manager", {
    target_user_id: userId,
    target_phone: phone,
    target_full_name: fullName,
  });
  if (takeoverError) {
    return json({ error: takeoverError.message || "انتقال مدیریت انجام نشد" }, 409);
  }

  // This is an explicitly authorized pre-launch reset: remove every other
  // test auth account after the clean fund and primary-manager membership exist.
  let deletedTestAccounts = 0;
  // Always read page 1 again after deletions so pagination shifts cannot skip
  // accounts. Stop only once the target manager is the sole remaining user.
  for (let pass = 0; pass < 1000; pass++) {
    const { data: users, error: usersError } = await admin.auth.admin.listUsers({
      page: 1,
      perPage: 1000,
    });
    if (usersError) {
      return json({
        error: "مدیر اصلی ساخته شد، اما پاک‌سازی حساب‌های آزمایشی کامل نشد",
        success: true,
      }, 500);
    }

    const otherUsers = users.users.filter((user) => user.id !== userId);
    if (otherUsers.length === 0) break;

    for (const user of otherUsers) {
      const { error: deleteError } = await admin.auth.admin.deleteUser(user.id);
      if (deleteError) {
        return json({
          error: "مدیر اصلی ساخته شد، اما حذف همه حساب‌های آزمایشی کامل نشد",
          success: true,
          deleted_test_accounts: deletedTestAccounts,
        }, 500);
      }
      deletedTestAccounts++;
    }
  }

  return json({
    success: true,
    phone,
    role: "super_admin",
    funds_updated: result,
    deleted_test_accounts: deletedTestAccounts,
  });
});
