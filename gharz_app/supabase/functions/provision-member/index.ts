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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return new Response(JSON.stringify({ error: "Method not allowed" }), { status: 405, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const authHeader = req.headers.get("Authorization");

  if (!authHeader) {
    return new Response(JSON.stringify({ error: "احراز هویت لازم است" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  }

  const admin = createClient(supabaseUrl, serviceRoleKey);
  const accessToken = authHeader.replace(/^Bearer\s+/i, "");
  const { data: userData, error: userError } = await admin.auth.getUser(accessToken);

  if (userError || !userData.user) {
    return new Response(JSON.stringify({ error: "جلسه ورود معتبر نیست" }), { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  }

  const managerId = userData.user.id;
  const { data: managerMembership } = await admin
    .from("fund_members")
    .select("fund_id, role, status")
    .eq("user_id", managerId)
    .eq("status", "active")
    .in("role", ["manager", "accountant", "operator", "super_admin"])
    .limit(1)
    .maybeSingle();

  if (!managerMembership) {
    return new Response(JSON.stringify({ error: "حساب شما دسترسی مدیریت صندوق ندارد" }), { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  }

  const body = await req.json();
  const fullName = String(body.full_name ?? "").trim();
  const phone = normalizePhone(String(body.phone ?? ""));
  const nationalId = String(body.national_id ?? "").trim();
  const temporaryPassword = String(body.temporary_password ?? "");

  if (!fullName || !phone || temporaryPassword.length < 8) {
    return new Response(JSON.stringify({ error: "نام، شماره موبایل و رمز موقت حداقل ۸ کاراکتری لازم است" }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  }

  const { data: existingMember } = await admin
    .from("fund_members")
    .select("id")
    .eq("fund_id", managerMembership.fund_id)
    .eq("phone", phone)
    .maybeSingle();

  if (existingMember) {
    return new Response(JSON.stringify({ error: "این شماره قبلاً در صندوق ثبت شده است" }), { status: 409, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  }

  const loginEmail = phone.replace(/[^0-9]/g, "") + "@phone.gharz.invalid";
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email: loginEmail,
    password: temporaryPassword,
    email_confirm: true,
    user_metadata: { phone, full_name: fullName, must_change_password: true },
  });

  if (createError || !created.user) {
    return new Response(JSON.stringify({ error: createError?.message ?? "ساخت حساب عضو انجام نشد" }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  }

  const newUserId = created.user.id;
  const { error: profileError } = await admin.from("profiles").upsert({
    id: newUserId,
    phone,
    full_name: fullName,
    national_id: nationalId || null,
  });

  const { data: member, error: memberError } = await admin.from("fund_members").insert({
    fund_id: managerMembership.fund_id,
    user_id: newUserId,
    phone,
    full_name: fullName,
    national_id: nationalId || null,
    role: "member",
    status: "active",
    joined_at: new Date().toISOString(),
    must_change_password: true,
  }).select("id,full_name,phone").single();

  if (profileError || memberError) {
    await admin.auth.admin.deleteUser(newUserId);
    return new Response(JSON.stringify({ error: memberError?.message ?? profileError?.message ?? "ثبت عضو انجام نشد" }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  }

  return new Response(JSON.stringify({ member, temporary_password: temporaryPassword }), { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } });
});
