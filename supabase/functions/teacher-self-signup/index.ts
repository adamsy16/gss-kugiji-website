import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "Method not allowed." });

  try {
    const url = Deno.env.get("SUPABASE_URL");
    let serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
    const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS");
    if (!serviceKey && secretKeysRaw) {
      try { serviceKey = JSON.parse(secretKeysRaw).default || ""; } catch (_) {}
    }
    if (!url || !serviceKey) {
      return reply(500, { error: "Secure server configuration is incomplete. Contact the school administrator." });
    }

    let body: Record<string, unknown>;
    try { body = await req.json(); } catch (_) { return reply(400, { error: "Invalid registration details." }); }

    const fullName = String(body.full_name || "").trim().replace(/\s+/g, " ");
    const email = String(body.email || "").trim().toLowerCase();
    const phone = String(body.phone || "").trim();
    const qualification = String(body.qualification || "").trim();
    const password = String(body.password || "");

    if (body.website) return reply(400, { error: "Registration could not be completed." });
    if (fullName.length < 3 || fullName.length > 120) return reply(400, { error: "Enter your full name (3 to 120 characters)." });
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254) return reply(400, { error: "Enter a valid email address." });
    if (password.length < 8 || password.length > 72) return reply(400, { error: "Your password must contain between 8 and 72 characters." });
    if (phone.length > 30 || qualification.length > 120) return reply(400, { error: "Please check the phone number or qualification field." });

    const admin = createClient(url, serviceKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    const { data: created, error: createError } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { full_name: fullName },
    });
    if (createError || !created.user) {
      return reply(409, { error: createError?.message || "Could not create this teacher account. Check the email address and try again." });
    }

    const userId = created.user.id;
    const employeeNumber = "GSS/STAFF/" + userId.replaceAll("-", "").slice(0, 8).toUpperCase();

    const { error: profileError } = await admin.from("profiles").insert({
      id: userId,
      full_name: fullName,
      role: "teacher",
      student_record_id: null,
    });
    if (profileError) {
      await admin.auth.admin.deleteUser(userId);
      return reply(500, { error: "The account could not be completed. Please try again." });
    }

    const { error: teacherError } = await admin.from("teachers").insert({
      profile_id: userId,
      employee_number: employeeNumber,
      phone: phone || null,
      qualification: qualification || null,
      status: "active",
    });
    if (teacherError) {
      await admin.auth.admin.deleteUser(userId);
      return reply(500, { error: "The teacher profile could not be completed. Please try again." });
    }

    return reply(200, {
      success: true,
      message: "Your GSS Kugiji teacher account has been created. You can now sign in.",
      teacher: { full_name: fullName, employee_number: employeeNumber, email },
    });
  } catch (error) {
    console.error("teacher-self-signup:", error);
    return reply(500, { error: "We could not complete registration. Please try again." });
  }
});