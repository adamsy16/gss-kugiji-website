-- GSS Kugiji senior secondary pathways and subject allocation
-- Prerequisites:
--   1. Run supabase/schema.sql
--   2. Run supabase/student-portal-migration.sql
-- This migration is additive and safe to run more than once.
-- Review the subject offering list with the school before assigning students.

do $$
begin
  if to_regclass('public.students') is null
     or to_regclass('public.profiles') is null
     or to_regclass('public.subjects') is null then
    raise exception 'Required tables are missing. Run schema.sql and student-portal-migration.sql first.';
  end if;
end $$;

create table if not exists public.pathways (
  id uuid primary key default gen_random_uuid(),
  pathway_name text not null unique,
  description text,
  created_at timestamptz not null default now()
);

create table if not exists public.pathway_subjects (
  id uuid primary key default gen_random_uuid(),
  pathway_id uuid not null references public.pathways(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete cascade,
  is_core boolean not null default false,
  is_recommended boolean not null default true,
  created_at timestamptz not null default now(),
  unique (pathway_id, subject_id)
);

alter table public.students
  add column if not exists pathway_id uuid references public.pathways(id) on delete set null;

create table if not exists public.student_subjects (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.students(id) on delete cascade,
  subject_id uuid not null references public.subjects(id) on delete restrict,
  academic_year text not null,
  selected_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  unique (student_id, subject_id, academic_year)
);

create index if not exists pathway_subjects_pathway_idx
  on public.pathway_subjects(pathway_id);
create index if not exists students_pathway_idx
  on public.students(pathway_id);
create index if not exists student_subjects_student_year_idx
  on public.student_subjects(student_id, academic_year);

insert into public.pathways (pathway_name, description)
values
  ('Science', 'Science pathway for senior secondary students.'),
  ('Humanities', 'Humanities pathway for senior secondary students.'),
  ('Business', 'Business pathway for senior secondary students.')
on conflict (pathway_name) do update
set description = excluded.description;

-- The common school subject set includes the school's selected Agricultural Science option.
-- Confirm the final subject list against the school's approved curriculum before student enrolment.
insert into public.subjects (subject_name)
values
  ('English Language'),
  ('General Mathematics'),
  ('Citizenship and Heritage Studies'),
  ('Digital Technologies'),
  ('Agricultural Science'),
  ('Biology'),
  ('Chemistry'),
  ('Physics'),
  ('Further Mathematics'),
  ('Geography'),
  ('Health Education'),
  ('Physical Education'),
  ('Foods and Nutrition'),
  ('Technical Drawing'),
  ('Nigerian History'),
  ('Government'),
  ('Literature in English'),
  ('Hausa'),
  ('Islamic Studies'),
  ('Christian Religious Studies'),
  ('French'),
  ('Arabic'),
  ('Visual Arts'),
  ('Music'),
  ('Home Management'),
  ('Catering Craft'),
  ('Accounting'),
  ('Commerce'),
  ('Marketing'),
  ('Economics')
on conflict (subject_name) do nothing;

-- Five common subjects are attached to each pathway; pathway-specific subjects are
-- available for the administrator to select for each student.
with mapping(pathway_name, subject_name, is_core, is_recommended) as (
  values
    ('Science','English Language',true,true),
    ('Science','General Mathematics',true,true),
    ('Science','Citizenship and Heritage Studies',true,true),
    ('Science','Digital Technologies',true,true),
    ('Science','Agricultural Science',true,true),
    ('Science','Biology',false,true),
    ('Science','Chemistry',false,true),
    ('Science','Physics',false,true),
    ('Science','Further Mathematics',false,false),
    ('Science','Geography',false,false),
    ('Science','Health Education',false,false),
    ('Science','Physical Education',false,false),
    ('Science','Foods and Nutrition',false,false),
    ('Science','Technical Drawing',false,false),

    ('Humanities','English Language',true,true),
    ('Humanities','General Mathematics',true,true),
    ('Humanities','Citizenship and Heritage Studies',true,true),
    ('Humanities','Digital Technologies',true,true),
    ('Humanities','Agricultural Science',true,true),
    ('Humanities','Nigerian History',false,true),
    ('Humanities','Government',false,true),
    ('Humanities','Literature in English',false,true),
    ('Humanities','Hausa',false,true),
    ('Humanities','Islamic Studies',false,false),
    ('Humanities','Christian Religious Studies',false,false),
    ('Humanities','French',false,false),
    ('Humanities','Arabic',false,false),
    ('Humanities','Visual Arts',false,false),
    ('Humanities','Music',false,false),
    ('Humanities','Home Management',false,false),
    ('Humanities','Catering Craft',false,false),

    ('Business','English Language',true,true),
    ('Business','General Mathematics',true,true),
    ('Business','Citizenship and Heritage Studies',true,true),
    ('Business','Digital Technologies',true,true),
    ('Business','Agricultural Science',true,true),
    ('Business','Accounting',false,true),
    ('Business','Commerce',false,true),
    ('Business','Marketing',false,true),
    ('Business','Economics',false,true)
)
insert into public.pathway_subjects (pathway_id, subject_id, is_core, is_recommended)
select p.id, s.id, m.is_core, m.is_recommended
from mapping m
join public.pathways p on p.pathway_name = m.pathway_name
join public.subjects s on s.subject_name = m.subject_name
on conflict (pathway_id, subject_id) do update
set is_core = excluded.is_core,
    is_recommended = excluded.is_recommended;

alter table public.pathways enable row level security;
alter table public.pathway_subjects enable row level security;
alter table public.student_subjects enable row level security;

drop policy if exists "pathways_read_authenticated" on public.pathways;
create policy "pathways_read_authenticated" on public.pathways
for select to authenticated using (true);

drop policy if exists "pathways_admin_manage" on public.pathways;
create policy "pathways_admin_manage" on public.pathways
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "pathway_subjects_read_authenticated" on public.pathway_subjects;
create policy "pathway_subjects_read_authenticated" on public.pathway_subjects
for select to authenticated using (true);

drop policy if exists "pathway_subjects_admin_manage" on public.pathway_subjects;
create policy "pathway_subjects_admin_manage" on public.pathway_subjects
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

drop policy if exists "student_subjects_read_self_or_admin" on public.student_subjects;
create policy "student_subjects_read_self_or_admin" on public.student_subjects
for select to authenticated
using (
  public.is_school_admin()
  or exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and p.role = 'student'
      and p.student_record_id = student_subjects.student_id
  )
);

drop policy if exists "student_subjects_admin_manage" on public.student_subjects;
create policy "student_subjects_admin_manage" on public.student_subjects
for all to authenticated
using (public.is_school_admin())
with check (public.is_school_admin());

-- No public or student write policy is created. Only school administrators can
-- assign pathways and subjects. Students can read only their own assigned subjects.
