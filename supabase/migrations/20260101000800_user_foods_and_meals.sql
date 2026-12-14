-- Each user's own foods and meals (private). The shared food database and meal plans (admin-managed) stay as they are;
-- meal_logs.items just references a food id, which can be either a shared food (slug) or one of the user's own (uuid).
create table public.user_foods (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  serving text not null default '1 serving' check (char_length(serving) between 1 and 60),
  calories numeric(6, 1) not null check (calories between 0 and 5000),
  protein numeric(6, 1) not null default 0 check (protein between 0 and 500),
  carbs numeric(6, 1) not null default 0 check (carbs between 0 and 1000),
  fat numeric(6, 1) not null default 0 check (fat between 0 and 500),
  created_at timestamptz not null default now()
);
create index user_foods_user on public.user_foods (user_id, created_at desc);
alter table public.user_foods enable row level security;
create policy "own foods" on public.user_foods for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create table public.user_meals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  type text not null check (type in ('breakfast', 'lunch', 'dinner', 'snack')),
  -- [{ "foodId": "...", "servings": 1 }]
  items jsonb not null default '[]' check (jsonb_typeof(items) = 'array' and jsonb_array_length(items) <= 40),
  created_at timestamptz not null default now()
);
create index user_meals_user on public.user_meals (user_id, created_at desc);
alter table public.user_meals enable row level security;
create policy "own meals list" on public.user_meals for all using (user_id = auth.uid()) with check (user_id = auth.uid());
