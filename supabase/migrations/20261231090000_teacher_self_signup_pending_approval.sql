-- Teacher self-registration requires administrator approval.
-- Existing active/inactive teacher records are preserved.

alter table public.teachers drop constraint if exists teachers_status_check;
alter table public.teachers
  add constraint teachers_status_check
  check (status in ('pending', 'active', 'inactive'));

create or replace function private.handle_teacher_self_signup()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_full_name text;
  v_phone text;
  v_qualification text;
  v_employee_number text;
begin
  if coalesce(new.raw_user_meta_data ->> 'account_type', '') <> 'teacher_self_signup' then
    return new;
  end if;

  v_full_name := nullif(trim(new.raw_user_meta_data ->> 'full_name'), '');
  v_phone := nullif(trim(new.raw_user_meta_data ->> 'phone'), '');
  v_qualification := nullif(trim(new.raw_user_meta_data ->> 'qualification'), '');

  if v_full_name is null or char_length(v_full_name) < 3 or char_length(v_full_name) > 120 then
    raise exception 'A valid teacher full name is required.';
  end if;

  v_employee_number := 'GSS/STAFF/' || upper(replace(new.id::text, '-', ''));

  insert into public.profiles (id, full_name, role, student_record_id)
  values (new.id, v_full_name, 'teacher', null);

  insert into public.teachers (profile_id, employee_number, phone, qualification, status)
  values (new.id, v_employee_number, v_phone, v_qualification, 'pending');

  return new;
end;
$function$;

revoke all on function private.handle_teacher_self_signup() from public, anon, authenticated;
