-- GSS KUGIJI COMPLETE DATABASE INITIAL SETUP
-- For a new/empty Supabase project only. Run this file ONCE.
-- Includes core school schema, student portal, teacher portal,
-- student account requests, and private passport photo storage.
-- Do not run if any of these migrations have already been applied.

-- ============================================================
-- SOURCE: supabase/schema.sql
-- ============================================================
-- GSS Kugiji school management database
-- Run this file in Supabase SQL Editor after creating your Supabase project.
-- Row Level Security is enabled on every school-data table.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  role text not null default 'student' check (role in ('admin','teacher','student')),
  created_at timestamptz not null default now()
);

create table if not exists public.classes (
  id uuid primary key default gen_random_uuid(),
  class_name text not null,
  arm text not null default 'A',
  academic_year text not null,
  created_at timestamptz not null default now(),
  unique (class_name, arm, academic_year)
);

create table if not exists public.students (
  id uuid primary key default gen_random_uuid(),
  student_id text not null unique,
  admission_number text not null unique,
  first_name text not null,
  middle_name text,
  surname text not null,
  gender text check (gender in ('Male','Female','Other')),
  date_of_birth date,
  class_id uuid references public.classes(id) on delete set null,
  guardian_name text,
  guardian_phone text,
  address text,
  status text not null default 'active' check (status in ('active','transferred','graduated','withdrawn')),
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id)
);

create table if not exists public.attendance (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  attendance_date date not null,
  status text not null check (status in ('present','absent','late','excused')),
  note text,
  marked_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  unique (student_id, attendance_date)
);

create table if not exists public.results (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  academic_year text not null,
  term text not null check (term in ('First Term','Second Term','Third Term')),
  subject text not null,
  ca_score numeric(5,2) not null default 0 check (ca_score between 0 and 40),
  exam_score numeric(5,2) not null default 0 check (exam_score between 0 and 60),
  teacher_comment text,
  entered_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  unique (student_id, academic_year, term, subject)
);

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  message text not null,
  audience text not null default 'all' check (audience in ('all','students','staff','parents')),
  published boolean not null default false,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists students_class_id_idx on public.students(class_id);
create index if not exists attendance_date_idx on public.attendance(attendance_date);
create index if not exists results_student_term_idx on public.results(student_id, academic_year, term);

-- Helper function: checks the signed-in user's role without exposing profile data.
create or replace function public.is_school_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  );
$$;

alter table public.profiles enable row level security;
alter table public.classes enable row level security;
alter table public.students enable row level security;
alter table public.attendance enable row level security;
alter table public.results enable row level security;
alter table public.announcements enable row level security;

-- Users can view their own profile; administrators can view/manage profiles.
drop policy if exists "profile_read_self_or_admin" on public.profiles;
create policy "profile_read_self_or_admin" on public.profiles
for select to authenticated
using (id = (select auth.uid()) or public.is_school_admin());

drop policy if exists "profile_admin_manage" on public.profiles;
create policy "profile_admin_manage" on public.profiles
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "classes_admin_only" on public.classes;
create policy "classes_admin_only" on public.classes
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "students_admin_only" on public.students;
create policy "students_admin_only" on public.students
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "attendance_admin_only" on public.attendance;
create policy "attendance_admin_only" on public.attendance
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "results_admin_only" on public.results;
create policy "results_admin_only" on public.results
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "announcements_read_published" on public.announcements;
create policy "announcements_read_published" on public.announcements
for select to authenticated
using (published = true or public.is_school_admin());

drop policy if exists "announcements_admin_manage" on public.announcements;
create policy "announcements_admin_manage" on public.announcements
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

-- IMPORTANT: After creating your first administrator in Supabase Authentication,
-- add their profile manually in the SQL Editor. Replace the email and name:
-- insert into public.profiles (id, full_name, role)
-- select id, 'School Administrator', 'admin'
-- from auth.users where email = 'YOUR_ADMIN_EMAIL';
--
-- Never put a Supabase service_role key in website files.
-- The anon/publishable key is designed for browser use when RLS policies are correct.


-- ============================================================
-- SOURCE: supabase/student-portal-migration.sql
-- ============================================================
-- GSS Kugiji student portal activation migration
-- Run AFTER supabase/schema.sql in the Supabase SQL Editor.
-- This migration adds student self-service access without exposing other students' records.

alter table public.students
  add column if not exists email text,
  add column if not exists phone text,
  add column if not exists nationality text,
  add column if not exists nin text,
  add column if not exists passport_url text;

alter table public.profiles
  add column if not exists student_record_id uuid unique
  references public.students(id) on delete set null;

create table if not exists public.subjects (
  id uuid primary key default gen_random_uuid(),
  subject_name text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.class_subjects (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique(class_id, subject_id)
);

create index if not exists profiles_student_record_idx
  on public.profiles(student_record_id);
create index if not exists class_subjects_class_idx
  on public.class_subjects(class_id);

alter table public.subjects enable row level security;
alter table public.class_subjects enable row level security;

-- Students can read only their own student biodata. Admins retain full management.
drop policy if exists "students_read_self_or_admin" on public.students;
create policy "students_read_self_or_admin" on public.students
for select to authenticated
using (
  public.is_school_admin()
  or exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid())
      and p.student_record_id = students.id
      and p.role = 'student'
  )
);

-- Students can read only their own class information.
drop policy if exists "classes_read_own_or_admin" on public.classes;
create policy "classes_read_own_or_admin" on public.classes
for select to authenticated
using (
  public.is_school_admin()
  or exists (
    select 1 from public.profiles p
    join public.students s on s.id = p.student_record_id
    where p.id = (select auth.uid())
      and p.role = 'student'
      and s.class_id = classes.id
  )
);

-- Students can read only their own examination records.
drop policy if exists "results_read_self_or_admin" on public.results;
create policy "results_read_self_or_admin" on public.results
for select to authenticated
using (
  public.is_school_admin()
  or exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid())
      and p.role = 'student'
      and p.student_record_id = results.student_id
  )
);

-- Subject catalogue and subject allocation are visible to signed-in users.
drop policy if exists "subjects_read_authenticated" on public.subjects;
create policy "subjects_read_authenticated" on public.subjects
for select to authenticated
using (true);
drop policy if exists "subjects_admin_manage" on public.subjects;
create policy "subjects_admin_manage" on public.subjects
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "class_subjects_read_own_or_admin" on public.class_subjects;
create policy "class_subjects_read_own_or_admin" on public.class_subjects
for select to authenticated
using (
  public.is_school_admin()
  or exists (
    select 1 from public.profiles p
    join public.students s on s.id = p.student_record_id
    where p.id = (select auth.uid())
      and p.role = 'student'
      and s.class_id = class_subjects.class_id
  )
);
drop policy if exists "class_subjects_admin_manage" on public.class_subjects;
create policy "class_subjects_admin_manage" on public.class_subjects
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

-- Attendance remains private to administrators until its student-facing policy is enabled.
-- Create a student's auth user in Supabase Authentication, then link it to a student:
-- update public.profiles
-- set student_record_id = (select id from public.students where student_id = 'STUDENT-ID'),
--     full_name = 'Student Full Name',
--     role = 'student'
-- where id = (select id from auth.users where email = 'student@example.com');
--
-- Use a unique email and a temporary password, then require the student to change it.
-- Never publish the service_role/secret key or place passwords in website source.


-- ============================================================
-- SOURCE: supabase/teacher-portal-migration.sql
-- ============================================================
-- GSS Kugiji Teacher Portal foundation
-- Run AFTER schema.sql and student-portal-migration.sql in Supabase SQL Editor.
-- This migration adds teacher records, class/subject assignments and scoped RLS.

create table if not exists public.teachers (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null unique references public.profiles(id) on delete cascade,
  employee_number text not null unique,
  phone text,
  qualification text,
  status text not null default 'active'
    check (status in ('active','inactive')),
  created_at timestamptz not null default now()
);

create table if not exists public.teacher_assignments (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid not null references public.teachers(id) on delete cascade,
  class_id uuid not null references public.classes(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete cascade,
  academic_year text not null,
  created_at timestamptz not null default now(),
  unique (teacher_id, class_id, subject_id, academic_year)
);

create index if not exists teacher_assignments_teacher_idx
  on public.teacher_assignments(teacher_id);
create index if not exists teacher_assignments_class_subject_idx
  on public.teacher_assignments(class_id, subject_id);

alter table public.teachers enable row level security;
alter table public.teacher_assignments enable row level security;

-- These SECURITY DEFINER helpers avoid policy recursion and expose only boolean checks.
create or replace function public.is_teacher_assigned_to_class(target_class_id uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.teachers t
    join public.teacher_assignments a on a.teacher_id = t.id
    join public.profiles p on p.id = t.profile_id
    where p.id = (select auth.uid())
      and p.role = 'teacher'
      and t.status = 'active'
      and a.class_id = target_class_id
  );
$$;

create or replace function public.is_teacher_assigned_to_subject(
  target_class_id uuid,
  target_subject text
)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.teachers t
    join public.teacher_assignments a on a.teacher_id = t.id
    join public.subjects s on s.id = a.subject_id
    join public.profiles p on p.id = t.profile_id
    where p.id = (select auth.uid())
      and p.role = 'teacher'
      and t.status = 'active'
      and a.class_id = target_class_id
      and lower(s.subject_name) = lower(target_subject)
  );
$$;

revoke all on function public.is_teacher_assigned_to_class(uuid) from public;
revoke all on function public.is_teacher_assigned_to_subject(uuid,text) from public;
grant execute on function public.is_teacher_assigned_to_class(uuid) to authenticated;
grant execute on function public.is_teacher_assigned_to_subject(uuid,text) to authenticated;

-- Administrators manage teacher records and assignments. Teachers see only their own.
drop policy if exists "teachers_admin_manage" on public.teachers;
create policy "teachers_admin_manage" on public.teachers
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "teachers_read_self_or_admin" on public.teachers;
create policy "teachers_read_self_or_admin" on public.teachers
for select to authenticated
using (profile_id = (select auth.uid()) or public.is_school_admin());

drop policy if exists "teacher_assignments_admin_manage" on public.teacher_assignments;
create policy "teacher_assignments_admin_manage" on public.teacher_assignments
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "teacher_assignments_read_own_or_admin" on public.teacher_assignments;
create policy "teacher_assignments_read_own_or_admin" on public.teacher_assignments
for select to authenticated
using (
  public.is_school_admin()
  or exists (
    select 1 from public.teachers t
    where t.id = teacher_assignments.teacher_id
      and t.profile_id = (select auth.uid())
      and t.status = 'active'
  )
);

-- Teachers can read only classes and students belonging to their assignments.
drop policy if exists "classes_read_assigned_teacher" on public.classes;
create policy "classes_read_assigned_teacher" on public.classes
for select to authenticated
using (public.is_teacher_assigned_to_class(id));

drop policy if exists "students_read_assigned_teacher" on public.students;
create policy "students_read_assigned_teacher" on public.students
for select to authenticated
using (class_id is not null and public.is_teacher_assigned_to_class(class_id));

drop policy if exists "class_subjects_read_assigned_teacher" on public.class_subjects;
create policy "class_subjects_read_assigned_teacher" on public.class_subjects
for select to authenticated
using (public.is_teacher_assigned_to_class(class_id));

-- Attendance: teachers may view, record and correct attendance only for assigned classes.
drop policy if exists "attendance_teacher_read_assigned" on public.attendance;
create policy "attendance_teacher_read_assigned" on public.attendance
for select to authenticated
using (
  exists (
    select 1 from public.students s
    where s.id = attendance.student_id
      and s.class_id is not null
      and public.is_teacher_assigned_to_class(s.class_id)
  )
);

drop policy if exists "attendance_teacher_insert_assigned" on public.attendance;
create policy "attendance_teacher_insert_assigned" on public.attendance
for insert to authenticated
with check (
  marked_by = (select auth.uid())
  and exists (
    select 1 from public.students s
    where s.id = attendance.student_id
      and s.class_id is not null
      and public.is_teacher_assigned_to_class(s.class_id)
  )
);

drop policy if exists "attendance_teacher_update_assigned" on public.attendance;
create policy "attendance_teacher_update_assigned" on public.attendance
for update to authenticated
using (
  exists (
    select 1 from public.students s
    where s.id = attendance.student_id
      and s.class_id is not null
      and public.is_teacher_assigned_to_class(s.class_id)
  )
)
with check (
  marked_by = (select auth.uid())
  and exists (
    select 1 from public.students s
    where s.id = attendance.student_id
      and s.class_id is not null
      and public.is_teacher_assigned_to_class(s.class_id)
  )
);

-- Results: teachers may view, enter and correct only their assigned class/subject results.
drop policy if exists "results_teacher_read_assigned" on public.results;
create policy "results_teacher_read_assigned" on public.results
for select to authenticated
using (
  exists (
    select 1 from public.students s
    where s.id = results.student_id
      and s.class_id is not null
      and public.is_teacher_assigned_to_subject(s.class_id, results.subject)
  )
);

drop policy if exists "results_teacher_insert_assigned" on public.results;
create policy "results_teacher_insert_assigned" on public.results
for insert to authenticated
with check (
  entered_by = (select auth.uid())
  and exists (
    select 1 from public.students s
    where s.id = results.student_id
      and s.class_id is not null
      and public.is_teacher_assigned_to_subject(s.class_id, results.subject)
  )
);

drop policy if exists "results_teacher_update_assigned" on public.results;
create policy "results_teacher_update_assigned" on public.results
for update to authenticated
using (
  exists (
    select 1 from public.students s
    where s.id = results.student_id
      and s.class_id is not null
      and public.is_teacher_assigned_to_subject(s.class_id, results.subject)
  )
)
with check (
  entered_by = (select auth.uid())
  and exists (
    select 1 from public.students s
    where s.id = results.student_id
      and s.class_id is not null
      and public.is_teacher_assigned_to_subject(s.class_id, results.subject)
  )
);

-- No teacher policies grant delete, teacher creation, or assignment changes.
-- Create each teacher's Supabase Auth user first, add their public.profiles row
-- with role='teacher', then insert a matching public.teachers row and assignments.


-- ============================================================
-- SOURCE: supabase/student-account-approval-migration.sql
-- ============================================================
-- GSS Kugiji: secure student account request and approval workflow
-- Run this migration in Supabase SQL Editor.
-- Student clients must not read or write this table directly. Edge Functions
-- use the service-role key on the server to manage requests.

create table if not exists public.student_account_requests (
  id uuid primary key default gen_random_uuid(),
  student_record_id uuid not null unique
    references public.students(id) on delete cascade,
  auth_user_id uuid unique
    references auth.users(id) on delete set null,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected')),
  requested_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id) on delete set null,
  review_note text
);

create index if not exists student_account_requests_status_requested_idx
  on public.student_account_requests(status, requested_at desc);

alter table public.student_account_requests enable row level security;

-- Explicitly deny direct browser/API access. Server-side Edge Functions use
-- the service_role key, which bypasses Row Level Security.
revoke all on table public.student_account_requests from anon, authenticated;
grant all on table public.student_account_requests to service_role;

comment on table public.student_account_requests is
  'Private student portal account requests; managed only by trusted Edge Functions.';


-- ============================================================
-- SOURCE: supabase/student-passport-storage-migration.sql
-- ============================================================
-- GSS Kugiji student passport photograph storage
-- Run AFTER schema.sql and student-portal-migration.sql.
-- The bucket is private. Students can access only files inside their own auth-user folder.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('student-passports', 'student-passports', false, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set
  public = false,
  file_size_limit = 2097152,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "students_upload_own_passport" on storage.objects;
create policy "students_upload_own_passport"
on storage.objects for insert to authenticated
with check (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "students_read_own_passport" on storage.objects;
create policy "students_read_own_passport"
on storage.objects for select to authenticated
using (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "students_update_own_passport" on storage.objects;
create policy "students_update_own_passport"
on storage.objects for update to authenticated
using (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text)
with check (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "students_delete_own_passport" on storage.objects;
create policy "students_delete_own_passport"
on storage.objects for delete to authenticated
using (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text);

create or replace function public.set_student_passport_path(new_path text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if new_path is null
     or split_part(new_path, '/', 1) <> (select auth.uid())::text
     or split_part(new_path, '/', 2) = ''
     or position('..' in new_path) > 0 then
    raise exception 'Invalid passport file path';
  end if;

  update public.students s
  set passport_url = new_path
  from public.profiles p
  where p.id = (select auth.uid())
    and p.role = 'student'
    and p.student_record_id = s.id;

  if not found then
    raise exception 'Your student profile is not linked. Contact the school administrator.';
  end if;
end;
$$;

revoke all on function public.set_student_passport_path(text) from public;
grant execute on function public.set_student_passport_path(text) to authenticated;
