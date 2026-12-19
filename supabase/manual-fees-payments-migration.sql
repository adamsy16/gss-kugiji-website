create table if not exists public.fee_items (
 id uuid primary key default gen_random_uuid(), fee_name text not null,
 class_id uuid not null references public.classes(id) on delete restrict,
 academic_year text not null, term text not null check (term in ('First Term','Second Term','Third Term')),
 amount numeric(12,2) not null check (amount > 0), due_date date,
 is_active boolean not null default true, created_by uuid references auth.users(id),
 created_at timestamptz not null default now(), unique(fee_name,class_id,academic_year,term)
);
create table if not exists public.student_payments (
 id uuid primary key default gen_random_uuid(),
 receipt_number text not null unique default ('GSS-' || to_char(now(),'YYYYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8))),
 student_id uuid not null references public.students(id) on delete restrict,
 fee_item_id uuid not null references public.fee_items(id) on delete restrict,
 amount_paid numeric(12,2) not null check (amount_paid > 0),
 payment_method text not null check (payment_method in ('Cash','Bank Transfer','POS')),
 payment_reference text, payment_date date not null default current_date, notes text,
 recorded_by uuid not null references auth.users(id), created_at timestamptz not null default now()
);
create index if not exists fee_items_class_period_idx on public.fee_items(class_id,academic_year,term);
create index if not exists student_payments_student_idx on public.student_payments(student_id,payment_date desc);
create index if not exists student_payments_fee_idx on public.student_payments(fee_item_id);
alter table public.fee_items enable row level security;
alter table public.student_payments enable row level security;
grant select,insert,update,delete on public.fee_items to authenticated;
grant select,insert on public.student_payments to authenticated;
drop policy if exists "Admins manage fee items" on public.fee_items;
create policy "Admins manage fee items" on public.fee_items for all to authenticated
using (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'))
with check (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));
drop policy if exists "Signed in users read active fees" on public.fee_items;
create policy "Signed in users read active fees" on public.fee_items for select to authenticated
using (is_active=true or exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));
drop policy if exists "Admins manage payments" on public.student_payments;
create policy "Admins manage payments" on public.student_payments for all to authenticated
using (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'))
with check (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='admin'));
drop policy if exists "Students read own payments" on public.student_payments;
create policy "Students read own payments" on public.student_payments for select to authenticated
using (exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='student' and p.student_record_id=student_payments.student_id));
