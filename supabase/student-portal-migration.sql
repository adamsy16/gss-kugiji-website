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
