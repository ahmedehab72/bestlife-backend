-- Meal plans managed from the admin dashboard. Items reference foods bundled in the app (foodId + servings).
create table public.meal_plans (
  id text primary key check (id ~ '^[a-z0-9-]{2,60}$'),
  name text not null check (char_length(name) between 1 and 120),
  type text not null check (type in ('breakfast', 'lunch', 'dinner', 'snack')),
  goals text[] not null default '{}' check (goals <@ array['lose', 'maintain', 'gain']),
  items jsonb not null default '[]' check (jsonb_typeof(items) = 'array' and jsonb_array_length(items) between 1 and 20),
  -- photo key bundled in the app, or an https URL; plans with a photo appear as featured cards
  image text check (image is null or char_length(image) <= 500),
  active boolean not null default true,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger meal_plans_updated before update on public.meal_plans
  for each row execute function public.set_updated_at();

alter table public.meal_plans enable row level security;
create policy "users read active meal plans" on public.meal_plans
  for select to authenticated using (active or public.is_admin());
create policy "admins insert meal plans" on public.meal_plans
  for insert to authenticated with check (public.is_admin());
create policy "admins update meal plans" on public.meal_plans
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admins delete meal plans" on public.meal_plans
  for delete to authenticated using (public.is_admin());

insert into public.meal_plans (id, name, type, goals, items, image, sort) values
  ('p-greek', 'Greek Salad With Lettuce, Green Onion', 'lunch', array['lose', 'maintain'], '[{"foodId":"salad","servings":1},{"foodId":"tomato","servings":1},{"foodId":"olive-oil","servings":1}]'::jsonb, 'meal-greek-salad', 0),
  ('p-veg', 'Salad Of Fresh Vegetables', 'dinner', array['lose', 'maintain', 'gain'], '[{"foodId":"salad","servings":1},{"foodId":"cucumber","servings":1},{"foodId":"tuna","servings":1},{"foodId":"olive-oil","servings":1}]'::jsonb, 'meal-veg-salad', 1),
  ('p-oats', 'Oats & banana bowl', 'breakfast', array['lose', 'maintain'], '[{"foodId":"oats","servings":1},{"foodId":"banana","servings":1},{"foodId":"honey","servings":1}]'::jsonb, null, 2),
  ('p-eggs', 'Omelette & toast', 'breakfast', array['maintain', 'gain'], '[{"foodId":"omelette","servings":1},{"foodId":"toast","servings":2},{"foodId":"tomato","servings":1}]'::jsonb, null, 3),
  ('p-foul', 'Foul & baladi bread', 'breakfast', array['maintain', 'gain'], '[{"foodId":"foul","servings":1},{"foodId":"baladi-bread","servings":1}]'::jsonb, null, 4),
  ('p-chicken', 'Grilled chicken plate', 'lunch', array['lose', 'maintain'], '[{"foodId":"chicken-grilled","servings":1},{"foodId":"brown-rice","servings":1},{"foodId":"salad","servings":1}]'::jsonb, null, 5),
  ('p-fish', 'Grilled fish & greens', 'lunch', array['lose', 'maintain'], '[{"foodId":"fish-grilled","servings":1},{"foodId":"broccoli","servings":1},{"foodId":"sweet-potato","servings":1}]'::jsonb, null, 6),
  ('p-steak', 'Steak, rice & salad', 'lunch', array['gain'], '[{"foodId":"beef-steak","servings":1},{"foodId":"rice","servings":2},{"foodId":"salad","servings":1}]'::jsonb, null, 7),
  ('p-tuna', 'Tuna salad', 'dinner', array['lose'], '[{"foodId":"tuna","servings":1},{"foodId":"salad","servings":1},{"foodId":"toast","servings":1}]'::jsonb, null, 8),
  ('p-lentil', 'Lentil soup & bread', 'dinner', array['lose', 'maintain'], '[{"foodId":"lentil-soup","servings":1},{"foodId":"baladi-bread","servings":1}]'::jsonb, null, 9),
  ('p-pasta', 'Chicken pasta', 'dinner', array['gain', 'maintain'], '[{"foodId":"pasta","servings":2},{"foodId":"chicken-grilled","servings":1}]'::jsonb, null, 10),
  ('p-yogurt', 'Yogurt & dates', 'snack', array['lose', 'maintain'], '[{"foodId":"yogurt","servings":1},{"foodId":"dates","servings":1}]'::jsonb, null, 11),
  ('p-pb', 'Banana & peanut butter', 'snack', array['gain', 'maintain'], '[{"foodId":"banana","servings":1},{"foodId":"peanut-butter","servings":2}]'::jsonb, null, 12),
  ('p-protein', 'Protein bar & almonds', 'snack', array['gain'], '[{"foodId":"protein-bar","servings":1},{"foodId":"almonds","servings":1}]'::jsonb, null, 13)
on conflict (id) do nothing;
