-- GSS Kugiji: public notice display, administrator-managed attachments and moderated public comments.
-- Run after the existing schema has created public.announcements.

alter table public.announcements
  add column if not exists attachment_url text,
  add column if not exists attachment_name text;

grant select on public.announcements to anon;
grant select, insert, update, delete on public.announcements to authenticated;

drop policy if exists announcements_public_read on public.announcements;
create policy announcements_public_read
  on public.announcements for select to anon
  using (published = true and audience = 'all');

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('school-notices', 'school-notices', true, 15728640,
        array['application/pdf','image/jpeg','image/png','image/webp'])
on conflict (id) do update
set public = true, file_size_limit = 15728640,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists school_notices_admin_upload on storage.objects;
create policy school_notices_admin_upload
  on storage.objects for insert to authenticated
  with check (bucket_id = 'school-notices' and private.is_school_admin());

drop policy if exists school_notices_admin_read on storage.objects;
create policy school_notices_admin_read
  on storage.objects for select to authenticated
  using (bucket_id = 'school-notices' and private.is_school_admin());

drop policy if exists school_notices_admin_update on storage.objects;
create policy school_notices_admin_update
  on storage.objects for update to authenticated
  using (bucket_id = 'school-notices' and private.is_school_admin())
  with check (bucket_id = 'school-notices' and private.is_school_admin());

drop policy if exists school_notices_admin_delete on storage.objects;
create policy school_notices_admin_delete
  on storage.objects for delete to authenticated
  using (bucket_id = 'school-notices' and private.is_school_admin());

-- Public visitors may submit comments, but they remain hidden until an admin approves them.
create table if not exists public.announcement_comments (
  id uuid primary key default gen_random_uuid(),
  announcement_id uuid not null references public.announcements(id) on delete cascade,
  author_name text not null check (char_length(btrim(author_name)) between 2 and 80),
  comment text not null check (char_length(btrim(comment)) between 2 and 1500),
  approved boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists announcement_comments_notice_created_idx
  on public.announcement_comments (announcement_id, created_at desc);

alter table public.announcement_comments enable row level security;
revoke all on public.announcement_comments from public;
grant select, insert on public.announcement_comments to anon;
grant select, insert, update, delete on public.announcement_comments to authenticated;

drop policy if exists "Public can read approved notice comments" on public.announcement_comments;
create policy "Public can read approved notice comments"
  on public.announcement_comments for select to anon, authenticated
  using (approved = true);

drop policy if exists "Public can submit pending notice comments" on public.announcement_comments;
create policy "Public can submit pending notice comments"
  on public.announcement_comments for insert to anon, authenticated
  with check (
    approved = false
    and char_length(btrim(author_name)) between 2 and 80
    and char_length(btrim(comment)) between 2 and 1500
    and exists (
      select 1 from public.announcements a
      where a.id = announcement_id and a.published = true and a.audience = 'all'
    )
  );

drop policy if exists "School admins manage notice comments" on public.announcement_comments;
create policy "School admins manage notice comments"
  on public.announcement_comments for all to authenticated
  using ((select private.is_school_admin()))
  with check ((select private.is_school_admin()));
