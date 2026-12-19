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
