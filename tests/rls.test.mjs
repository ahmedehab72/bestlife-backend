import { PGlite } from "@electric-sql/pglite";
import fs from "node:fs";
import path from "node:path";

import { fileURLToPath } from "node:url";
const dir = fileURLToPath(new URL("../supabase/migrations", import.meta.url));
const db = new PGlite();
await db.exec(`
  create role anon nologin; create role authenticated nologin;
  create schema auth;
  create table auth.users (id uuid primary key default gen_random_uuid(), email text, phone text, raw_user_meta_data jsonb default '{}');
  create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
  grant usage on schema auth to anon, authenticated; grant usage on schema public to anon, authenticated;
  create schema storage;
  create table storage.buckets (id text primary key, name text, public boolean default false, file_size_limit bigint, allowed_mime_types text[]);
  create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid);
  alter table storage.objects enable row level security;
  create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
  grant usage on schema storage to anon, authenticated;
`);
const files = fs.readdirSync(dir).filter((f) => f.endsWith(".sql")).sort();
for (const f of files) {
  try { await db.exec(fs.readFileSync(path.join(dir, f), "utf8").replace(/create extension[^;]*;/gi, "")); console.log("OK  ", f); }
  catch (e) { console.log("FAIL", f, "-", e.message); process.exit(1); }
}
await db.exec(`grant select, insert, update, delete on all tables in schema public to authenticated; grant select on all tables in schema public to anon; grant usage on all sequences in schema public to authenticated;`);

const as = async (uid) => { await db.exec(`reset role; select set_config('request.jwt.claim.sub', '${uid ?? ""}', false); set role authenticated;`); };
const q = async (label, sql, expectErr) => {
  try { const r = await db.query(sql); console.log(expectErr ? "UNEXPECTED OK" : "ok  ", label, JSON.stringify(r.rows).slice(0, 160)); return r.rows; }
  catch (e) { console.log(expectErr ? "ok  " : "FAIL", label, expectErr ? "-> blocked: " + e.message : e.message); }
};

const A = "11111111-1111-1111-1111-111111111111", B = "22222222-2222-2222-2222-222222222222", ADM = "33333333-3333-3333-3333-333333333333";
await db.exec(`reset role;
  insert into auth.users (id, email, raw_user_meta_data) values ('${A}','a@x.com','{"name":"Aya"}'),('${B}','b@x.com','{"name":"Bo"}'),('${ADM}','admin@x.com','{}');
  insert into public.admins (user_id) values ('${ADM}');`);
await q("profile auto-created by trigger", `select count(*)::int as n from public.profiles`);

await as(A);
await q("A inserts own drink", `insert into public.drink_logs (user_id, type_id, amount_ml) values ('${A}','water',250) returning id`);
await q("A cannot insert drink for B", `insert into public.drink_logs (user_id, type_id, amount_ml) values ('${B}','water',250)`, true);
await as(B);
await q("B sees none of A's drinks", `select count(*)::int as n from public.drink_logs`);
await q("B cannot ban themself", `update public.profiles set banned = true where id = '${B}' returning banned`);
await q("B cannot call admin_overview", `select public.admin_overview()`, true);
await q("B cannot become admin", `insert into public.admins (user_id) values ('${B}')`, true);
await q("B can read announcements (none yet)", `select count(*)::int as n from public.announcements`);
await q("B cannot publish announcement", `insert into public.announcements (title, body) values ('x','y')`, true);
await q("B sends support message", `insert into public.support_messages (user_id, subject, message) values ('${B}','Hi','Help') returning id`);
await q("B cannot self-reply", `insert into public.support_messages (user_id, subject, message, reply) values ('${B}','Hi','Help','fake')`, true);
await q("B reads exercises (seeded)", `select count(*)::int as n from public.exercises`);
await q("B reads meal plans (seeded)", `select count(*)::int as n from public.meal_plans`);
await q("B reads moves (seeded)", `select count(*)::int as n from public.moves`);
await q("B cannot edit moves", `update public.moves set name='hacked'`);
await q("  ...moves unchanged", `select count(*)::int as n from public.moves where name='hacked'`);
await q("B adds own check-in", `insert into public.progress_checkins (user_id, date, weight_kg, photo_path) values ('${B}', current_date, 80.5, '${B}/a.jpg') returning id`);
await q("B cannot add check-in for A", `insert into public.progress_checkins (user_id, date) values ('${A}', current_date)`, true);
await q("B cannot read A's photo path", `select count(*)::int as n from public.progress_checkins where user_id = '${A}'`);
await q("B sets own profile photo", `update public.profiles set avatar_path = '${B}/a.jpg' where id = '${B}' returning avatar_path`);
await q("B cannot point at A's photo", `update public.profiles set avatar_path = '${A}/a.jpg' where id = '${B}'`, true);
await db.exec("reset role; grant select, insert, delete on storage.objects to authenticated;");
await as(B);
await q("B uploads own photo", `insert into storage.objects (bucket_id, name) values ('avatars', '${B}/a.jpg')`);
await q("B cannot upload into A's folder", `insert into storage.objects (bucket_id, name) values ('avatars', '${A}/a.jpg')`, true);
await as(A);
await q("A cannot see B's photo (expect 0)", `select count(*)::int as n from storage.objects where bucket_id = 'avatars'`);
await as(ADM);
await q("admin sees B's photo (expect 1)", `select count(*)::int as n from storage.objects where bucket_id = 'avatars'`);
await as(B);
await q("B reads drink types (seeded)", `select count(*)::int as n from public.drink_types`);
await q("B cannot edit drink types", `update public.drink_types set name='hacked'`);
await q("  ...drink types unchanged", `select count(*)::int as n from public.drink_types where name='hacked'`);
await q("B adds own food", `insert into public.user_foods (user_id, name, calories) values ('${B}','Koshary',350) returning id`);
await q("B cannot add food for A", `insert into public.user_foods (user_id, name, calories) values ('${A}','x',1)`, true);
await q("B adds own meal", `insert into public.user_meals (user_id, name, type, items) values ('${B}','My lunch','lunch','[]') returning id`);
await q("B adds a meal photo", `insert into public.user_meals (user_id, name, type, items, image_path) values ('${B}','Photo meal','lunch','[]','${B}/meals/m.jpg') returning id`);
await q("B cannot point a meal at A's photo", `insert into public.user_meals (user_id, name, type, items, image_path) values ('${B}','x','lunch','[]','${A}/meals/m.jpg')`, true);
await q("B sees only own foods", `select count(*)::int as n from public.user_foods`);
await q("B cannot edit exercises", `update public.exercises set name='hacked'`);
await q("  ...check nothing changed", `select count(*)::int as n from public.exercises where name='hacked'`);

await q("six gym days, five moves each with sets", `select id, jsonb_array_length(moves) as n from public.exercises where id like 'gym-day-%'`);
await q("  ...moves missing from the library (want 0)", `select count(*)::int as missing from public.exercises e, jsonb_array_elements(e.moves) m where e.id like 'gym-day-%' and not exists (select 1 from public.moves where id = m->>'move_id' and active)`);
await q("gym has only the six days (want 6)", `select count(*)::int as n from public.exercises where category = 'gym'`);
await q("other workouts have exactly one move (want 14, 14)", `select count(*)::int as total, count(*) filter (where jsonb_array_length(moves) = 1)::int as one_move from public.exercises where category <> 'gym'`);
await q("  ...their moves missing from the library (want 0)", `select count(*)::int as missing from public.exercises e, jsonb_array_elements(e.moves) m where e.category <> 'gym' and not exists (select 1 from public.moves where id = m->>'move_id' and active and category = e.category)`);
await q("B saves a training plan", `insert into public.training_plans (user_id, plan) values ('${B}', '{"id":"p"}') returning user_id`);
await q("B logs a gym workout", `insert into public.training_logs (user_id, title, date, duration_sec, moves) values ('${B}', 'Legs', current_date, 3000, '[]') returning title`);
await q("B cannot log a workout for A", `insert into public.training_logs (user_id, title, date, duration_sec, moves) values ('${A}', 'Legs', current_date, 3000, '[]')`, true);
await q("B counts an AI plan request", `insert into public.ai_plan_requests default values returning user_id`);
await q("B cannot erase the count", `delete from public.ai_plan_requests`);
await q("  ...still 1", `select count(*)::int as n from public.ai_plan_requests`);
await as(A);
await q("A sees none of B's plan or workouts (want 0)", `select (select count(*) from public.training_plans)::int + (select count(*) from public.training_logs)::int as n`);

await as(ADM);
await q("admin overview", `select public.admin_overview() as o`);
await q("admin signups by day", `select count(*)::int as days from public.admin_signups_by_day(30)`);
await q("admin users list", `select name, email from public.admin_users_list('a', 25, 0)`);
await q("admin sees support", `select subject from public.admin_support_list('open', 25, 0)`);
await q("admin bans B", `select public.admin_set_banned('${B}', true)`);
await q("admin user detail", `select public.admin_user_detail('${A}') -> 'totals' as t`);
await q("admin publishes announcement", `insert into public.announcements (title, body) values ('Hello','World') returning id`);
await q("admin unbans B", `select public.admin_set_banned('${B}', false)`);
await q("admin sends notification to B", `select public.admin_send_notification(array['${B}']::uuid[], 'system', 'Hi', 'Welcome', 'dashboard') as sent`);
await q("admin replies to B's support message", `select public.admin_reply_support(id, 'We fixed it') from public.support_messages limit 1`);
await q("admin edits exercise", `update public.exercises set name = 'Renamed' where id = 'fb-plank' returning name`);
await q("audit log entries", `select action from public.audit_log order by id`);

await as(B);
await q("B sees own 2 notifications (admin note + support reply)", `select type from public.notifications order by created_at`);
await q("B cannot insert a notification", `insert into public.notifications (user_id, type, title, body) values ('${B}','system','x','y')`, true);
await q("B cannot call the admin sender", `select public.admin_send_notification(null, 'system', 'x', 'y')`, true);
await q("B cannot call push_notification directly", `select public.push_notification(null, 'system', 'x', 'y')`, true);
await q("B marks notifications read", `select public.mark_notifications_read()`);
await q("B has no unread left", `select count(*)::int as unread from public.notifications where read_at is null`);
await as(A);
await q("A sees none of B's notifications", `select count(*)::int as n from public.notifications`);
await q("A deletes own account", `select public.delete_my_account()`, false);
await db.exec(`reset role`);
await q("A's data gone (cascade)", `select (select count(*) from public.profiles where id='${A}')::int as profiles, (select count(*) from public.drink_logs where user_id='${A}')::int as drinks`);
