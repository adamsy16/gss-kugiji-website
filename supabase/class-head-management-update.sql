-- GSS Kugiji: administrator-assigned class heads and class-head student demography.
-- Applied to the live GSS Kugiji Supabase project on 2026-12-31.
-- Teachers no longer self-assign as class heads. The administrator selects
-- an optional current-year class when creating a teacher account.

create or replace function public.is_teacher_assigned_to_class(target_class_id uuid)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog
as $$
  select
    exists (
      select 1
      from public.teachers t
      join public.teacher_assignments a on a.teacher_id = t.id
      join public.profiles p on p.id = t.profile_id
      where p.id = (select auth.uid())
        and p.role = 'teacher'
        and t.status = 'active'
        and a.class_id = target_class_id
    )
    or
    exists (
      select 1
      from public.teachers t
      join public.class_teacher_assignments cta on cta.teacher_id = t.id
      join public.profiles p on p.id = t.profile_id
      where p.id = (select auth.uid())
        and p.role = 'teacher'
        and t.status = 'active'
        and cta.class_id = target_class_id
    );
$$;

revoke all on function public.is_teacher_assigned_to_class(uuid) from public;
grant execute on function public.is_teacher_assigned_to_class(uuid) to authenticated;

drop policy if exists "class_teacher_assignments_insert_own_active_teacher" on public.class_teacher_assignments;
drop policy if exists "class_teacher_assignments_admin_manage" on public.class_teacher_assignments;
create policy "class_teacher_assignments_admin_manage"
on public.class_teacher_assignments
for all to authenticated
using (private.is_school_admin())
with check (private.is_school_admin());

-- The existing students_read_assigned_teacher policy calls
-- is_teacher_assigned_to_class(id), so class heads can read only students
-- in their assigned class. The teacher portal selects only the biodata it displays.
