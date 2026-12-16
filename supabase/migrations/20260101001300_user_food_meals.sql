-- Which meals a user's own food belongs to (breakfast / lunch / dinner / snack). Empty = every meal.
alter table public.user_foods add column if not exists meals text[]
  check (meals is null or meals <@ array['breakfast', 'lunch', 'dinner', 'snack']::text[]);
