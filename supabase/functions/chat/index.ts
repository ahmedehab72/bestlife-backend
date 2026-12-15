// BestLife AI assistant. Called by the app with the user's JWT (verify_jwt = true).
// Provider: Google Gemini (free tier). Secrets:
//   supabase secrets set GEMINI_API_KEY=...            (required)
//   supabase secrets set GEMINI_MODEL=gemini-2.5-flash (optional, to switch model without redeploying code)
import { createClient } from "jsr:@supabase/supabase-js@2";

const MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-2.5-flash";
const MARKER = "@@ACTIONS@@"; // separates the streamed reply text from the actions JSON
const MAX_MESSAGE_CHARS = 600;
const HOURLY_LIMIT = 30;

// Screens the assistant is allowed to link to (the app maps these to real routes).
const ROUTES = ["exercise", "meal-plans", "water", "add-drink", "add-food", "dashboard", "progress", "goals"] as const;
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
Output format (plain text, no markdown, no JSON around the reply):
1. First the reply text.
2. Only if you have in-app actions, then a new line containing exactly ${MARKER}, followed on the next line by a JSON array:
   [{"label": string, "route": one of ${JSON.stringify(ROUTES)}, "category"?: one of ${JSON.stringify(CATEGORIES)}}]
"category" is only valid with route "exercise". Labels are short (max 3 words) and in the user's language.`;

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
  try {
    const body = await req.json();
    message = String(body.message ?? "").trim().slice(0, MAX_MESSAGE_CHARS);
    const tz = Number(body.tzOffsetMin);
    if (Number.isFinite(tz) && Math.abs(tz) <= 14 * 60) tzOffset = tz;
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  if (!message) return json({ error: "empty_message" }, 400);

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
        .order("created_at", { ascending: false }).limit(8),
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
          contents: [...turns, { role: "user", parts: [{ text: message }] }],
          generationConfig: {
            maxOutputTokens: 600,
            temperature: 0.6,
            thinkingConfig: { thinkingBudget: 0 }, // otherwise "thinking" tokens eat the output budget
          },
        }),
      },
    );
  } catch {
    return json({ error: "assistant_unavailable" }, 502);
  }
  if (upstream.status === 429) return json({ error: "provider_rate_limited" }, 429);
  if (!upstream.ok || !upstream.body) return json({ error: "assistant_unavailable" }, 502);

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
      let suggestions: { label: string; route: string; category?: string }[] = [];
      if (at >= 0) {
        try {
          const raw = full.slice(at + MARKER.length);
          const arr = JSON.parse(raw.slice(raw.indexOf("["), raw.lastIndexOf("]") + 1));
          suggestions = (Array.isArray(arr) ? arr : [])
            .filter((s: { route: string; label: unknown }) => (ROUTES as readonly string[]).includes(s.route) && typeof s.label === "string")
            .slice(0, 3)
            .map((s: { label: string; route: string; category?: string }) => ({
              label: s.label.slice(0, 40),
              route: s.route,
              ...(s.route === "exercise" && s.category && (CATEGORIES as readonly string[]).includes(s.category) ? { category: s.category } : {}),
            }));
        } catch { /* no actions */ }
      }

      if (text) {
        send({ t: "done", text, suggestions });
        await supabase.from("chat_messages").insert([
          { user_id: user.id, role: "user", content: message },
          { user_id: user.id, role: "assistant", content: text },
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
