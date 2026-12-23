-- GSS Kugiji: public notice display and administrator-managed attachments
-- Safe to run after the existing schema.sql has created public.announcements.
alter table public.announcements
  add column if not exists attachment_url text,
  add column if not exists attachment_name text;

grant select on public.announcements to anon;
grant select, insert, update, delete on public.announcements to authenticated;

drop policy if exists announcements_public_read on public.announcements;
create policy announcements_public_read
  on public.announcements for select to anon
  using (published = true);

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
