// BestLife AI assistant. Called by the app with the user's JWT (verify_jwt = true).
// Provider: Google Gemini (free tier). Secrets:
//   supabase secrets set GEMINI_API_KEY=...            (required)
//   supabase secrets set GEMINI_MODEL=gemini-3.5-flash-lite (optional, to switch model without redeploying code)
import { createClient } from "jsr:@supabase/supabase-js@2";

const MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite";
const MARKER = "@@ACTIONS@@"; // separates the streamed reply text from the actions JSON
const MAX_MESSAGE_CHARS = 600;
const MAX_IMAGE_B64_CHARS = 4_500_000; // ~3.3 MB of image; the app compresses before sending
const IMAGE_MIMES = ["image/jpeg", "image/png", "image/webp"];
const HOURLY_LIMIT = 30;
const RETENTION_DAYS = 3; // chat messages older than this are deleted

// Screens the assistant is allowed to link to (the app maps these to real routes).
const ROUTES = ["exercise", "meal-plans", "water", "add-drink", "add-food", "dashboard", "progress", "goals"] as const;
const DRINKS = ["water", "coffee", "tea", "juice", "milk", "sparkling", "smoothie", "energy"] as const;
const MEALS = ["breakfast", "lunch", "dinner", "snack"] as const;
const CATEGORIES = ["cardio", "gym", "yoga", "stretch", "full-body"] as const;

const SYSTEM = `You are the BestLife assistant inside a fitness, nutrition and hydration app.
Give short, friendly, practical suggestions (max 3 sentences) based on what the user writes and on their "Today so far" numbers when provided.
Rules:
- You are not a doctor. Never diagnose, never give medical advice or medication/supplement dosing.
  If the user mentions pain, injury, illness, eating disorders or pregnancy, tell them to talk to a professional.
- Never suggest extreme diets, fasting beyond normal, or very low calories.
- Only use the numbers you are given. Never invent the user's data.
- Reply in the same language as the user (Arabic or English).
- Also suggest 0-3 actions inside the app.
Food photos: if the user sends a photo of food or a drink, identify what is visible, estimate sensible portions, and propose the items in "log" (use the meal that fits the time of day unless told otherwise).
- Say clearly that this is an estimate from a photo and may be off, and ask them to confirm or correct before logging.
- If the photo is not food, say so briefly and do not log anything. Never describe or comment on people in the photo.
Logging: when the user says they ALREADY drank or ate something ("I drank a glass of water", "had 2 eggs and toast"), propose logging it in "log".
- Questions, ideas and "what should I eat" suggestions never go in "log". Only food the user clearly ate, or clearly says they WILL eat.
- Plans: when the user says they will eat something later or on another day ("tomorrow I'll have grilled chicken and rice for lunch", "on Friday dinner is koshari"), propose it as a food item with "daysAhead" = how many days from today (1 = tomorrow ... 6; use "Today is ..." below to work out weekdays). Planned food goes to the user's weekly planner. If the user names a time ("breakfast at 11"), put it in "time" as 24-hour HH:MM; otherwise omit it. Use daysAhead 0 (or omit it) for food already eaten. Never plan more than 6 days ahead, and never plan drinks.
- The user must confirm before anything is saved, so end the reply by asking if they want you to log it (or add it to their planner for plans).
- Estimate calories/macros for the whole quantity eaten, sensibly and conservatively; say they are estimates.
- Drink: {"kind":"drink","type": one of ${JSON.stringify(DRINKS)},"amountMl": number}. A glass is 250 ml, a cup 200 ml, a bottle 500 ml, a can 330 ml.
- Food: {"kind":"food","name": string (include the quantity, e.g. "2 boiled eggs"),"meal": one of ${JSON.stringify(MEALS)},"calories": number,"protein": number,"carbs": number,"fat": number,"daysAhead"?: integer 0-6,"time"?: "HH:MM" 24h}
- At most 5 log items.
Output format (plain text, no markdown, no JSON around the reply):
1. First the reply text.
2. Only if you have in-app actions or log items, then a new line containing exactly ${MARKER}, followed on the next line by ONE JSON object:
   {"suggestions": [{"label": string, "route": one of ${JSON.stringify(ROUTES)}, "category"?: one of ${JSON.stringify(CATEGORIES)}}], "log": [ ...log items ]}
   Either key may be omitted. "category" is only valid with route "exercise". Labels are short (max 3 words) and in the user's language.`;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

/** Start of the user's current day as a UTC ISO string. `offsetMin` = Date.getTimezoneOffset() from the device. */
function startOfLocalDay(offsetMin: number): string {
  const dayMs = 86_400_000;
  const localNow = Date.now() - offsetMin * 60_000;
  return new Date(Math.floor(localNow / dayMs) * dayMs + offsetMin * 60_000).toISOString();
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!apiKey) return json({ error: "assistant_not_configured" }, 503);

  const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });
  const { data: auth } = await supabase.auth.getUser();
  const user = auth.user;
  if (!user) return json({ error: "unauthorized" }, 401);

  let message = "";
  let tzOffset = 0;
  let image: { mime: string; data: string } | null = null;
  let chatStart = new Date(Date.now() - RETENTION_DAYS * 86_400_000); // context window: never older than the retention
  try {
    const body = await req.json();
    message = String(body.message ?? "").trim().slice(0, MAX_MESSAGE_CHARS);
    const tz = Number(body.tzOffsetMin);
    if (Number.isFinite(tz) && Math.abs(tz) <= 14 * 60) tzOffset = tz;
    const img = body.image;
    if (img && typeof img.data === "string" && IMAGE_MIMES.includes(String(img.mime))) {
      if (img.data.length > MAX_IMAGE_B64_CHARS || !/^[A-Za-z0-9+/=\s]+$/.test(img.data.slice(0, 2000))) return json({ error: "bad_image" }, 400);
      image = { mime: String(img.mime), data: img.data.replace(/\s/g, "") };
    }
    const s = new Date(String(body.since ?? ""));
    if (!Number.isNaN(s.getTime()) && s > chatStart && s.getTime() <= Date.now() + 60_000) chatStart = s;
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  if (!message && !image) return json({ error: "empty_message" }, 400);
  if (!message) message = "What is in this photo? Estimate it so I can log it.";

  // Retention: drop this user's messages older than RETENTION_DAYS (the app also filters on read).
  await supabase.from("chat_messages").delete().eq("user_id", user.id)
    .lt("created_at", new Date(Date.now() - RETENTION_DAYS * 86_400_000).toISOString());

  // Simple per-user rate limit.
  const since = new Date(Date.now() - 3600_000).toISOString();
  const { count } = await supabase
    .from("chat_messages").select("id", { count: "exact", head: true })
    .eq("user_id", user.id).eq("role", "user").gte("created_at", since);
  if ((count ?? 0) >= HOURLY_LIMIT) return json({ error: "rate_limited" }, 429);

  // Context: profile, goals, today's totals, and the last few turns.
  const dayStart = startOfLocalDay(tzOffset);
  const [{ data: profile }, { data: goals }, { data: meals }, { data: drinks }, { data: workouts }, { data: history }] =
    await Promise.all([
      supabase.from("profiles").select("goal, level, activity").eq("id", user.id).maybeSingle(),
      supabase.from("goals").select("water_ml, calories, protein, carbs, fat, workout_minutes").eq("user_id", user.id).maybeSingle(),
      supabase.from("meal_logs").select("calories, protein, carbs, fat").eq("user_id", user.id).gte("at", dayStart),
      supabase.from("drink_logs").select("amount_ml").eq("user_id", user.id).gte("at", dayStart),
      supabase.from("workout_logs").select("duration_min, kcal").eq("user_id", user.id).gte("at", dayStart),
      supabase.from("chat_messages").select("role, content").eq("user_id", user.id)
        .gte("created_at", chatStart.toISOString()).order("created_at", { ascending: false })
        .order("role", { ascending: true }).limit(8), // role asc breaks ties: assistant sorts before user
    ]);

  const sum = <T,>(rows: T[] | null, f: (r: T) => number) => Math.round((rows ?? []).reduce((a, r) => a + Number(f(r) || 0), 0));
  const eaten = {
    calories: sum(meals, (m: { calories: number }) => m.calories),
    protein: sum(meals, (m: { protein: number }) => m.protein),
    carbs: sum(meals, (m: { carbs: number }) => m.carbs),
    fat: sum(meals, (m: { fat: number }) => m.fat),
  };
  const waterMl = sum(drinks, (d: { amount_ml: number }) => d.amount_ml);
  const workoutMin = sum(workouts, (w: { duration_min: number }) => w.duration_min);

  const lines: string[] = [];
  const localNow = new Date(Date.now() - tzOffset * 60_000);
  lines.push(`Today is ${localNow.toLocaleDateString("en-US", { weekday: "long", timeZone: "UTC" })} ${localNow.toISOString().slice(0, 10)}, local time ${localNow.toISOString().slice(11, 16)}.`);
  if (profile) lines.push(`User profile: goal=${profile.goal}, fitness level=${profile.level}, activity=${profile.activity}.`);
  lines.push(
    "Today so far (goal in brackets): " +
      `calories ${eaten.calories}${goals ? `/${goals.calories}` : ""}, ` +
      `protein ${eaten.protein}g${goals ? `/${goals.protein}g` : ""}, ` +
      `carbs ${eaten.carbs}g${goals ? `/${goals.carbs}g` : ""}, ` +
      `fat ${eaten.fat}g${goals ? `/${goals.fat}g` : ""}, ` +
      `water ${waterMl}ml${goals ? `/${goals.water_ml}ml` : ""}, ` +
      `workout ${workoutMin}min${goals ? `/${goals.workout_minutes}min` : ""}.`,
  );

  // Gemini uses role "model" instead of "assistant" and wants the conversation to start with the user.
  const turns = [...(history ?? [])].reverse().map((m) => ({
    role: m.role === "assistant" ? "model" : "user",
    parts: [{ text: String(m.content) }],
  }));
  while (turns.length && turns[0].role !== "user") turns.shift();

  let upstream: Response;
  try {
    upstream = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:streamGenerateContent?alt=sse`,
      {
        method: "POST",
        headers: { "x-goog-api-key": apiKey, "content-type": "application/json" },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: `${SYSTEM}\n${lines.join("\n")}` }] },
          contents: [
            ...turns,
            { role: "user", parts: [{ text: message }, ...(image ? [{ inlineData: { mimeType: image.mime, data: image.data } }] : [])] },
          ],
          generationConfig: {
            maxOutputTokens: 600,
            temperature: 0.6,
            // Only 2.5 models take thinkingBudget; with it, "thinking" tokens would eat the output budget.
            ...(MODEL.startsWith("gemini-2.5") ? { thinkingConfig: { thinkingBudget: 0 } } : {}),
          },
        }),
      },
    );
  } catch (e) {
    console.error("gemini fetch failed:", e instanceof Error ? e.message : e);
    return json({ error: "assistant_unavailable" }, 502);
  }
  if (upstream.status === 429) {
    console.error("gemini 429:", (await upstream.text()).slice(0, 400));
    return json({ error: "provider_rate_limited" }, 429);
  }
  if (!upstream.ok || !upstream.body) {
    // Gemini's error body never contains the key; it says what is wrong (bad key, model name, quota...).
    console.error(`gemini ${upstream.status} (model ${MODEL}):`, (await upstream.text()).slice(0, 400));
    return json({ error: "assistant_unavailable" }, 502);
  }

  // Relay as newline-delimited JSON: {"t":"delta","text"} ... then {"t":"done","text","suggestions"}.
  const enc = new TextEncoder();
  const body = new ReadableStream({
    async start(controller) {
      const send = (o: unknown) => controller.enqueue(enc.encode(JSON.stringify(o) + "\n"));
      let full = "";
      let sent = 0; // how many characters of `full` the client already has

      // Text that is safe to show: stop at the marker, and hold back a possible partial marker.
      const visibleEnd = () => {
        const at = full.indexOf(MARKER);
        if (at >= 0) return at;
        for (let k = Math.min(MARKER.length - 1, full.length); k > 0; k--) {
          if (full.endsWith(MARKER.slice(0, k))) return full.length - k;
        }
        return full.length;
      };
      const flush = () => {
        const end = Math.min(visibleEnd(), 800);
        if (end > sent) {
          send({ t: "delta", text: full.slice(sent, end) });
          sent = end;
        }
      };

      try {
        const reader = upstream.body!.getReader();
        const dec = new TextDecoder();
        let buf = "";
        for (;;) {
          const { done, value } = await reader.read();
          if (done) break;
          buf += dec.decode(value, { stream: true });
          let nl: number;
          while ((nl = buf.indexOf("\n")) >= 0) {
            const line = buf.slice(0, nl).trim();
            buf = buf.slice(nl + 1);
            if (!line.startsWith("data:")) continue;
            try {
              const chunk = JSON.parse(line.slice(5));
              const t: string = chunk.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("") ?? "";
              if (t) {
                full += t;
                flush();
              }
            } catch { /* ignore a malformed chunk */ }
          }
        }
      } catch { /* upstream dropped: finish with what we have */ }

      const at = full.indexOf(MARKER);
      const text = (at >= 0 ? full.slice(0, at) : full).trim().slice(0, 800);
      type Suggestion = { label: string; route: string; category?: string };
      type LogItem =
        | { kind: "drink"; type: string; amountMl: number }
        | { kind: "food"; name: string; meal: string; calories: number; protein: number; carbs: number; fat: number; daysAhead: number; time?: string };
      let suggestions: Suggestion[] = [];
      const log: LogItem[] = [];
      if (at >= 0) {
        try {
          const raw = full.slice(at + MARKER.length);
          const parsed = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1));
          const rawSuggestions: Suggestion[] = Array.isArray(parsed.suggestions) ? parsed.suggestions : [];
          suggestions = rawSuggestions
            .filter((s) => (ROUTES as readonly string[]).includes(s.route) && typeof s.label === "string")
            .slice(0, 3)
            .map((s) => ({
              label: s.label.slice(0, 40),
              route: s.route,
              ...(s.route === "exercise" && s.category && (CATEGORIES as readonly string[]).includes(s.category) ? { category: s.category } : {}),
            }));

          // Validate everything the model proposes to log; the app asks the user before saving.
          const clamp = (n: unknown, max: number) => Math.min(max, Math.max(0, Math.round(Number(n) * 10) / 10 || 0));
          const items: Record<string, unknown>[] = Array.isArray(parsed.log) ? parsed.log : [];
          for (const it of items.slice(0, 5)) {
            if (it.kind === "drink" && (DRINKS as readonly string[]).includes(String(it.type))) {
              const ml = Math.round(Number(it.amountMl));
              if (ml >= 30 && ml <= 2000) log.push({ kind: "drink", type: String(it.type), amountMl: ml });
            } else if (it.kind === "food" && typeof it.name === "string" && it.name.trim()) {
              log.push({
                kind: "food",
                name: it.name.trim().slice(0, 60),
                meal: (MEALS as readonly string[]).includes(String(it.meal)) ? String(it.meal) : "snack",
                calories: clamp(it.calories, 3000),
                protein: clamp(it.protein, 300),
                carbs: clamp(it.carbs, 500),
                fat: clamp(it.fat, 300),
                daysAhead: Math.min(6, Math.max(0, Math.round(Number(it.daysAhead)) || 0)),
                ...(/^([01]\d|2[0-3]):[0-5]\d$/.test(String(it.time)) ? { time: String(it.time) } : {}),
              });
            }
          }
        } catch { /* no actions */ }
      }

      if (text) {
        send({ t: "done", text, suggestions, log });
        // Explicit, distinct timestamps keep the pair in order (one INSERT would give both the same now()).
        const t0 = Date.now();
        await supabase.from("chat_messages").insert([
          { user_id: user.id, role: "user", content: image ? `[photo] ${message}` : message, created_at: new Date(t0).toISOString() },
          { user_id: user.id, role: "assistant", content: text, created_at: new Date(t0 + 1).toISOString() },
        ]);
      } else {
        send({ t: "error" });
      }
      controller.close();
    },
  });

  return new Response(body, {
    headers: { ...cors, "Content-Type": "application/x-ndjson", "Cache-Control": "no-cache" },
  });
});
