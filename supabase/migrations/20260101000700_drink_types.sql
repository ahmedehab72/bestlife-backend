-- Drink catalogue managed from the admin dashboard (water & drinks). The app falls back to its bundled list when offline.
-- drink_logs.type_id has no foreign key on purpose: old logs keep working if a drink is hidden or deleted.
create table public.drink_types (
  id text primary key check (id ~ '^[a-z0-9-]{2,60}$'),
  name text not null check (char_length(name) between 1 and 80),
  category text not null default 'other' check (category in ('water', 'hot', 'cold', 'dairy', 'juice', 'energy', 'other')),
  -- 0..1 share of the volume that counts toward hydration
  hydration numeric(3, 2) not null default 1 check (hydration between 0 and 1),
  caffeine_per_100ml numeric(5, 1) not null default 0 check (caffeine_per_100ml between 0 and 500),
  kcal_per_100ml numeric(5, 1) not null default 0 check (kcal_per_100ml between 0 and 900),
  sugar_g_per_100ml numeric(5, 1) not null default 0 check (sugar_g_per_100ml between 0 and 100),
  -- one of the icons bundled in the app
  icon text not null default 'Droplet' check (icon in ('Droplet', 'Coffee', 'CupSoda', 'GlassWater', 'Milk', 'Sparkles', 'Blend', 'Zap', 'Leaf', 'Citrus', 'Flame', 'Snowflake')),
  image text check (image is null or char_length(image) <= 500),
  description text not null default '' check (char_length(description) <= 500),
  benefits text[] not null default '{}',
  tip text not null default '' check (char_length(tip) <= 300),
  active boolean not null default true,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger drink_types_updated before update on public.drink_types
  for each row execute function public.set_updated_at();

alter table public.drink_types enable row level security;
create policy "users read active drink types" on public.drink_types
  for select to authenticated using (active or public.is_admin());
create policy "admins insert drink types" on public.drink_types
  for insert to authenticated with check (public.is_admin());
create policy "admins update drink types" on public.drink_types
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admins delete drink types" on public.drink_types
  for delete to authenticated using (public.is_admin());

insert into public.drink_types (id, name, category, hydration, caffeine_per_100ml, kcal_per_100ml, sugar_g_per_100ml, icon, description, benefits, tip, sort) values
  ('water', 'Water', 'water', 1, 0, 0, 0, 'Droplet', 'Plain water: zero calories and the gold standard for hydration.', array['Best hydration','No calories or sugar','Helps focus and digestion'], 'The best choice. Sip steadily through the day rather than all at once.', 0),
  ('sparkling', 'Sparkling Water', 'water', 1, 0, 0, 0, 'Sparkles', 'Carbonated water, a fizzy swap for still water.', array['Hydrates like water','Zero calories','Can feel more filling'], 'A fizzy swap for water. Check the label for added sugar.', 1),
  ('lemon-water', 'Lemon Water', 'water', 0.98, 0, 2, 0.3, 'Citrus', 'Water with a squeeze of fresh lemon.', array['Makes water easier to drink','A little vitamin C','Almost no calories'], 'Add the lemon to cold water in the morning for an easy habit.', 2),
  ('coconut-water', 'Coconut Water', 'water', 0.95, 0, 19, 3.7, 'Droplet', 'Naturally sweet water from young coconuts, rich in potassium.', array['Natural electrolytes','Rich in potassium','Lighter than juice'], 'Great after a workout. Pick unsweetened bottles.', 3),
  ('tea', 'Tea', 'hot', 0.95, 20, 1, 0, 'Leaf', 'Black tea, hot or iced.', array['Hydrates almost like water','Contains antioxidants','Gentle caffeine'], 'Unsweetened tea hydrates almost as well as water.', 4),
  ('green-tea', 'Green Tea', 'hot', 0.97, 12, 1, 0, 'Leaf', 'Lightly caffeinated tea packed with antioxidants.', array['Antioxidants','Low caffeine','Calm alertness'], 'Let the water cool a little before brewing so it stays smooth.', 5),
  ('herbal-tea', 'Herbal Tea', 'hot', 1, 0, 1, 0, 'Leaf', 'Caffeine-free infusions such as mint, chamomile or anise.', array['No caffeine','Soothing before bed','Hydrating'], 'A good evening drink when you want something warm.', 6),
  ('karkade', 'Karkade (Hibiscus)', 'cold', 0.97, 0, 4, 0.8, 'Flame', 'Tart hibiscus infusion, served hot or cold.', array['Caffeine-free','Rich in antioxidants','Refreshing'], 'Go light on the sugar to keep it a healthy choice.', 7),
  ('coffee', 'Coffee', 'hot', 0.8, 40, 1, 0, 'Coffee', 'Brewed coffee without sugar or milk.', array['Boosts alertness','Antioxidants','Few calories'], 'Keep caffeine under 400 mg a day and avoid it late in the evening.', 8),
  ('iced-coffee', 'Iced Coffee', 'cold', 0.8, 30, 8, 1.5, 'Snowflake', 'Cold coffee, usually with a little milk.', array['Boosts alertness','Refreshing in the heat'], 'Sweet syrups add up fast, so ask for less.', 9),
  ('hot-chocolate', 'Hot Chocolate', 'hot', 0.85, 2, 77, 9, 'Flame', 'Cocoa with milk and sugar.', array['Comforting','Provides calcium'], 'A treat: it counts as food as well as a drink.', 10),
  ('milk', 'Milk', 'dairy', 0.9, 0, 50, 5, 'Milk', 'Cow''s milk, a source of protein and calcium.', array['Protein and calcium','Keeps you full','Hydrating'], 'Adds protein and calcium. Counts toward your calories too.', 11),
  ('ayran', 'Ayran / Laban', 'dairy', 0.92, 0, 35, 2.5, 'Milk', 'Salted yoghurt drink, popular with meals.', array['Probiotics','Protein','Cooling'], 'Choose the unsweetened kind and mind the salt.', 12),
  ('juice', 'Juice', 'juice', 0.85, 0, 45, 10, 'GlassWater', 'Fruit juice, fresh or packaged.', array['Vitamins','Tastes good'], 'Naturally sweet but sugary: a small glass is plenty.', 13),
  ('sugarcane', 'Sugarcane Juice', 'juice', 0.8, 0, 73, 17, 'GlassWater', 'Freshly pressed sugarcane.', array['Quick energy','Cooling in the heat'], 'Very sugary: keep it for the occasional treat.', 14),
  ('smoothie', 'Smoothie', 'juice', 0.8, 0, 60, 11, 'Blend', 'Blended fruit, yoghurt or milk.', array['Fibre and vitamins','Filling','Easy snack'], 'Filling and nutritious, but it counts as food as well as drink.', 15),
  ('protein-shake', 'Protein Shake', 'dairy', 0.85, 0, 60, 3, 'Blend', 'Whey or plant protein mixed with water or milk.', array['Muscle recovery','High protein'], 'Best within a couple of hours after training.', 16),
  ('sports-drink', 'Sports Drink', 'other', 0.9, 0, 26, 6, 'Zap', 'Electrolyte drink for long, sweaty sessions.', array['Replaces electrolytes','Quick carbs'], 'Only needed for workouts longer than an hour. Otherwise water is better.', 17),
  ('soda', 'Soda', 'other', 0.75, 10, 42, 10.6, 'CupSoda', 'Sweetened fizzy drink.', array['Occasional treat'], 'High in sugar and low in nutrition. Keep it occasional.', 18),
  ('energy', 'Energy Drink', 'energy', 0.7, 32, 45, 11, 'Zap', 'Caffeinated drink with added sugar.', array['Short-term alertness'], 'High caffeine and sugar. Best kept occasional.', 19)
on conflict (id) do nothing;
