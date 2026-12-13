-- Run ONCE in the Supabase SQL editor, after this account has signed up (the user must already exist).
-- Replace the email below with the admin's email.
insert into public.admins (user_id)
select id from auth.users where email = 'REPLACE_WITH_ADMIN_EMAIL'
on conflict do nothing;
