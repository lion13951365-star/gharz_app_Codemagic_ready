import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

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

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authHeader = req.headers.get("Authorization");
  if (!supabaseUrl || !serviceRoleKey || !authHeader) {
    return json({ error: "پیکربندی سرور یا احراز هویت کامل نیست" }, 401);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey);
  const accessToken = authHeader.replace(/^Bearer\s+/i, "");
  const { data: userData, error: userError } = await admin.auth.getUser(accessToken);
  if (userError || !userData.user) return json({ error: "جلسه ورود معتبر نیست" }, 401);

  const managerId = userData.user.id;
  const { data: managerMembership } = await admin
    .from("fund_members")
    .select("fund_id, role")
    .eq("user_id", managerId)
    .eq("status", "active")
    .in("role", ["manager", "super_admin"])
    .limit(1)
    .maybeSingle();

  if (!managerMembership) {
    return json({ error: "فقط مدیر صندوق می‌تواند مدیر دیگری ایجاد کند" }, 403);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "درخواست نامعتبر است" }, 400);
  }
  const fullName = String(body.full_name ?? "").trim();
  const phone = normalizePhone(String(body.phone ?? ""));
  const temporaryPassword = String(body.temporary_password ?? "");
  if (!fullName || phone.length < 8 || temporaryPassword.length < 8) {
    return json({ error: "نام، شماره موبایل و رمز موقت حداقل ۸ کاراکتری لازم است" }, 400);
  }

  const { data: existingMembership, error: lookupError } = await admin
    .from("fund_members")
    .select("id,user_id,role,status")
    .eq("fund_id", managerMembership.fund_id)
    .eq("phone", phone)
    .maybeSingle();

  if (lookupError) return json({ error: lookupError.message }, 400);
  if (existingMembership && !(existingMembership.user_id == null &&
      existingMembership.role === "manager" && existingMembership.status === "active")) {
    return json({ error: "این شماره قبلاً در صندوق ثبت شده است" }, 409);
  }

  const loginEmail = phone.replace(/[^0-9]/g, "") + "@phone.gharz.invalid";
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email: loginEmail,
    password: temporaryPassword,
    email_confirm: true,
    user_metadata: { phone, full_name: fullName, must_change_password: true },
  });
  if (createError || !created.user) {
    return json({ error: createError?.message ?? "ساخت حساب مدیر انجام نشد" }, 400);
  }

  const newUserId = created.user.id;
  const { error: profileError } = await admin.from("profiles").upsert({
    id: newUserId,
    phone,
    full_name: fullName,
  });

  let membershipError: { message: string } | null = null;
  if (existingMembership) {
    const { error } = await admin.from("fund_members")
      .update({ user_id: newUserId, full_name: fullName, must_change_password: true })
      .eq("id", existingMembership.id);
    membershipError = error;
  } else {
    const { error } = await admin.from("fund_members").insert({
      fund_id: managerMembership.fund_id,
      user_id: newUserId,
      phone,
      full_name: fullName,
      role: "manager",
      status: "active",
      joined_at: new Date().toISOString(),
      must_change_password: true,
    });
    membershipError = error;
  }

  if (profileError || membershipError) {
    await admin.auth.admin.deleteUser(newUserId);
    if (existingMembership) {
      await admin.from("fund_members").update({ user_id: null }).eq("id", existingMembership.id);
    }
    return json({ error: membershipError?.message ?? profileError?.message ?? "ثبت مدیر انجام نشد" }, 400);
  }

  return json({ manager: { full_name: fullName, phone }, must_change_password: true });
});
