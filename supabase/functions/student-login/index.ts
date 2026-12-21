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
    const admissionNumber = String(body.admission_number ?? body.student_id ?? "").trim();
    const enteredPassword = String(body.password ?? "");
    if (!admissionNumber || admissionNumber.length > 40 || !enteredPassword || enteredPassword.length > 128) {
      return reply({ error: "Enter your admission number and password." }, 400);
    }

    const admin = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    let studentQuery = await admin.from("students")
      .select("id,first_name,middle_name,surname,status,admission_number,student_id")
      .ilike("admission_number", admissionNumber).maybeSingle();

    if (!studentQuery.data && !studentQuery.error) {
      studentQuery = await admin.from("students")
        .select("id,first_name,middle_name,surname,status,admission_number,student_id")
        .ilike("student_id", admissionNumber).maybeSingle();
    }
    if (studentQuery.error) throw studentQuery.error;

    const student = studentQuery.data;
    const firstName = String(student?.first_name ?? "").trim();
    if (!student || String(student.status ?? "").trim().toLowerCase() !== "active" || !firstName) {
      return reply({ error: "Invalid sign-in details, or this student record is not active. Contact the school office." }, 401);
    }

    const { data: request, error: requestError } = await admin.from("student_account_requests")
      .select("id,status,auth_user_id")
      .eq("student_record_id", student.id)
      .maybeSingle();
    if (requestError) throw requestError;

    // An explicit administrator rejection remains final until the school changes it.
    if (request?.status === "rejected") {
      return reply({ error: "This portal account was not approved. Please contact the school office." }, 403);
    }

    let authUserId: string | null = request?.auth_user_id ?? null;
    let mustChangePassword = false;
    let createdNewUser = false;

    if (authUserId) {
      const { data: authData, error: authUserError } = await admin.auth.admin.getUserById(authUserId);
      if (authUserError || !authData.user) {
        return reply({ error: "Your student login is not available. Contact the school office." }, 403);
      }
      if (authData.user.user_metadata?.account_type !== "school_student") {
        return reply({ error: "This account could not be verified as a student account. Contact the school." }, 403);
      }
      mustChangePassword = authData.user.user_metadata?.must_change_password === true;
    } else {
      // Recover an already-linked student profile if an older request row is missing.
      const { data: existingProfile, error: profileLookupError } = await admin.from("profiles")
        .select("id,role")
        .eq("student_record_id", student.id)
        .maybeSingle();
      if (profileLookupError) throw profileLookupError;

      if (existingProfile) {
        if (existingProfile.role !== "student") {
          return reply({ error: "This student record is linked to another account. Contact the school administrator." }, 403);
        }
        authUserId = existingProfile.id;
        const { data: authData, error: authUserError } = await admin.auth.admin.getUserById(authUserId);
        if (authUserError || !authData.user || authData.user.user_metadata?.account_type !== "school_student") {
          return reply({ error: "Your student login is not available. Contact the school office." }, 403);
        }
        mustChangePassword = authData.user.user_metadata?.must_change_password === true;
      } else {
        // The school administrator has already created and activated this student record.
        // Provision the portal login automatically on the student's first sign-in.
        const internalEmail = `gss-${student.id}@students.invalid`;
        const internalPassword = `${firstName}-${student.id}-GSS!`;
        const { data: created, error: createError } = await admin.auth.admin.createUser({
          email: internalEmail,
          password: internalPassword,
          email_confirm: true,
          user_metadata: {
            account_type: "school_student",
            must_change_password: true,
            first_login_mode: "first_name",
          },
        });
        if (createError || !created.user) {
          console.error("student-login account creation:", createError?.message);
          return reply({ error: "Your first-time login could not be activated. Please try again or contact the school office." }, 409);
        }
        authUserId = created.user.id;
        createdNewUser = true;
        mustChangePassword = true;
      }
    }

    if (mustChangePassword && enteredPassword.trim().toLocaleLowerCase() !== firstName.toLocaleLowerCase()) {
      if (createdNewUser && authUserId) await admin.auth.admin.deleteUser(authUserId);
      return reply({ error: "For your first sign-in, use your registered first name as the temporary password." }, 401);
    }

    const fullName = [student.first_name, student.middle_name, student.surname].filter(Boolean).join(" ");
    const { error: profileWriteError } = await admin.from("profiles").upsert({
      id: authUserId,
      full_name: fullName,
      role: "student",
      student_record_id: student.id,
    }, { onConflict: "id" });

    if (profileWriteError) {
      if (createdNewUser && authUserId) await admin.auth.admin.deleteUser(authUserId);
      throw profileWriteError;
    }

    // A valid first-name sign-in automatically approves a pending portal request.
    // New accounts are recorded as approved immediately; no admin review is needed.
    if (!request) {
      const now = new Date().toISOString();
      const { error: requestWriteError } = await admin.from("student_account_requests").insert({
        student_record_id: student.id,
        auth_user_id: authUserId,
        status: "approved",
        requested_at: now,
        reviewed_at: now,
        reviewed_by: null,
        review_note: "Automatically activated at first sign-in for an active school student record.",
      });
      if (requestWriteError) {
        if (createdNewUser && authUserId) {
          await admin.from("profiles").delete().eq("id", authUserId);
          await admin.auth.admin.deleteUser(authUserId);
        }
        throw requestWriteError;
      }
    } else if (request.status === "pending" || !request.auth_user_id) {
      const { error: approveError } = await admin.from("student_account_requests").update({
        auth_user_id: authUserId,
        status: "approved",
        reviewed_at: new Date().toISOString(),
        reviewed_by: null,
        review_note: "Automatically approved at first sign-in for an active school student record.",
      }).eq("id", request.id);
      if (approveError) throw approveError;
    }

    const internalEmail = `gss-${student.id}@students.invalid`;
    const password = mustChangePassword ? `${firstName}-${student.id}-GSS!` : enteredPassword;
    const auth = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: session, error: signInError } = await auth.auth.signInWithPassword({
      email: internalEmail,
      password,
    });

    if (signInError || !session.session || session.user.id !== authUserId) {
      return reply({ error: "Invalid admission number or password. For first sign-in, use your registered first name." }, 401);
    }

    return reply({
      success: true,
      first_name: firstName,
      must_change_password: mustChangePassword,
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