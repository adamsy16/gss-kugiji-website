import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
function reply(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "Method not allowed." });
  const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return reply(401, { error: "Please sign in as an administrator." });
  const url = Deno.env.get("SUPABASE_URL");
  let serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  const raw = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (!serviceKey && raw) { try { serviceKey = JSON.parse(raw).default || ""; } catch (_) {} }
  if (!url || !serviceKey) return reply(500, { error: "Secure server configuration is incomplete." });
  const admin = createClient(url, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } });
  const { data: caller, error: authError } = await admin.auth.getUser(token);
  if (authError || !caller.user) return reply(401, { error: "Your session has expired. Sign in again." });
  const { data: callerProfile, error: callerProfileError } = await admin.from("profiles").select("role").eq("id", caller.user.id).maybeSingle();
  if (callerProfileError || callerProfile?.role !== "admin") return reply(403, { error: "Only a school administrator can manage teacher accounts." });
  let body: Record<string, unknown>;
  try { body = await req.json(); } catch (_) { return reply(400, { error: "Invalid request." }); }
  const action = String(body.action || "");
  const teacherId = String(body.teacher_id || "");
  if (!teacherId) return reply(400, { error: "Teacher record was not specified." });
  const { data: teacher, error: teacherError } = await admin.from("teachers").select("id,profile_id,employee_number,phone,qualification,status").eq("id", teacherId).maybeSingle();
  if (teacherError || !teacher) return reply(404, { error: "Teacher record was not found." });
  const { data: profile, error: profileError } = await admin.from("profiles").select("id,full_name,role").eq("id", teacher.profile_id).maybeSingle();
  if (profileError || !profile || profile.role !== "teacher") return reply(409, { error: "The linked teacher profile could not be verified." });
  const { data: authData, error: getUserError } = await admin.auth.admin.getUserById(teacher.profile_id);
  if (getUserError || !authData.user) return reply(404, { error: "The teacher login could not be found." });

  if (action === "get") {
    const { data: head } = await admin.from("class_teacher_assignments").select("class_id").eq("teacher_id", teacherId).maybeSingle();
    return reply(200, { success: true, teacher: { id: teacher.id, full_name: profile.full_name, email: authData.user.email || "", employee_number: teacher.employee_number, phone: teacher.phone || "", qualification: teacher.qualification || "", status: teacher.status, class_head_class_id: head?.class_id || "" } });
  }

  if (action === "update") {
    const full_name = String(body.full_name || "").trim();
    const email = String(body.email || "").trim().toLowerCase();
    const employee_number = String(body.employee_number || "").trim();
    const phone = String(body.phone || "").trim();
    const qualification = String(body.qualification || "").trim();
    const class_head_class_id = String(body.class_head_class_id || "").trim();
    if (!full_name || !email || !employee_number) return reply(400, { error: "Teacher name, email and staff number are required." });
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply(400, { error: "Enter a valid email address." });
    let selectedClass: {id:string; class_name:string} | null = null;
    if (class_head_class_id) {
      const { data: c, error: ce } = await admin.from("classes").select("id,class_name").eq("id", class_head_class_id).maybeSingle();
      if (ce || !c) return reply(400, { error: "The selected Class Head class is invalid." });
      selectedClass = c;
      const { data: occupied } = await admin.from("class_teacher_assignments").select("teacher_id").eq("class_id", class_head_class_id).maybeSingle();
      if (occupied && occupied.teacher_id !== teacherId) return reply(409, { error: "That class already has another Class Head. Choose a different class." });
    }
    const oldEmail = authData.user.email || "";
    const oldName = profile.full_name || "";
    const { error: authUpdateError } = await admin.auth.admin.updateUserById(teacher.profile_id, { email, email_confirm: true, user_metadata: { ...(authData.user.user_metadata || {}), full_name } });
    if (authUpdateError) return reply(409, { error: "The login email could not be updated: " + authUpdateError.message });
    const { error: profileUpdateError } = await admin.from("profiles").update({ full_name }).eq("id", teacher.profile_id);
    if (profileUpdateError) {
      await admin.auth.admin.updateUserById(teacher.profile_id, { email: oldEmail, email_confirm: true, user_metadata: { ...(authData.user.user_metadata || {}), full_name: oldName } });
      return reply(400, { error: "Could not save the teacher name: " + profileUpdateError.message });
    }
    const { error: staffUpdateError } = await admin.from("teachers").update({ employee_number, phone: phone || null, qualification: qualification || null }).eq("id", teacherId);
    if (staffUpdateError) {
      await admin.from("profiles").update({ full_name: oldName }).eq("id", teacher.profile_id);
      await admin.auth.admin.updateUserById(teacher.profile_id, { email: oldEmail, email_confirm: true, user_metadata: { ...(authData.user.user_metadata || {}), full_name: oldName } });
      return reply(409, { error: "Could not save teacher details: " + staffUpdateError.message });
    }
    const { data: currentHead } = await admin.from("class_teacher_assignments").select("id").eq("teacher_id", teacherId).maybeSingle();
    if (selectedClass) {
      let headResult;
      if (currentHead) headResult = await admin.from("class_teacher_assignments").update({ class_id: selectedClass.id }).eq("id", currentHead.id);
      else headResult = await admin.from("class_teacher_assignments").insert({ teacher_id: teacherId, class_id: selectedClass.id });
      if (headResult.error) return reply(409, { error: "Teacher details were saved, but the Class Head assignment was not changed: " + headResult.error.message });
    } else if (currentHead) {
      const { error: removeHeadError } = await admin.from("class_teacher_assignments").delete().eq("id", currentHead.id);
      if (removeHeadError) return reply(409, { error: "Teacher details were saved, but the old Class Head assignment could not be removed: " + removeHeadError.message });
    }
    return reply(200, { success: true, message: "Teacher details updated successfully." });
  }

  if (action === "deactivate") {
    if (teacher.status === "inactive") return reply(200, { success: true, message: "This teacher is already inactive." });
    const { error: statusError } = await admin.from("teachers").update({ status: "inactive" }).eq("id", teacherId);
    if (statusError) return reply(400, { error: "Could not deactivate the teacher record: " + statusError.message });
    const { error: banError } = await admin.auth.admin.updateUserById(teacher.profile_id, { ban_duration: "876000h" });
    if (banError) {
      await admin.from("teachers").update({ status: teacher.status }).eq("id", teacherId);
      return reply(400, { error: "The login could not be blocked, so the teacher status was restored: " + banError.message });
    }
    return reply(200, { success: true, message: "Teacher login deactivated. School history and account details have been retained for future reactivation." });
  }

  if (action === "reactivate") {
    if (teacher.status === "active") return reply(200, { success: true, message: "This teacher account is already active." });
    const { error: unbanError } = await admin.auth.admin.updateUserById(teacher.profile_id, { ban_duration: "none" });
    if (unbanError) return reply(400, { error: "The teacher login could not be restored: " + unbanError.message });
    const { error: statusError } = await admin.from("teachers").update({ status: "active" }).eq("id", teacherId);
    if (statusError) {
      await admin.auth.admin.updateUserById(teacher.profile_id, { ban_duration: "876000h" });
      return reply(400, { error: "The teacher status could not be restored: " + statusError.message });
    }
    return reply(200, { success: true, message: "Teacher account reactivated. The same email, login and historical school records are available again." });
  }
  return reply(400, { error: "Unsupported teacher account action." });
});