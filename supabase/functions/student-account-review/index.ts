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

    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) return reply({ error: "Administrator sign-in is required." }, 401);

    const caller = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
      global: { headers: { Authorization: authHeader } },
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: userData, error: userError } = await caller.auth.getUser();
    if (userError || !userData.user) return reply({ error: "Your administrator session is invalid or expired." }, 401);

    const admin = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: profile, error: profileError } = await admin
      .from("profiles").select("role").eq("id", userData.user.id).maybeSingle();
    if (profileError) throw profileError;
    if (profile?.role !== "admin") return reply({ error: "Only an authorised school administrator can review requests." }, 403);

    const body = await req.json();
    const action = String(body.action ?? "list");
    if (action === "list") {
      const { data, error } = await admin
        .from("student_account_requests")
        .select("id, student_record_id, status, requested_at, students(student_id, admission_number, first_name, middle_name, surname, class_id, classes(class_name, arm))")
        .eq("status", "pending")
        .order("requested_at", { ascending: true });
      if (error) throw error;
      return reply({ success: true, requests: data ?? [] });
    }

    const requestId = String(body.request_id ?? "");
    if (!requestId || !["approve", "reject"].includes(action)) {
      return reply({ error: "Choose a valid request and review action." }, 400);
    }

    const { data: request, error: requestError } = await admin
      .from("student_account_requests")
      .select("id, student_record_id, auth_user_id, status, students(first_name, middle_name, surname, status)")
      .eq("id", requestId).maybeSingle();
    if (requestError) throw requestError;
    if (!request || request.status !== "pending" || !request.auth_user_id) {
      return reply({ error: "This pending request could not be found. Refresh the list." }, 404);
    }
    const student = Array.isArray(request.students) ? request.students[0] : request.students;
    if (!student || student.status !== "active") return reply({ error: "This student record is not active. Update the student record before approval." }, 409);

    if (action === "approve") {
      const fullName = [student.first_name, student.middle_name, student.surname].filter(Boolean).join(" ");
      const { error: profileWriteError } = await admin.from("profiles").upsert({
        id: request.auth_user_id,
        full_name: fullName,
        role: "student",
        student_record_id: request.student_record_id,
      }, { onConflict: "id" });
      if (profileWriteError) throw profileWriteError;

      const { error: approveError } = await admin.from("student_account_requests").update({
        status: "approved",
        reviewed_at: new Date().toISOString(),
        reviewed_by: userData.user.id,
        review_note: null,
      }).eq("id", request.id);
      if (approveError) {
        await admin.from("profiles").delete().eq("id", request.auth_user_id);
        throw approveError;
      }
      return reply({ success: true, message: "Student account approved. The student can now sign in." });
    }

    const { error: rejectError } = await admin.from("student_account_requests").update({
      status: "rejected",
      reviewed_at: new Date().toISOString(),
      reviewed_by: userData.user.id,
      review_note: "Rejected by school administrator.",
      auth_user_id: null,
    }).eq("id", request.id);
    if (rejectError) throw rejectError;
    const { error: deleteError } = await admin.auth.admin.deleteUser(request.auth_user_id);
    if (deleteError) console.error("Could not delete rejected auth user:", deleteError.message);
    return reply({ success: true, message: "Student account request rejected." });
  } catch (error) {
    console.error("student-account-review:", error);
    return reply({ error: "The account request could not be processed. Please try again." }, 500);
  }
});