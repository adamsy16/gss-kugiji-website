-- GSS Kugiji student passport photograph storage
-- Run AFTER schema.sql and student-portal-migration.sql.
-- The bucket is private. Students can access only files inside their own auth-user folder.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('student-passports', 'student-passports', false, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set
  public = false,
  file_size_limit = 2097152,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "students_upload_own_passport" on storage.objects;
create policy "students_upload_own_passport"
on storage.objects for insert to authenticated
with check (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "students_read_own_passport" on storage.objects;
create policy "students_read_own_passport"
on storage.objects for select to authenticated
using (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "students_update_own_passport" on storage.objects;
create policy "students_update_own_passport"
on storage.objects for update to authenticated
using (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text)
with check (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "students_delete_own_passport" on storage.objects;
create policy "students_delete_own_passport"
on storage.objects for delete to authenticated
using (bucket_id = 'student-passports' and (storage.foldername(name))[1] = (select auth.uid())::text);

create or replace function public.set_student_passport_path(new_path text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if new_path is null
     or split_part(new_path, '/', 1) <> (select auth.uid())::text
     or split_part(new_path, '/', 2) = ''
     or position('..' in new_path) > 0 then
    raise exception 'Invalid passport file path';
  end if;

  update public.students s
  set passport_url = new_path
  from public.profiles p
  where p.id = (select auth.uid())
    and p.role = 'student'
    and p.student_record_id = s.id;

  if not found then
    raise exception 'Your student profile is not linked. Contact the school administrator.';
  end if;
end;
$$;

revoke all on function public.set_student_passport_path(text) from public;
grant execute on function public.set_student_passport_path(text) to authenticated;
