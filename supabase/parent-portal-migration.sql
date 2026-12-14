-- GSS Kugiji parent portal and student self-service access
-- Run after supabase/student-portal-migration.sql.
-- This migration does not create or expose service-role credentials.

-- Allow parent accounts while preserving existing administrator, teacher and student roles.
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check
  check (role in ('admin','teacher','student','parent'));

create table if not exists public.parent_student_links (
  id uuid primary key default gen_random_uuid(),
  parent_profile_id uuid not null references public.profiles(id) on delete cascade,
  student_record_id uuid not null references public.students(id) on delete cascade,
  relationship text not null default 'Parent/Guardian',
  created_at timestamptz not null default now(),
  unique(parent_profile_id, student_record_id)
);

create index if not exists parent_student_links_parent_idx
  on public.parent_student_links(parent_profile_id);
create index if not exists parent_student_links_student_idx
  on public.parent_student_links(student_record_id);

alter table public.parent_student_links enable row level security;

drop policy if exists "parent_links_read_own_or_admin" on public.parent_student_links;
create policy "parent_links_read_own_or_admin"
on public.parent_student_links for select to authenticated
using (parent_profile_id = (select auth.uid()) or public.is_school_admin());

drop policy if exists "parent_links_admin_manage" on public.parent_student_links;
create policy "parent_links_admin_manage"
on public.parent_student_links for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

-- A parent can read only the student records explicitly linked to their own account.
drop policy if exists "parents_read_linked_students" on public.students;
create policy "parents_read_linked_students"
on public.students for select to authenticated
using (
  exists (
    select 1 from public.parent_student_links l
    where l.parent_profile_id = (select auth.uid())
      and l.student_record_id = students.id
  )
);

-- A parent can read only the linked child's class.
drop policy if exists "parents_read_linked_classes" on public.classes;
create policy "parents_read_linked_classes"
on public.classes for select to authenticated
using (
  exists (
    select 1
    from public.parent_student_links l
    join public.students s on s.id = l.student_record_id
    where l.parent_profile_id = (select auth.uid())
      and s.class_id = classes.id
  )
);

drop policy if exists "parents_read_linked_class_subjects" on public.class_subjects;
create policy "parents_read_linked_class_subjects"
on public.class_subjects for select to authenticated
using (
  exists (
    select 1
    from public.parent_student_links l
    join public.students s on s.id = l.student_record_id
    where l.parent_profile_id = (select auth.uid())
      and s.class_id = class_subjects.class_id
  )
);

-- Parents can read results only for children linked to their account.
drop policy if exists "parents_read_linked_results" on public.results;
create policy "parents_read_linked_results"
on public.results for select to authenticated
using (
  exists (
    select 1 from public.parent_student_links l
    where l.parent_profile_id = (select auth.uid())
      and l.student_record_id = results.student_id
  )
);

-- Students and parents can read attendance only for the student / child concerned.
drop policy if exists "students_read_own_attendance" on public.attendance;
create policy "students_read_own_attendance"
on public.attendance for select to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid())
      and p.role = 'student'
      and p.student_record_id = attendance.student_id
  )
);

drop policy if exists "parents_read_linked_attendance" on public.attendance;
create policy "parents_read_linked_attendance"
on public.attendance for select to authenticated
using (
  exists (
    select 1 from public.parent_student_links l
    where l.parent_profile_id = (select auth.uid())
      and l.student_record_id = attendance.student_id
  )
);

-- Signed-in students and parents see only announcements intended for them.
drop policy if exists "announcements_read_published" on public.announcements;
create policy "announcements_read_published"
on public.announcements for select to authenticated
using (
  public.is_school_admin()
  or (
    published = true and exists (
      select 1 from public.profiles p
      where p.id = (select auth.uid())
        and (
          (p.role = 'parent' and audience in ('all','parents'))
          or (p.role = 'student' and audience in ('all','students'))
          or (p.role = 'teacher' and audience in ('all','staff'))
        )
    )
  )
);

-- Add this profile after creating the parent's Auth user in Supabase Authentication:
-- insert into public.profiles (id, full_name, role)
-- select id, 'PARENT FULL NAME', 'parent'
-- from auth.users where email = 'parent@example.com';
--
-- Link a parent to a student (repeat for each child):
-- insert into public.parent_student_links (parent_profile_id, student_record_id, relationship)
-- select p.id, s.id, 'Parent/Guardian'
-- from public.profiles p
-- cross join public.students s
-- where p.id = (select id from auth.users where email = 'parent@example.com')
--   and s.student_id = 'STUDENT-ID';
--
-- Parent users must be created and linked by an authorised school administrator.
-- Never put a service_role/secret key in website code.
