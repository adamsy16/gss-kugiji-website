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
    const { SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY } = Deno.env.toObject();
    if (!SUPABASE_URL || !SUPABASE_SERVICE_ROLE_KEY) {
      return reply({ error: "Server configuration is incomplete." }, 500);
    }

    const admin = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    const body = await req.json();
    const admissionNumber = String(body.admission_number ?? "").trim().toUpperCase();
    const password = String(body.password ?? "");
    const confirmation = String(body.confirm_password ?? "");

    if (!admissionNumber || !password || !confirmation) {
      return reply({ error: "Enter your admission number and both password fields." }, 400);
    }
    if (password.length < 8) return reply({ error: "Your password must contain at least 8 characters." }, 400);
    if (password !== confirmation) return reply({ error: "The passwords do not match." }, 400);

    const { data: student, error: studentError } = await admin
      .from("students")
      .select("id, first_name, middle_name, surname, admission_number, status")
      .ilike("admission_number", admissionNumber)
      .maybeSingle();

    if (studentError) throw studentError;
    if (!student || String(student.status ?? "").trim().toLowerCase() !== "active") {
      return reply({ error: "We could not verify an active student record with those details. Please contact the school office." }, 404);
    }

    const { data: existing, error: requestError } = await admin
      .from("student_account_requests")
      .select("id, status, auth_user_id")
      .eq("student_record_id", student.id)
      .maybeSingle();

    if (requestError) throw requestError;
    if (existing && existing.status !== "rejected") {
      return reply({ error: existing.status === "approved"
        ? "An account has already been approved for this student. Please sign in."
        : "An account request has already been submitted. Please wait for administrator approval." }, 409);
    }

    const internalEmail = `gss-${student.id}@students.invalid`;
    const { data: created, error: createError } = await admin.auth.admin.createUser({
      email: internalEmail,
      password,
      email_confirm: true,
      user_metadata: { account_type: "school_student" },
    });
    if (createError) throw createError;

    const fullName = [student.first_name, student.middle_name, student.surname].filter(Boolean).join(" ");
    const requestPayload = {
      student_record_id: student.id,
      auth_user_id: created.user.id,
      status: "pending",
      requested_at: new Date().toISOString(),
      reviewed_at: null,
      reviewed_by: null,
      review_note: null,
    };

    const write = existing
      ? await admin.from("student_account_requests").update(requestPayload).eq("id", existing.id)
      : await admin.from("student_account_requests").insert(requestPayload);

    if (write.error) {
      await admin.auth.admin.deleteUser(created.user.id);
      throw write.error;
    }

    return reply({
      success: true,
      message: `Your account request has been submitted for ${fullName}. It is pending administrator approval. You can sign in after the school approves it.`,
    });
  } catch (error) {
    console.error("student-signup:", error);
    return reply({ error: "We could not submit your request. Please try again or contact the school administrator." }, 500);
  }
});