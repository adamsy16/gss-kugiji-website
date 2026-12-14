-- GSS Kugiji: JSS admission-number migration
-- Run once in Supabase SQL Editor. Existing admitted students are not backfilled.

create sequence if not exists public.jss_admission_number_seq start with 1;

alter table public.admission_applications
  add column if not exists admission_number text;

create unique index if not exists admission_applications_admission_number_uidx
  on public.admission_applications(admission_number)
  where admission_number is not null;

create or replace function public.assign_jss_admission_number()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status = 'Admitted'
     and old.status is distinct from 'Admitted'
     and coalesce(new.admitted_class, new.class_applied_for) like 'JSS%'
     and new.admission_number is null then
    new.admission_number :=
      'UBE/2027/' || lpad(nextval('public.jss_admission_number_seq')::text, 3, '0');
  end if;
  return new;
end;
$$;

drop trigger if exists assign_jss_admission_number_before_update
  on public.admission_applications;

create trigger assign_jss_admission_number_before_update
before update of status on public.admission_applications
for each row execute function public.assign_jss_admission_number();

create or replace function public.track_admission_application(
  p_application_number text,
  p_guardian_phone text
)
returns table(
  application_number text,
  applicant_name text,
  class_applied_for text,
  academic_session text,
  status text,
  admitted_class text,
  reporting_date date,
  principal_name text,
  pathway text,
  admission_number text
)
language sql
security definer
set search_path = public
as $$
  select a.application_number,
         concat_ws(' ', a.first_name, a.middle_name, a.surname),
         a.class_applied_for,
         a.academic_session,
         a.status,
         a.admitted_class,
         a.reporting_date,
         a.principal_name,
         a.pathway,
         a.admission_number
  from public.admission_applications a
  where upper(a.application_number) = upper(trim(p_application_number))
    and regexp_replace(a.guardian_phone, '[^0-9]', '', 'g') =
        regexp_replace(coalesce(p_guardian_phone,''), '[^0-9]', '', 'g')
  limit 1;
$$;

revoke all on function public.track_admission_application(text,text) from public;
grant execute on function public.track_admission_application(text,text) to anon, authenticated;
