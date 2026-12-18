import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply({ error: "Method not allowed." }, 405);

  try {
    const { SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, SUPABASE_ANON_KEY } = Deno.env.toObject();
    if (!SUPABASE_URL || !SUPABASE_SERVICE_ROLE_KEY || !SUPABASE_ANON_KEY) {
      return reply({ error: "Server configuration is incomplete." }, 500);
    }

    const body = await req.json();
    const admissionNumber = String(body.admission_number ?? "").trim().toUpperCase();
    const password = String(body.password ?? "");
    if (!admissionNumber || !password) return reply({ error: "Enter your admission number and password." }, 400);

    const admin = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: student, error: studentError } = await admin
      .from("students")
      .select("id, status")
      .ilike("admission_number", admissionNumber)
      .maybeSingle();

    if (studentError) throw studentError;
    if (!student || String(student.status ?? "").trim().toLowerCase() !== "active") {
      return reply({ error: "Invalid sign-in details, or your account has not been approved." }, 401);
    }

    const { data: request, error: requestError } = await admin
      .from("student_account_requests")
      .select("status, auth_user_id")
      .eq("student_record_id", student.id)
      .maybeSingle();

    if (requestError) throw requestError;
    if (!request || request.status !== "approved" || !request.auth_user_id) {
      return reply({ error: "Your account is awaiting administrator approval, or it has not been approved." }, 403);
    }

    const internalEmail = `gss-${student.id}@students.invalid`;
    const auth = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: session, error: signInError } = await auth.auth.signInWithPassword({
      email: internalEmail,
      password,
    });

    if (signInError || !session.session) {
      return reply({ error: "Invalid sign-in details. Check your admission number and password." }, 401);
    }
    if (session.user.id !== request.auth_user_id) {
      await auth.auth.signOut();
      return reply({ error: "This account could not be verified. Contact the school administrator." }, 403);
    }

    return reply({
      success: true,
      session: {
        access_token: session.session.access_token,
        refresh_token: session.session.refresh_token,
        token_type: session.session.token_type,
        expires_in: session.session.expires_in,
        expires_at: session.session.expires_at,
      },
    });
  } catch (error) {
    console.error("student-login:", error);
    return reply({ error: "Sign-in could not be completed. Please try again later." }, 500);
  }
});