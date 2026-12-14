# GSS Kugiji — Secure database setup

This repository uses Supabase for student accounts and school records.

## 1. Create the database
1. Create a project at https://supabase.com/.
2. Choose a strong, unique database password and keep it private.
3. Open the project's **SQL Editor**.
4. Run `supabase/schema.sql` first. This creates the core school tables and Row Level Security (RLS) policies.
5. Run `supabase/student-portal-migration.sql` second. This adds student-to-account linking, class subjects, and student-only read access for their own biodata, examination results, attendance and student-facing announcements.\n6. Run `supabase/parent-portal-migration.sql` third. This adds parent accounts, links parents to their children, and grants parent access only to linked students' profiles, results and attendance.

## 2. Create the first administrator
1. In **Authentication → Users**, create the first administrator using an email address you control.
2. In SQL Editor, run the statement below after replacing the email and display name:
```sql
insert into public.profiles (id, full_name, role)
select id, 'School Administrator', 'admin'
from auth.users where email = 'YOUR_ADMIN_EMAIL';
```
The administrator account must be created through Supabase Authentication before the profile is inserted.

## 3. Connect the public student portal
1. Open **Project Settings → API** (or **Data API / API Keys**, depending on the dashboard version).
2. Copy the **Project URL** and the **publishable key** (or legacy **anon** key).
3. In the GitHub repository, open `student-portal.html`.
4. Near the bottom of the file, find `SUPABASE_URL` and `SUPABASE_ANON_KEY`. Replace the two placeholder strings with your Project URL and publishable/anon key.
5. Commit the change. The student sign-in form will then become available.

Only the publishable/anon key belongs in browser code. Never put a `service_role` or secret key in HTML, JavaScript, GitHub, or a public website.

## 4. Create and link a student account
For each student, the school administrator must:
1. Add the student's class record and biodata to `public.classes` and `public.students`.
2. Create an Authentication user for the student's email with a temporary password.
3. Insert or update that user's row in `public.profiles`, setting `role = 'student'` and `student_record_id` to the matching row ID from `public.students`.
4. Give the student their login email and temporary password privately, and require a password change after first sign-in.

Example linking statement (replace the example values):
```sql
update public.profiles
set student_record_id = (select id from public.students where student_id = 'STUDENT-ID'),
    full_name = 'Student Full Name',
    role = 'student'
where id = (select id from auth.users where email = 'student@example.com');
```

## 5. Add classes and subjects
- Add class/arm/year records to `public.classes`.
- Add subject names to `public.subjects`.
- Link each subject to a class using `public.class_subjects`.
- Enter each student's CA (out of 40) and examination score (out of 60) in `public.results`, with the correct academic year and term.

## 6. Create a parent account and link a child\n1. Create the parent's email/password account in **Authentication → Users**.\n2. Run the parent profile and `parent_student_links` examples at the bottom of `supabase/parent-portal-migration.sql`, replacing the sample name, email and Student ID.\n3. Give the parent their login details privately. The parent signs in at `parent-portal.html`.\n4. Repeat the link insert for each child belonging to that parent.\n\n## What students and parents can access
After the database is configured and their account is linked, students can securely view their own profile/biodata, class and allocated subjects, termly CA and examination results, printable/downloadable term report cards (use the browser print dialog and choose **Save as PDF**), and change their password. Students cannot read another student's profile or results under the supplied RLS policies.

## Important launch checks
- Test with one administrator account and two separate student accounts.
- Confirm Student A cannot view Student B's profile or results.
- Use fictional test records first; do not upload real student biodata until the access tests pass.
- Configure Supabase email/password policies and account recovery before issuing accounts.
- Back up the database and keep all administrator credentials private.
- The current student portal displays results and produces a printable report summary. A formally approved school report-card template, grading scale, class position, attendance summary, and promotion decision should be configured by the school before issuing official report cards.
