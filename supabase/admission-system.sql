-- GSS Kugiji online admission system
-- Run this file once in Supabase SQL Editor.
create table if not exists public.admission_applications (
  id uuid primary key default gen_random_uuid(),
  application_number text not null unique,
  academic_session text not null default '2026/2027',
  first_name text not null,
  middle_name text,
  surname text not null,
  date_of_birth date not null,
  nin text,
  phone_number text not null,
  residential_address text not null,
  gender text not null check (gender in ('Male','Female','Other')),
  guardian_name text not null,
  guardian_phone text not null,
  previous_school text not null,
  class_applied_for text not null check (class_applied_for in ('JSS 1','JSS 2','JSS 3','SSS 1','SSS 2','SSS 3')),
  pathway text check (pathway is null or pathway in ('Science','Arts','Commercial')),
  status text not null default 'Admission in Progress' check (status in ('Admission in Progress','Admitted','Not Admitted')),
  admitted_class text,
  reporting_date date,
  principal_name text not null default 'The Principal',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);


-- JSS admission numbers are generated only when an administrator admits a JSS applicant.
create sequence if not exists public.jss_admission_number_seq start with 1;
alter table public.admission_applications
  add column if not exists admission_number text;
create unique index if not exists admission_applications_admission_number_uidx
  on public.admission_applications(admission_number)
  where admission_number is not null;

create or replace function public.assign_jss_admission_number()
returns trigger language plpgsql set search_path = public as $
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
$;

drop trigger if exists assign_jss_admission_number_before_update
  on public.admission_applications;
create trigger assign_jss_admission_number_before_update
before update of status on public.admission_applications
for each row execute function public.assign_jss_admission_number();

create index if not exists admission_applications_number_idx on public.admission_applications(application_number);
create index if not exists admission_applications_status_idx on public.admission_applications(status);
alter table public.admission_applications enable row level security;

drop policy if exists "admission_admin_manage" on public.admission_applications;
create policy "admission_admin_manage" on public.admission_applications
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

create or replace function public.submit_admission_application(
  p_first_name text, p_middle_name text, p_surname text, p_date_of_birth date,
  p_nin text, p_phone_number text, p_residential_address text, p_gender text,
  p_guardian_name text, p_guardian_phone text, p_previous_school text,
  p_class_applied_for text, p_pathway text
) returns text
language plpgsql
security definer
set search_path = public
as $$
declare v_number text;
begin
  if coalesce(trim(p_first_name),'') = '' or coalesce(trim(p_surname),'') = ''
     or p_date_of_birth is null or coalesce(trim(p_phone_number),'') = ''
     or coalesce(trim(p_residential_address),'') = '' or p_gender not in ('Male','Female','Other')
     or coalesce(trim(p_guardian_name),'') = '' or coalesce(trim(p_guardian_phone),'') = ''
     or coalesce(trim(p_previous_school),'') = ''
     or p_class_applied_for not in ('JSS 1','JSS 2','JSS 3','SSS 1','SSS 2','SSS 3') then
    raise exception 'Please complete all required application fields.';
  end if;
  if p_nin is not null and trim(p_nin) <> '' and p_nin !~ '^[0-9]{11}$' then
    raise exception 'NIN must contain exactly 11 digits when supplied.';
  end if;
  if p_class_applied_for like 'SSS%' and p_pathway not in ('Science','Arts','Commercial') then
    raise exception 'Please select a senior secondary pathway.';
  end if;
  loop
    v_number := 'GSSK-2027-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,10));
    exit when not exists(select 1 from public.admission_applications where application_number = v_number);
  end loop;
  insert into public.admission_applications(
    application_number, first_name, middle_name, surname, date_of_birth, nin,
    phone_number, residential_address, gender, guardian_name, guardian_phone,
    previous_school, class_applied_for, pathway
  ) values (
    v_number, trim(p_first_name), nullif(trim(p_middle_name),''), trim(p_surname),
    p_date_of_birth, nullif(trim(p_nin),''), trim(p_phone_number),
    trim(p_residential_address), p_gender, trim(p_guardian_name),
    trim(p_guardian_phone), trim(p_previous_school), p_class_applied_for,
    case when p_class_applied_for like 'SSS%' then p_pathway else null end
  );
  return v_number;
end;
$$;

create or replace function public.track_admission_application(p_application_number text, p_guardian_phone text)
returns table(
  application_number text, applicant_name text, class_applied_for text,
  academic_session text, status text, admitted_class text, reporting_date date,
  principal_name text, pathway text, admission_number text
)
language sql
security definer
set search_path = public
as $$
  select a.application_number,
         concat_ws(' ', a.first_name, a.middle_name, a.surname),
         a.class_applied_for, a.academic_session, a.status,
         a.admitted_class, a.reporting_date, a.principal_name, a.pathway, a.admission_number
  from public.admission_applications a
  where upper(a.application_number) = upper(trim(p_application_number))
    and regexp_replace(a.guardian_phone, '[^0-9]', '', 'g') =
        regexp_replace(coalesce(p_guardian_phone,''), '[^0-9]', '', 'g')
  limit 1;
$$;

revoke all on function public.submit_admission_application(text,text,text,date,text,text,text,text,text,text,text,text,text) from public;
grant execute on function public.submit_admission_application(text,text,text,date,text,text,text,text,text,text,text,text,text) to anon, authenticated;
revoke all on function public.track_admission_application(text,text) from public;
grant execute on function public.track_admission_application(text,text) to anon, authenticated;
