-- GSS Kugiji: separate morning and afternoon attendance sessions.
-- Existing daily attendance rows are preserved and classified as Morning.
alter table public.attendance
  add column if not exists attendance_session text not null default 'morning'
  check (attendance_session in ('morning','afternoon'));

-- Replace the previous one-mark-per-day uniqueness rule with one mark per session.
alter table public.attendance
  drop constraint if exists attendance_student_id_attendance_date_key;

create unique index if not exists attendance_student_date_session_key
  on public.attendance(student_id, attendance_date, attendance_session);

create index if not exists attendance_date_session_idx
  on public.attendance(attendance_date, attendance_session);

comment on column public.attendance.attendance_session is
  'School attendance period: morning or afternoon. Legacy daily records default to morning.';
