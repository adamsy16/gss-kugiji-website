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
