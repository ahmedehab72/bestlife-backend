-- Gym keeps only the six ready-made gym days. Every other workout starts with one move; admins add more from the dashboard.
-- Users' logs and schedules are not touched (they store the exercise id as plain text).

delete from public.exercises where id in (
  'gym-dumbbell-curl', 'gym-bench-press', 'gym-push-up', 'gym-chest', 'gym-leg-day', 'gym-glutes', 'gym-back', 'gym-posture', 'athlete-mono'
);

update public.exercises e
set moves = jsonb_build_array(jsonb_build_object('move_id', v.move_id, 'seconds', v.seconds, 'rest', 0))
from (values
  ('cardio-jump-rope', 'car-rope-jumping', 45),
  ('cardio-run', 'car-running-treadmill', 45),
  ('cardio-hiit', 'car-mountain-climbers', 45),
  ('cardio-cycle', 'car-bicycling-stationary', 45),
  ('fb-plank', 'ful-plank', 45),
  ('fb-circuit', 'ful-bodyweight-walking-lunge', 45),
  ('fb-bodyweight', 'ful-bodyweight-squat', 45),
  ('fb-strength', 'ful-clean-and-press', 45),
  ('yoga-morning-flow', 'yog-sun-salutation', 60),
  ('yoga-power', 'yog-warrior-ii', 60),
  ('yoga-evening', 'yog-seated-spinal-twist', 60),
  ('stretch-arm', 'str-triceps-stretch', 60),
  ('stretch-full', 'str-hamstring-stretch', 60),
  ('stretch-desk', 'str-upper-back-stretch', 60)
) as v(id, move_id, seconds)
where e.id = v.id;
