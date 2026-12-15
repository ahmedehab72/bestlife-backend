-- ---------- in-app notifications (inbox) ----------
-- Pull-based: the app reads this table when the notifications screen opens or the app comes to the
-- foreground. No push / realtime yet; a push sender can later read the same rows.
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  type text not null check (type in ('announcement', 'support_reply', 'daily_nudge', 'weekly_summary', 'streak_risk', 'system')),
  title text not null check (char_length(title) between 1 and 120),
  body text not null check (char_length(body) between 1 and 500),
  -- which app screen tapping it opens (checked against a fixed list)
  route text check (route in ('help', 'chat', 'dashboard', 'water', 'add-food', 'add-drink', 'planner', 'progress', 'goals', 'meal-plans', 'exercise', 'streak')),
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_created on public.notifications (user_id, created_at desc);
alter table public.notifications enable row level security;
-- users read and clear their own; nobody inserts/updates directly (functions below do it)
create policy "own notifications read" on public.notifications for select to authenticated using (user_id = auth.uid());
create policy "own notifications delete" on public.notifications for delete to authenticated using (user_id = auth.uid());

-- The user opened the inbox: mark everything read.
create or replace function public.mark_notifications_read()
returns void language sql security definer set search_path = public as $$
  update public.notifications set read_at = now() where user_id = auth.uid() and read_at is null;
$$;
revoke all on function public.mark_notifications_read() from public, anon;
grant execute on function public.mark_notifications_read() to authenticated;

-- Internal sender used by triggers and scheduled jobs (not callable from the app).
-- `targets` = user ids, or null for every user.
create or replace function public.push_notification(targets uuid[], n_type text, n_title text, n_body text, n_route text default null)
returns int language plpgsql security definer set search_path = public as $$
declare inserted int;
begin
  insert into public.notifications (user_id, type, title, body, route)
  select p.id, n_type, n_title, n_body, n_route
  from public.profiles p
  where (targets is null or p.id = any (targets)) and not p.banned;
  get diagnostics inserted = row_count;
  return inserted;
end $$;
revoke all on function public.push_notification(uuid[], text, text, text, text) from public, anon, authenticated;

-- The endpoint for admins: POST /rest/v1/rpc/admin_send_notification
--   { "user_ids": [..] | null (= everyone), "n_type": "system", "n_title": "...", "n_body": "...", "n_route": "dashboard" }
create or replace function public.admin_send_notification(user_ids uuid[], n_type text, n_title text, n_body text, n_route text default null)
returns int language plpgsql security definer set search_path = public as $$
declare sent int;
begin
  perform public.require_admin();
  sent := public.push_notification(user_ids, n_type, n_title, n_body, n_route);
  insert into public.audit_log (admin_id, action, details)
  values (auth.uid(), 'send_notification', jsonb_build_object('type', n_type, 'title', n_title, 'audience', coalesce(array_length(user_ids, 1)::text, 'all'), 'sent', sent));
  return sent;
end $$;
revoke all on function public.admin_send_notification(uuid[], text, text, text, text) from public, anon;
grant execute on function public.admin_send_notification(uuid[], text, text, text, text) to authenticated;

-- When an admin replies to a support message, tell that user.
create or replace function public.notify_support_reply()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.reply is not null and new.reply is distinct from old.reply then
    perform public.push_notification(array[new.user_id], 'support_reply', 'We replied to your message', left(new.reply, 200), 'help');
  end if;
  return new;
end $$;
create trigger support_reply_notify after update of reply on public.support_messages
  for each row execute function public.notify_support_reply();
