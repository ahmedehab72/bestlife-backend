-- ---------- profile photos ----------
-- Private bucket: each user can only touch files under their own folder (<user id>/...). Admins can view them in the dashboard.

-- The path must be in the user's own folder, so a profile can never point at someone else's file.
alter table public.profiles add column if not exists avatar_path text
  check (avatar_path is null or (avatar_path like id::text || '/%' and length(avatar_path) <= 200));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "profile photos read" on storage.objects for select to authenticated
  using (bucket_id = 'avatars' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
create policy "own profile photo insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own profile photo delete" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
