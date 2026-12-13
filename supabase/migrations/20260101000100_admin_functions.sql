-- Aggregate functions for the admin dashboard. Each one refuses non-admins.
-- Admins never get direct read access to users' logs: they see totals and the user list only.

create or replace function public.require_admin()
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'admin only' using errcode = '42501'; end if;
end $$;

-- Headline numbers
create or replace function public.admin_overview()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_admin();
  return jsonb_build_object(
    'total_users',       (select count(*) from profiles),
    'onboarded_users',   (select count(*) from profiles where onboarding_done),
    'signups_today',     (select count(*) from profiles where created_at >= date_trunc('day', now())),
    'signups_7d',        (select count(*) from profiles where created_at >= now() - interval '7 days'),
    'signups_30d',       (select count(*) from profiles where created_at >= now() - interval '30 days'),
    'active_24h',        (select count(*) from profiles where last_seen_at >= now() - interval '1 day'),
    'active_7d',         (select count(*) from profiles where last_seen_at >= now() - interval '7 days'),
    'banned_users',      (select count(*) from profiles where banned),
    'drinks_logged',     (select count(*) from drink_logs),
    'meals_logged',      (select count(*) from meal_logs),
    'workouts_logged',   (select count(*) from workout_logs),
    'chat_messages',     (select count(*) from chat_messages)
  );
end $$;

-- Signups per day for the last N days (zero-filled)
create or replace function public.admin_signups_by_day(days int default 30)
returns table (day date, signups bigint) language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_admin();
  return query
    select d::date, count(p.id)
    from generate_series(current_date - (days - 1), current_date, interval '1 day') d
    left join profiles p on p.created_at::date = d::date
    group by d order by d;
end $$;

-- Most-used exercises
create or replace function public.admin_top_exercises(max_rows int default 10)
returns table (exercise_id text, sessions bigint) language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_admin();
  return query select w.exercise_id, count(*) from workout_logs w group by 1 order by 2 desc limit max_rows;
end $$;

-- Paged, searchable user list
create or replace function public.admin_users_list(search text default null, page_size int default 25, page_offset int default 0)
returns table (
  id uuid, name text, email text, phone text, goal text, onboarding_done boolean,
  banned boolean, created_at timestamptz, last_seen_at timestamptz, total_count bigint
) language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_admin();
  return query
    select p.id, p.name, p.email, p.phone, p.goal, p.onboarding_done, p.banned, p.created_at, p.last_seen_at,
           count(*) over ()
    from profiles p
    where search is null or search = ''
       or p.name ilike '%' || search || '%' or p.email ilike '%' || search || '%' or p.phone ilike '%' || search || '%'
    order by p.created_at desc
    limit least(page_size, 100) offset page_offset;
end $$;

-- Ban / unban (writes an audit entry)
create or replace function public.admin_set_banned(target uuid, value boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.require_admin();
  update profiles set banned = value where id = target;
  insert into audit_log (admin_id, action, target_user, details)
  values (auth.uid(), case when value then 'ban_user' else 'unban_user' end, target, '{}');
end $$;

revoke all on function public.admin_overview(), public.admin_signups_by_day(int), public.admin_top_exercises(int),
  public.admin_users_list(text, int, int), public.admin_set_banned(uuid, boolean), public.require_admin() from public, anon;
grant execute on function public.admin_overview(), public.admin_signups_by_day(int), public.admin_top_exercises(int),
  public.admin_users_list(text, int, int), public.admin_set_banned(uuid, boolean) to authenticated;
