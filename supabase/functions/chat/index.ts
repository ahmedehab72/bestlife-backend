// BestLife AI assistant. Called by the app with the user's JWT (verify_jwt = true).
// Needs the secret ANTHROPIC_API_KEY:  supabase secrets set ANTHROPIC_API_KEY=...
import { createClient } from "jsr:@supabase/supabase-js@2";

const MODEL = "claude-haiku-5-5";
const MAX_MESSAGE_CHARS = 600;
const HOURLY_LIMIT = 30;

// Screens the assistant is allowed to link to (the app maps these to real routes).
const ROUTES = ["exercise", "meal-plans", "water", "add-drink", "add-food", "dashboard", "progress", "goals"] as const;
const CATEGORIES = ["cardio", "gym", "yoga", "stretch", "full-body"] as const;

const SYSTEM = `You are the BestLife assistant inside a fitness, nutrition and hydration app.
Give short, friendly, practical suggestions (max 3 sentences) based on what the user writes.
Rules:
- You are not a doctor. Never diagnose, never give medical advice or medication/supplement dosing.
  If the user mentions pain, injury, illness, eating disorders or pregnancy, tell them to talk to a professional.
- Never suggest extreme diets, fasting beyond normal, or very low calories.
- Reply in the same language as the user (Arabic or English).
- Also suggest 0-3 actions inside the app.
Respond with ONLY a JSON object, no markdown:
{"text": string, "suggestions": [{"label": string, "route": one of ${JSON.stringify(ROUTES)}, "category"?: one of ${JSON.stringify(CATEGORIES)}}]}
"category" is only valid with route "exercise". Labels are short (max 3 words) and in the user's language.`;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return json({ error: "assistant_not_configured" }, 503);

  const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });
  const { data: auth } = await supabase.auth.getUser();
  const user = auth.user;
  if (!user) return json({ error: "unauthorized" }, 401);

  let message = "";
  try {
    message = String((await req.json()).message ?? "").trim().slice(0, MAX_MESSAGE_CHARS);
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

  // Light context: goal/level + the last few turns.
  const [{ data: profile }, { data: history }] = await Promise.all([
    supabase.from("profiles").select("goal, level, activity").eq("id", user.id).maybeSingle(),
    supabase.from("chat_messages").select("role, content").eq("user_id", user.id)
      .order("created_at", { ascending: false }).limit(8),
  ]);
  const turns = [...(history ?? [])].reverse().map((m) => ({ role: m.role, content: m.content }));
  const context = profile ? `User context: goal=${profile.goal}, fitness level=${profile.level}, activity=${profile.activity}.` : "";

  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "x-api-key": apiKey, "anthropic-version": "2023-06-01", "content-type": "application/json" },
    body: JSON.stringify({
      model: MODEL,
      max_tokens: 400,
      system: `${SYSTEM}\n${context}`,
      messages: [...turns, { role: "user", content: message }],
    }),
  });
  if (!res.ok) return json({ error: "assistant_unavailable" }, 502);

  const out = await res.json();
  const raw: string = out.content?.find((b: { type: string }) => b.type === "text")?.text ?? "";

  let reply: { text: string; suggestions: { label: string; route: string; category?: string }[] };
  try {
    const parsed = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1));
    reply = {
      text: String(parsed.text ?? "").slice(0, 800),
      suggestions: (Array.isArray(parsed.suggestions) ? parsed.suggestions : [])
        .filter((s: { route: string; label: unknown }) => (ROUTES as readonly string[]).includes(s.route) && typeof s.label === "string")
        .slice(0, 3)
        .map((s: { label: string; route: string; category?: string }) => ({
          label: s.label.slice(0, 40),
          route: s.route,
          ...(s.route === "exercise" && s.category && (CATEGORIES as readonly string[]).includes(s.category) ? { category: s.category } : {}),
        })),
    };
    if (!reply.text) throw new Error("empty");
  } catch {
    reply = { text: raw.trim().slice(0, 800) || "Sorry, I couldn't come up with a suggestion. Try rephrasing.", suggestions: [] };
  }

  await supabase.from("chat_messages").insert([
    { user_id: user.id, role: "user", content: message },
    { user_id: user.id, role: "assistant", content: reply.text },
  ]);
  return json(reply);
});
