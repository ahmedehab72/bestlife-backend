-- Announcements (admin → all users), support messages (user → admin, with replies),
-- account deletion, and a per-user detail view for admins.

-- ---------- announcements ----------
create table public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 120),
  body text not null check (char_length(body) between 1 and 1000),
  active boolean not null default true,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.announcements enable row level security;
create policy "users read active announcements" on public.announcements
  for select to authenticated using (active or public.is_admin());
create policy "admins insert announcements" on public.announcements
  for insert to authenticated with check (public.is_admin());
create policy "admins update announcements" on public.announcements
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admins delete announcements" on public.announcements
  for delete to authenticated using (public.is_admin());

-- ---------- support messages ----------
create table public.support_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  subject text not null check (char_length(subject) between 1 and 120),
  message text not null check (char_length(message) between 1 and 2000),
  status text not null default 'open' check (status in ('open', 'resolved')),
  reply text,
  replied_at timestamptz,
  created_at timestamptz not null default now()
);
create index support_status_created on public.support_messages (status, created_at desc);
alter table public.support_messages enable row level security;
-- users: send and read their own; they cannot touch status/reply (no update policy)
create policy "own support insert" on public.support_messages
  for insert to authenticated with check (user_id = auth.uid() and status = 'open' and reply is null);
create policy "own support read" on public.support_messages
  for select to authenticated using (user_id = auth.uid() or public.is_admin());

create or replace function public.admin_support_list(status_filter text default 'open', page_size int default 25, page_offset int default 0)
returns table (
  id uuid, user_id uuid, name text, email text, subject text, message text,
  status text, reply text, created_at timestamptz, total_count bigint
) language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_admin();
  return query
    select s.id, s.user_id, p.name, p.email, s.subject, s.message, s.status, s.reply, s.created_at, count(*) over ()
    from support_messages s left join profiles p on p.id = s.user_id
    where status_filter is null or status_filter = 'all' or s.status = status_filter
    order by s.created_at desc
    limit least(page_size, 100) offset page_offset;
end $$;

create or replace function public.admin_reply_support(message_id uuid, reply_text text)
returns void language plpgsql security definer set search_path = public as $$
declare owner uuid;
begin
  perform public.require_admin();
  update support_messages set reply = nullif(trim(reply_text), ''), replied_at = now(), status = 'resolved'
  where id = message_id returning user_id into owner;
  insert into audit_log (admin_id, action, target_user, details)
  values (auth.uid(), 'reply_support', owner, jsonb_build_object('message_id', message_id));
end $$;

-- ---------- account deletion (requested by the user themself) ----------
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = '42501'; end if;
  -- every user-owned table cascades from auth.users
  delete from auth.users where id = auth.uid();
end $$;

-- ---------- admin: one user's summary (totals only, recorded in the audit log) ----------
create or replace function public.admin_user_detail(target uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare result jsonb;
begin
  perform public.require_admin();
  insert into audit_log (admin_id, action, target_user, details) values (auth.uid(), 'view_user', target, '{}');
  select jsonb_build_object(
    'profile', (select to_jsonb(p) - 'interests' from profiles p where p.id = target),
    'goals',   (select to_jsonb(g) from goals g where g.user_id = target),
    'totals', jsonb_build_object(
      'drinks',   (select count(*) from drink_logs where user_id = target),
      'meals',    (select count(*) from meal_logs where user_id = target),
      'workouts', (select count(*) from workout_logs where user_id = target),
      'chat',     (select count(*) from chat_messages where user_id = target and role = 'user'),
      'support',  (select count(*) from support_messages where user_id = target)
    ),
    'last_7d', jsonb_build_object(
      'water_ml',     coalesce((select sum(amount_ml) from drink_logs where user_id = target and at >= now() - interval '7 days'), 0),
      'calories',     coalesce((select sum(calories) from meal_logs where user_id = target and at >= now() - interval '7 days'), 0),
      'workout_min',  coalesce((select sum(duration_min) from workout_logs where user_id = target and at >= now() - interval '7 days'), 0)
    )
  ) into result;
  return result;
end $$;

revoke all on function public.admin_support_list(text, int, int), public.admin_reply_support(uuid, text),
  public.admin_user_detail(uuid), public.delete_my_account() from public, anon;
grant execute on function public.admin_support_list(text, int, int), public.admin_reply_support(uuid, text),
  public.admin_user_detail(uuid), public.delete_my_account() to authenticated;
