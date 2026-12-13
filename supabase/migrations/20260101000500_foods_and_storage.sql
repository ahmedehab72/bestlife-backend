-- Food database managed from the admin dashboard + a public bucket for admin-uploaded images.

create table public.foods (
  id text primary key check (id ~ '^[a-z0-9-]{2,60}$'),
  name text not null check (char_length(name) between 1 and 120),
  serving text not null check (char_length(serving) between 1 and 60),
  calories int not null check (calories between 0 and 5000),
  protein numeric(6, 1) not null default 0 check (protein >= 0),
  carbs numeric(6, 1) not null default 0 check (carbs >= 0),
  fat numeric(6, 1) not null default 0 check (fat >= 0),
  active boolean not null default true,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger foods_updated before update on public.foods
  for each row execute function public.set_updated_at();

alter table public.foods enable row level security;
create policy "users read active foods" on public.foods
  for select to authenticated using (active or public.is_admin());
create policy "admins insert foods" on public.foods
  for insert to authenticated with check (public.is_admin());
create policy "admins update foods" on public.foods
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admins delete foods" on public.foods
  for delete to authenticated using (public.is_admin());

insert into public.foods (id, name, serving, calories, protein, carbs, fat, sort) values
  ('egg-boiled', 'Boiled Egg', '1 large', 78, 6, 0.6, 5, 0),
  ('omelette', 'Omelette', '2 eggs', 190, 13, 1, 15, 1),
  ('foul', 'Foul Medames', '1 cup', 220, 13, 33, 4, 2),
  ('falafel', 'Falafel (Ta''ameya)', '3 pieces', 200, 8, 21, 10, 3),
  ('oats', 'Oatmeal', '1 cup cooked', 160, 6, 27, 3, 4),
  ('yogurt', 'Greek Yogurt', '170 g', 100, 17, 6, 0.7, 5),
  ('white-cheese', 'White Cheese', '50 g', 130, 8, 2, 10, 6),
  ('baladi-bread', 'Baladi Bread', '1 loaf', 190, 7, 38, 1, 7),
  ('toast', 'Whole Wheat Toast', '1 slice', 80, 4, 14, 1, 8),
  ('honey', 'Honey', '1 tbsp', 64, 0, 17, 0, 9),
  ('chicken-grilled', 'Grilled Chicken Breast', '150 g', 250, 46, 0, 5, 10),
  ('chicken-fried', 'Fried Chicken', '1 piece', 290, 21, 10, 19, 11),
  ('beef-kofta', 'Kofta', '3 pieces', 330, 24, 6, 23, 12),
  ('beef-steak', 'Beef Steak', '150 g', 380, 38, 0, 24, 13),
  ('fish-grilled', 'Grilled Fish', '150 g', 210, 36, 0, 7, 14),
  ('tuna', 'Tuna (canned)', '1 can', 120, 26, 0, 1, 15),
  ('shawarma', 'Chicken Shawarma Sandwich', '1 sandwich', 480, 30, 42, 20, 16),
  ('koshari', 'Koshari', '1 plate', 520, 16, 92, 10, 17),
  ('molokhia', 'Molokhia', '1 cup', 90, 6, 10, 3, 18),
  ('mahshi', 'Mahshi (Stuffed Veg)', '4 pieces', 260, 6, 42, 8, 19),
  ('lentil-soup', 'Lentil Soup', '1 bowl', 180, 12, 30, 2, 20),
  ('pizza', 'Pizza Slice', '1 slice', 285, 12, 36, 10, 21),
  ('burger', 'Beef Burger', '1 burger', 540, 28, 40, 29, 22),
  ('rice', 'White Rice', '1 cup cooked', 205, 4, 45, 0.4, 23),
  ('brown-rice', 'Brown Rice', '1 cup cooked', 215, 5, 45, 1.8, 24),
  ('pasta', 'Pasta', '1 cup cooked', 220, 8, 43, 1.3, 25),
  ('potato-boiled', 'Boiled Potato', '1 medium', 160, 4, 37, 0.2, 26),
  ('fries', 'French Fries', '1 medium', 365, 4, 48, 17, 27),
  ('sweet-potato', 'Sweet Potato', '1 medium', 112, 2, 26, 0.1, 28),
  ('salad', 'Green Salad', '1 bowl', 45, 2, 8, 0.5, 29),
  ('cucumber', 'Cucumber', '1 medium', 30, 1, 7, 0.2, 30),
  ('tomato', 'Tomato', '1 medium', 22, 1, 5, 0.2, 31),
  ('broccoli', 'Broccoli', '1 cup', 55, 4, 11, 0.6, 32),
  ('carrot', 'Carrot', '1 medium', 25, 0.6, 6, 0.1, 33),
  ('banana', 'Banana', '1 medium', 105, 1.3, 27, 0.4, 34),
  ('apple', 'Apple', '1 medium', 95, 0.5, 25, 0.3, 35),
  ('orange', 'Orange', '1 medium', 62, 1.2, 15, 0.2, 36),
  ('dates', 'Dates', '3 pieces', 200, 1.7, 54, 0.2, 37),
  ('mango', 'Mango', '1 cup', 100, 1.4, 25, 0.6, 38),
  ('grapes', 'Grapes', '1 cup', 104, 1.1, 27, 0.2, 39),
  ('watermelon', 'Watermelon', '1 cup', 46, 0.9, 11, 0.2, 40),
  ('almonds', 'Almonds', '28 g', 165, 6, 6, 14, 41),
  ('peanut-butter', 'Peanut Butter', '1 tbsp', 95, 4, 3, 8, 42),
  ('protein-bar', 'Protein Bar', '1 bar', 210, 20, 22, 7, 43),
  ('chips', 'Potato Chips', '1 small bag', 150, 2, 15, 10, 44),
  ('chocolate', 'Dark Chocolate', '30 g', 170, 2, 13, 12, 45),
  ('basbousa', 'Basbousa', '1 piece', 250, 3, 40, 9, 46),
  ('kunafa', 'Kunafa', '1 piece', 340, 6, 38, 18, 47),
  ('ice-cream', 'Ice Cream', '1 scoop', 140, 2, 16, 7, 48),
  ('olive-oil', 'Olive Oil', '1 tbsp', 120, 0, 0, 14, 49),
  ('hummus', 'Hummus', '3 tbsp', 100, 4, 9, 6, 50),
  ('tahini', 'Tahini', '1 tbsp', 90, 3, 3, 8, 51)
on conflict (id) do nothing;

-- Public bucket for exercise / meal photos (anyone can view; only admins can upload or delete)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('content', 'content', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "admins upload content" on storage.objects
  for insert to authenticated with check (bucket_id = 'content' and public.is_admin());
create policy "admins update content" on storage.objects
  for update to authenticated using (bucket_id = 'content' and public.is_admin());
create policy "admins delete content" on storage.objects
  for delete to authenticated using (bucket_id = 'content' and public.is_admin());
