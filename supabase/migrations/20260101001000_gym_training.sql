-- Gym training: six ready-made gym days (sets x reps), each user's monthly plan, and what they really lifted.

-- Lower-abs exercise that beginners can do (free-exercise-db, public domain).
insert into public.moves (id, name, category, muscle, level, equipment, primary_muscles, secondary_muscles, instructions, frames, sort) values
  ('gym-lying-leg-raise', 'Lying Leg Raise', 'gym', 'core', 'beginner', 'body only', array['abdominals']::text[], array[]::text[], array[
    'Lie with your back flat on a bench and your legs extended in front of you off the end.',
    'Place your hands under your glutes with your palms down, or by the sides holding on to the bench. This is your starting position.',
    'Keep your legs as straight as possible and raise them until they make a 90-degree angle with the floor. Exhale as you lift and hold for a second at the top.',
    'Inhale and slowly lower your legs back to the starting position.'
  ]::text[], array['https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Flat_Bench_Lying_Leg_Raise/0.jpg','https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Flat_Bench_Lying_Leg_Raise/1.jpg']::text[], 49)
on conflict (id) do nothing;

-- exercises.moves items may now also have: sets, reps_min, reps_max, unit ("reps" | "sec") and focus.
-- Items with "sets" are strength workouts; items without it keep working as timed ones.
insert into public.exercises (id, name, category, muscle, level, duration_min, kcal, description, image, sort, moves) values
  ('gym-day-chest', 'Chest Day', 'gym', 'chest', 'beginner', 50, 280, 'Every part of the chest: middle, upper, lower, outer and inner.', 'ex-bench', -10, '[
    {"move_id":"gym-barbell-bench-press-medium-grip","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":120,"seconds":45,"focus":"Middle chest"},
    {"move_id":"gym-incline-dumbbell-press","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":90,"seconds":45,"focus":"Upper chest"},
    {"move_id":"gym-decline-barbell-bench-press","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":90,"seconds":45,"focus":"Lower chest"},
    {"move_id":"gym-butterfly","sets":3,"reps_min":10,"reps_max":15,"unit":"reps","rest":60,"seconds":45,"focus":"Inner chest"},
    {"move_id":"gym-dumbbell-flyes","sets":3,"reps_min":10,"reps_max":15,"unit":"reps","rest":60,"seconds":45,"focus":"Outer chest"}
  ]'::jsonb),
  ('gym-day-back', 'Back Day', 'gym', 'back', 'beginner', 50, 290, 'Width, thickness and a strong lower back.', 'ex-curl', -9, '[
    {"move_id":"gym-wide-grip-lat-pulldown","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":90,"seconds":45,"focus":"Lats (width)"},
    {"move_id":"gym-bent-over-barbell-row","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":120,"seconds":45,"focus":"Upper back (thickness)"},
    {"move_id":"gym-seated-cable-rows","sets":3,"reps_min":10,"reps_max":12,"unit":"reps","rest":90,"seconds":45,"focus":"Middle back"},
    {"move_id":"gym-one-arm-dumbbell-row","sets":3,"reps_min":10,"reps_max":12,"unit":"reps","rest":60,"seconds":45,"focus":"Lats (each side)"},
    {"move_id":"gym-hyperextensions-back-extensions","sets":3,"reps_min":12,"reps_max":15,"unit":"reps","rest":60,"seconds":45,"focus":"Lower back"}
  ]'::jsonb),
  ('gym-day-legs', 'Leg Day', 'gym', 'legs', 'beginner', 55, 340, 'Knees, front thigh, back thigh, lunges and calves.', 'ex-athlete', -8, '[
    {"move_id":"gym-barbell-squat","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":120,"seconds":45,"focus":"Knees & whole leg"},
    {"move_id":"gym-lying-leg-curls","sets":3,"reps_min":10,"reps_max":12,"unit":"reps","rest":75,"seconds":45,"focus":"Back thigh (hamstrings)"},
    {"move_id":"gym-leg-extensions","sets":3,"reps_min":10,"reps_max":15,"unit":"reps","rest":75,"seconds":45,"focus":"Front thigh (quads)"},
    {"move_id":"gym-barbell-lunge","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":90,"seconds":45,"focus":"Lunge: thighs & glutes"},
    {"move_id":"gym-standing-calf-raises","sets":4,"reps_min":12,"reps_max":15,"unit":"reps","rest":45,"seconds":45,"focus":"Calves"}
  ]'::jsonb),
  ('gym-day-shoulders', 'Shoulder Day', 'gym', 'shoulders', 'beginner', 45, 240, 'Front, side and rear shoulder for a balanced shape.', null, -7, '[
    {"move_id":"gym-dumbbell-shoulder-press","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":90,"seconds":45,"focus":"Whole shoulder"},
    {"move_id":"gym-side-lateral-raise","sets":3,"reps_min":12,"reps_max":15,"unit":"reps","rest":60,"seconds":45,"focus":"Side shoulder"},
    {"move_id":"gym-reverse-flyes","sets":3,"reps_min":12,"reps_max":15,"unit":"reps","rest":60,"seconds":45,"focus":"Rear shoulder"},
    {"move_id":"gym-front-dumbbell-raise","sets":3,"reps_min":10,"reps_max":15,"unit":"reps","rest":60,"seconds":45,"focus":"Front shoulder"},
    {"move_id":"gym-face-pull","sets":3,"reps_min":12,"reps_max":15,"unit":"reps","rest":60,"seconds":45,"focus":"Rear shoulder & traps"}
  ]'::jsonb),
  ('gym-day-arms', 'Arm Day', 'gym', 'arms', 'beginner', 45, 220, 'Biceps and triceps, one after the other.', 'ex-curl', -6, '[
    {"move_id":"gym-barbell-curl","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":75,"seconds":45,"focus":"Biceps"},
    {"move_id":"gym-triceps-pushdown","sets":3,"reps_min":10,"reps_max":12,"unit":"reps","rest":60,"seconds":45,"focus":"Triceps"},
    {"move_id":"gym-hammer-curls","sets":3,"reps_min":10,"reps_max":12,"unit":"reps","rest":60,"seconds":45,"focus":"Forearm & outer biceps"},
    {"move_id":"gym-lying-triceps-press","sets":3,"reps_min":8,"reps_max":12,"unit":"reps","rest":75,"seconds":45,"focus":"Triceps (long head)"},
    {"move_id":"gym-seated-dumbbell-curl","sets":3,"reps_min":10,"reps_max":12,"unit":"reps","rest":60,"seconds":45,"focus":"Biceps peak"}
  ]'::jsonb),
  ('gym-day-core', 'Abs Day', 'gym', 'core', 'beginner', 30, 150, 'Upper abs, lower abs, sides and deep core.', 'ex-plank', -5, '[
    {"move_id":"gym-cable-crunch","sets":3,"reps_min":12,"reps_max":15,"unit":"reps","rest":60,"seconds":45,"focus":"Upper abs"},
    {"move_id":"gym-lying-leg-raise","sets":3,"reps_min":10,"reps_max":15,"unit":"reps","rest":60,"seconds":45,"focus":"Lower abs"},
    {"move_id":"gym-russian-twist","sets":3,"reps_min":16,"reps_max":24,"unit":"reps","rest":45,"seconds":45,"focus":"Sides (obliques)"},
    {"move_id":"gym-crunches","sets":3,"reps_min":15,"reps_max":20,"unit":"reps","rest":45,"seconds":45,"focus":"Upper abs"},
    {"move_id":"gym-plank","sets":3,"reps_min":30,"reps_max":60,"unit":"sec","rest":45,"seconds":45,"focus":"Deep core"}
  ]'::jsonb)
on conflict (id) do nothing;

-- One plan per user. The app owns the shape of `plan` (TrainingPlan in the app's types).
create table public.training_plans (
  user_id uuid primary key references auth.users (id) on delete cascade,
  plan jsonb not null check (jsonb_typeof(plan) = 'object' and pg_column_size(plan) < 200000),
  updated_at timestamptz not null default now()
);
create trigger training_plans_updated before update on public.training_plans for each row execute function public.set_updated_at();
alter table public.training_plans enable row level security;
create policy "own training plan" on public.training_plans for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Every finished strength workout with each set's weight and reps.
create table public.training_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  plan_session_id uuid,
  title text not null check (char_length(title) between 1 and 120),
  date date not null,
  at timestamptz not null default now(),
  duration_sec int not null check (duration_sec between 0 and 86400),
  kcal int not null default 0 check (kcal between 0 and 5000),
  feel text check (feel in ('easy', 'right', 'hard')),
  light boolean not null default false,
  moves jsonb not null check (jsonb_typeof(moves) = 'array' and pg_column_size(moves) < 100000)
);
create index training_logs_user_at on public.training_logs (user_id, at desc);
alter table public.training_logs enable row level security;
create policy "own training logs" on public.training_logs for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Counts AI plan requests so one user can't use up the free quota. Users can add and read, never delete.
create table public.ai_plan_requests (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  at timestamptz not null default now()
);
create index ai_plan_requests_user_at on public.ai_plan_requests (user_id, at desc);
alter table public.ai_plan_requests enable row level security;
create policy "read own plan requests" on public.ai_plan_requests for select to authenticated using (user_id = auth.uid());
create policy "add own plan requests" on public.ai_plan_requests for insert to authenticated with check (user_id = auth.uid());
