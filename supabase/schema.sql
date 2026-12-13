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
