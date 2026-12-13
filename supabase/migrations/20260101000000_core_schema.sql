-- BestLife core schema: profiles, goals, daily logs, schedule, settings, chat, admin audit.
-- Every user-owned table is protected by Row Level Security (owner-only).

create extension if not exists "pgcrypto";

-- ---------- helpers ----------
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

-- ---------- admins (no client write policies: managed from SQL / service role only) ----------
create table public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.admins enable row level security;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins a where a.user_id = auth.uid());
$$;

-- an admin can see whether they are an admin (used by the admin panel to gate access)
create policy "admins read self" on public.admins for select using (user_id = auth.uid());

-- ---------- profiles ----------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text,
  name text,
  phone text,
  sex text check (sex in ('male', 'female')),
  age int check (age between 10 and 120),
  weight_kg numeric(5, 1),
  height_cm numeric(5, 1),
  target_weight_kg numeric(5, 1),
  activity text check (activity in ('sedentary', 'light', 'moderate', 'active', 'very-active')),
  goal text check (goal in ('lose', 'maintain', 'gain')),
  goal_focus text,
  level text check (level in ('beginner', 'intermediate', 'advanced')),
  interests text[] not null default '{}',
  wake_time text not null default '07:00',
  sleep_time text not null default '23:00',
  onboarding_done boolean not null default false,
  banned boolean not null default false,
  last_seen_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger profiles_updated before update on public.profiles
  for each row execute function public.set_updated_at();
alter table public.profiles enable row level security;

create policy "own profile read" on public.profiles for select using (id = auth.uid() or public.is_admin());
create policy "own profile insert" on public.profiles for insert with check (id = auth.uid());
-- users can edit their profile but never the `banned` flag (enforced by trigger below)
create policy "own profile update" on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());

create or replace function public.protect_banned_flag()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.banned is distinct from old.banned and not public.is_admin() then
    new.banned = old.banned;
  end if;
  return new;
end $$;
create trigger profiles_protect_banned before update on public.profiles
  for each row execute function public.protect_banned_flag();

-- create an empty profile whenever someone signs up
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, name, phone)
  values (new.id, new.email, new.raw_user_meta_data ->> 'name', new.phone)
  on conflict (id) do nothing;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- goals ----------
create table public.goals (
  user_id uuid primary key references auth.users (id) on delete cascade,
  water_ml int not null,
  calories int not null,
  protein int not null,
  carbs int not null,
  fat int not null,
  steps int not null,
  workout_minutes int not null,
  updated_at timestamptz not null default now()
);
create trigger goals_updated before update on public.goals
  for each row execute function public.set_updated_at();
alter table public.goals enable row level security;
create policy "own goals" on public.goals for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- daily logs ----------
create table public.drink_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  type_id text not null,
  amount_ml int not null check (amount_ml > 0),
  at timestamptz not null default now()
);
create index drink_logs_user_at on public.drink_logs (user_id, at desc);

create table public.meal_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  type text not null check (type in ('breakfast', 'lunch', 'dinner', 'snack')),
  items jsonb not null default '[]',
  calories int not null default 0,
  protein numeric(6, 1) not null default 0,
  carbs numeric(6, 1) not null default 0,
  fat numeric(6, 1) not null default 0,
  at timestamptz not null default now()
);
create index meal_logs_user_at on public.meal_logs (user_id, at desc);

create table public.workout_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  exercise_id text not null,
  duration_min int not null check (duration_min >= 0),
  kcal int not null default 0,
  at timestamptz not null default now()
);
create index workout_logs_user_at on public.workout_logs (user_id, at desc);

alter table public.drink_logs enable row level security;
alter table public.meal_logs enable row level security;
alter table public.workout_logs enable row level security;
create policy "own drinks" on public.drink_logs for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own meals" on public.meal_logs for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own workouts" on public.workout_logs for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- schedule, weight, settings ----------
create table public.scheduled_workouts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  exercise_id text not null,
  date date not null,
  time text not null,
  reminder boolean not null default true
);
create index scheduled_user_date on public.scheduled_workouts (user_id, date);
alter table public.scheduled_workouts enable row level security;
create policy "own schedule" on public.scheduled_workouts for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create table public.weight_log (
  user_id uuid not null references auth.users (id) on delete cascade,
  date date not null,
  kg numeric(5, 1) not null,
  primary key (user_id, date)
);
alter table public.weight_log enable row level security;
create policy "own weight" on public.weight_log for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create table public.user_settings (
  user_id uuid primary key references auth.users (id) on delete cascade,
  weight_unit text not null default 'kg' check (weight_unit in ('kg', 'lb')),
  volume_unit text not null default 'ml' check (volume_unit in ('ml', 'oz')),
  reminders jsonb not null default '{}',
  favorites jsonb not null default '{}',
  updated_at timestamptz not null default now()
);
create trigger user_settings_updated before update on public.user_settings
  for each row execute function public.set_updated_at();
alter table public.user_settings enable row level security;
create policy "own settings" on public.user_settings for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- AI chat ----------
create table public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null check (role in ('user', 'assistant')),
  content text not null,
  created_at timestamptz not null default now()
);
create index chat_user_created on public.chat_messages (user_id, created_at);
alter table public.chat_messages enable row level security;
create policy "own chat" on public.chat_messages for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- admin audit log (read-only for admins; written by admin functions) ----------
create table public.audit_log (
  id bigint generated always as identity primary key,
  admin_id uuid not null references auth.users (id),
  action text not null,
  target_user uuid,
  details jsonb not null default '{}',
  created_at timestamptz not null default now()
);
alter table public.audit_log enable row level security;
create policy "admins read audit" on public.audit_log for select using (public.is_admin());
