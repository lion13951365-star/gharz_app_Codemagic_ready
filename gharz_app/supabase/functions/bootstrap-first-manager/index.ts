import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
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

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return json({ error: "پیکربندی سرور کامل نیست" }, 500);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "درخواست نامعتبر است" }, 400);
  }

  const phone = normalizePhone(String(body.phone ?? ""));
  const password = String(body.password ?? "");
  const fullName = String(body.full_name ?? "مدیر صندوق").trim() || "مدیر صندوق";
  if (phone.replace(/\D/g, "").length < 10 || password.length < 8) {
    return json({ error: "شماره موبایل معتبر و رمز حداقل ۸ کاراکتری لازم است" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const loginEmail = phone.replace(/\D/g, "") + "@phone.gharz.invalid";

  // First-manager setup is deliberately allowed only while no active manager
  // exists. The database RPC repeats this check under an advisory lock.
  const { data: existingManagers, error: managerLookupError } = await admin
    .from("fund_members")
    .select("id")
    .in("role", ["manager", "super_admin"])
    .eq("status", "active")
    .not("user_id", "is", null)
    .limit(1);

  if (managerLookupError) return json({ error: "بررسی وضعیت صندوق انجام نشد" }, 500);
  if (existingManagers && existingManagers.length > 0) {
    return json({ error: "سامانه قبلاً مدیر دارد؛ حساب مدیر جدید باید توسط مدیر فعلی ساخته شود" }, 409);
  }

  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email: loginEmail,
    password,
    email_confirm: true,
    user_metadata: { phone, full_name: fullName, must_change_password: false },
  });
  if (createError || !created.user) {
    return json({ error: "ساخت حساب انجام نشد؛ اگر قبلاً ثبت‌نام کرده‌اید از بخش ورود استفاده کنید" }, 409);
  }

  const { error: bootstrapError } = await admin.rpc("bootstrap_first_manager", {
    target_user_id: created.user.id,
    target_phone: phone,
    target_full_name: fullName,
    target_fund_name: String(body.fund_name ?? "صندوق همدلی"),
    target_monthly_share: 0,
  });

  if (bootstrapError) {
    await admin.auth.admin.deleteUser(created.user.id);
    return json({ error: bootstrapError.message }, 409);
  }

  return json({ created: true, phone, role: "manager" });
});
