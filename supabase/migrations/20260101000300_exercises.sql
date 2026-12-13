-- Exercise catalogue managed from the admin dashboard. The app falls back to its bundled list when offline.
create table public.exercises (
  id text primary key check (id ~ '^[a-z0-9-]{2,60}$'),
  name text not null check (char_length(name) between 1 and 120),
  category text not null check (category in ('yoga', 'gym', 'cardio', 'stretch', 'full-body')),
  muscle text check (muscle in ('legs', 'back', 'chest')),
  level text not null check (level in ('beginner', 'intermediate', 'advanced')),
  duration_min int not null check (duration_min between 1 and 240),
  kcal int not null check (kcal between 0 and 3000),
  description text not null default '' check (char_length(description) <= 500),
  -- key of a photo bundled in the app (e.g. ex-plank) or an https image URL; empty = category photo
  image text check (image is null or char_length(image) <= 500),
  active boolean not null default true,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger exercises_updated before update on public.exercises
  for each row execute function public.set_updated_at();

alter table public.exercises enable row level security;
create policy "users read active exercises" on public.exercises
  for select to authenticated using (active or public.is_admin());
create policy "admins insert exercises" on public.exercises
  for insert to authenticated with check (public.is_admin());
create policy "admins update exercises" on public.exercises
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "admins delete exercises" on public.exercises
  for delete to authenticated using (public.is_admin());

-- Starting catalogue (same exercises the app ships with)
insert into public.exercises (id, name, category, muscle, level, duration_min, kcal, description, image, sort) values
  ('cardio-jump-rope', 'Exercises with Jumping Rope', 'cardio', null, 'beginner', 10, 110, 'Skipping rounds with short breaks.', 'ex-jump-rope', 0),
  ('cardio-run', 'Easy Run', 'cardio', null, 'beginner', 30, 300, 'Steady conversational-pace run.', 'cat-cardio', 1),
  ('cardio-hiit', 'HIIT Blast', 'cardio', null, 'advanced', 25, 320, 'Intervals of max effort and short rest.', 'ex-pushup', 2),
  ('cardio-cycle', 'Cycling', 'cardio', null, 'beginner', 40, 340, 'Steady ride, indoor or outdoor.', 'fav-cycling', 3),
  ('fb-plank', 'Plank Exercises for abs', 'full-body', null, 'beginner', 5, 110, 'Core-strengthening plank holds.', 'ex-plank', 4),
  ('fb-circuit', 'Full Body Circuit', 'full-body', null, 'intermediate', 35, 300, 'Compound moves, minimal rest.', 'ex-athlete', 5),
  ('fb-bodyweight', 'Bodyweight Basics', 'full-body', null, 'beginner', 25, 180, 'No equipment needed.', 'ex-pushup', 6),
  ('fb-strength', 'Total Strength', 'full-body', null, 'advanced', 50, 400, 'Heavy compound lifts across the body.', null, 7),
  ('gym-dumbbell-curl', 'Exercises with Sitting Dumbbells', 'gym', 'back', 'beginner', 5, 110, 'Seated dumbbell curls and presses.', 'ex-curl', 8),
  ('gym-bench-press', 'Dumbbell Bench Press', 'gym', 'chest', 'beginner', 7, 110, 'Controlled presses on the bench.', 'ex-bench', 9),
  ('gym-push-up', 'Push-up Ladder', 'gym', 'chest', 'beginner', 10, 110, 'Progressive push-up sets.', 'ex-pushup', 10),
  ('gym-chest', 'Chest Press', 'gym', 'chest', 'intermediate', 40, 290, 'Bench press, flyes and push-ups.', 'ex-bench', 11),
  ('gym-leg-day', 'Leg Day', 'gym', 'legs', 'intermediate', 45, 320, 'Squats, lunges and leg press.', 'ex-athlete', 12),
  ('gym-glutes', 'Glute Builder', 'gym', 'legs', 'beginner', 30, 210, 'Hip thrusts, bridges and step-ups.', null, 13),
  ('gym-back', 'Back Strength', 'gym', 'back', 'intermediate', 40, 280, 'Rows, pull-downs and deadlifts.', 'ex-curl', 14),
  ('gym-posture', 'Posture Fix', 'gym', 'back', 'beginner', 20, 110, 'Light band work for upper back.', 'ex-stretch-arm', 15),
  ('yoga-morning-flow', 'Morning Flow', 'yoga', null, 'beginner', 20, 80, 'Gentle sun-salutation sequence to wake the body up.', 'cat-yoga', 16),
  ('yoga-power', 'Power Yoga', 'yoga', null, 'intermediate', 40, 220, 'Strength-building flow with longer holds.', null, 17),
  ('yoga-evening', 'Evening Wind-down', 'yoga', null, 'beginner', 15, 50, 'Slow stretches to prepare for sleep.', null, 18),
  ('stretch-arm', 'Full Shot Man Stretching Arm', 'stretch', null, 'beginner', 30, 110, 'Band stretches for arms and shoulders.', 'ex-stretch-arm', 19),
  ('stretch-full', 'Full Body Stretch', 'stretch', null, 'beginner', 15, 45, 'Head-to-toe mobility routine.', null, 20),
  ('stretch-desk', 'Desk Reset', 'stretch', null, 'beginner', 8, 25, 'Quick neck, shoulder and wrist relief.', null, 21),
  ('athlete-mono', 'Athlete Practicing Monochrome', 'gym', 'chest', 'beginner', 50, 280, 'Heavy dumbbell session.', 'ex-athlete', 22)
on conflict (id) do nothing;
