-- A photo on a saved meal. The file lives in the private `avatars` bucket (policies from 1200 already
-- limit each user to their own `<user id>/…` folder); the row only remembers its path.
alter table public.user_meals
  add column if not exists image_path text
  check (image_path is null or (image_path like user_id::text || '/%' and length(image_path) <= 200));
