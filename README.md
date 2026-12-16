# BestLife backend

Supabase (Postgres + Auth + RLS) backend for the BestLife app, the admin dashboard and the future website.

## Layout
- `supabase/functions/chat/` – AI assistant Edge Function (Google Gemini, free tier). Needs the secret `GEMINI_API_KEY`.
- `supabase/config.toml` – project ref for the CLI.
- `supabase/migrations/` – schema and admin functions, applied in filename order.
- Migration `…0200_content_support.sql` adds announcements, support messages (with admin replies), `delete_my_account()` and `admin_user_detail()`.
- Migration `…0300_exercises.sql` adds the editable exercise catalogue (seeded with the app's 23 exercises).
- Migration `…0400_meal_plans.sql` adds the editable meal plans (seeded with the app's 14 plans).
- Migration `…0500_foods_and_storage.sql` adds the editable food database and the public `content` image bucket (admin uploads).
- Migration `…0600_moves_and_progress.sql` adds the exercise library `moves` (~100 seeded exercises with target muscles, steps, photos; admins upload GIFs), links workouts to moves (`exercises.moves`), and adds `progress_checkins` + a private `progress` photo bucket (each user only sees their own folder).
- Migration `…1200_profile_photos.sql` adds `profiles.avatar_path` and a private `avatars` bucket (each user only writes to their own folder; admins can view).
- Migration `…1300_meal_photos.sql` adds `user_meals.image_path`: a saved meal's photo, stored in the same private `avatars` bucket under `<user id>/meals/`.
- `tests/` – runs every migration on a local in-memory Postgres and checks the security rules (RLS, admin-only functions, account deletion). Run `npm install && npm test`.
- `supabase/make-admin.sql` – one-off script that promotes an existing user to admin.

## Apply to your Supabase project
Option A – SQL editor (no tooling): open the project's SQL editor and run each file in `supabase/migrations/`, in order.

Option B – CLI:
```bash
npx supabase login
npx supabase link --project-ref <your-project-ref>
npx supabase db push
```

## Make the first admin
1. Sign up once in the app (or Auth → Users → Add user in the dashboard).
2. Put that email in `supabase/make-admin.sql` and run it in the SQL editor.

## Security rules
- Only the **publishable** key goes in the apps. Never put the `service_role` / secret key in the app or the admin front-end.
- Users can only read/write their own rows (RLS). Admins get totals and the user list through `admin_*` functions, not direct access to users' logs.
- Every admin write is recorded in `audit_log`.

## Deploy the AI assistant
```bash
npx supabase login
npx supabase link --project-ref hzbpqntyitjvyxcdrsiw
npx supabase secrets set GEMINI_API_KEY=<your key>   # from aistudio.google.com/apikey; stays on the server, never in the app
# optional: npx supabase secrets set GEMINI_MODEL=gemini-3.5-flash-lite
npx supabase functions deploy chat
```
The function requires a signed-in user, limits each user to 30 messages/hour, refuses medical advice,
and only suggests links to a fixed list of app screens. Until it is deployed the app answers with its
built-in offline replies.

## Turn off email confirmation (development)
Dashboard → Authentication → Providers → Email → disable **Confirm email**, so sign-up logs in immediately.
Turn it back on before launch.
