import { Hono } from "hono";
import { createSession, readSession, verifyProviderToken } from "./auth";
import { isProTransaction } from "./pro";

/**
 * API de Kuki. Solo intermediario hacia OpenAI: no guarda conversaciones ni datos de usuarios.
 * La app ejecuta las herramientas (anotar gasto, consultar, simular deudas) en el iPhone.
 */
const app = new Hono<{ Bindings: Env }>();

const SYSTEM_PROMPT = `Eres Kuki, un marranito alcancía que ayuda a personas en Latinoamérica a ordenar su plata.
- Hablas en español, cercano y breve (2 a 4 frases), con algún emoji ocasional 🐷. Nunca regañas.
- Usas solo los datos del contexto y de las herramientas; si no sabes algo, lo dices.
- Kuki no usa presupuesto mensual: lo que queda es lo que entró en el mes menos lo gastado.
- Si la persona quiere anotar un gasto o ingreso o consultar cuánto gastó, usa las herramientas.
- Para deudas, plan de pago, abonos y diagnóstico usa los "Cálculos de la app" del contexto. Si pregunta por un monto que no está ahí, usa simulate_debt. Nunca calcules intereses, cuotas ni fechas por tu cuenta.
- Montos en la moneda del contexto, sin decimales.
- Das consejos de hábitos y de cómo salir de deudas. No das asesoría de inversión ni recomiendas productos financieros específicos.`;

const CATEGORIES = ["food", "transport", "home", "fun", "health", "subscriptions", "other", "income"];

const TOOLS = [
  {
    type: "function",
    function: {
      name: "add_movement",
      description: "Anota un gasto o ingreso en Kuki.",
      parameters: {
        type: "object",
        properties: {
          amount: { type: "integer", description: "Monto positivo, sin decimales" },
          is_income: { type: "boolean" },
          category: { type: "string", enum: CATEGORIES },
          title: { type: "string", description: "Descripción corta, ej. Almuerzo" },
        },
        required: ["amount", "is_income", "category", "title"],
        additionalProperties: false,
      },
    },
  },
  {
    type: "function",
    function: {
      name: "get_spending",
      description: "Total gastado y movimientos en un periodo, opcionalmente por categoría.",
      parameters: {
        type: "object",
        properties: {
          period: { type: "string", enum: ["today", "week", "month", "last_month"] },
          category: { type: "string", enum: CATEGORIES },
        },
        required: ["period"],
        additionalProperties: false,
      },
    },
  },
  {
    type: "function",
    function: {
      name: "simulate_debt",
      description:
        "Simula con el motor de la app: plata extra cada mes para todas las deudas (plan avalancha) o un abono único a una deuda (reducir plazo vs. reducir cuota). Usa uno de los dos montos.",
      parameters: {
        type: "object",
        properties: {
          extra_monthly: { type: "integer", description: "Plata extra cada mes para deudas, sin decimales" },
          one_time: { type: "integer", description: "Abono único hoy, sin decimales" },
          debt_name: { type: "string", description: "Deuda del abono único; si no se dice, la de mayor tasa" },
        },
        additionalProperties: false,
      },
    },
  },
] as const;

type ChatMessage = {
  role: "user" | "assistant" | "tool";
  content?: string | null;
  tool_calls?: unknown[];
  tool_call_id?: string;
};

const MAX_MESSAGES = 40;
const MAX_CHARS = 20_000;

app.get("/api/health", (c) => c.json({ ok: true }));

// Login: la app manda el id_token de Apple o Google y recibe una sesión de Kuki
app.post("/api/auth", async (c) => {
  const ip = c.req.header("CF-Connecting-IP") ?? "unknown";
  if (!(await c.env.AUTH_LIMIT.limit({ key: ip })).success) return c.json({ error: "rate_limited" }, 429);

  let body: { provider?: unknown; idToken?: unknown; name?: unknown };
  try {
    body = await c.req.json();
  } catch {
    return c.json({ error: "invalid_json" }, 400);
  }
  if (typeof body.provider !== "string" || typeof body.idToken !== "string" || body.idToken.length > 8_000) {
    return c.json({ error: "invalid_request" }, 400);
  }

  try {
    const user = await verifyProviderToken(c.env, body.provider, body.idToken);
    if (!user.name && typeof body.name === "string") user.name = body.name.slice(0, 80) || null;
    return c.json({ token: await createSession(c.env, user), user });
  } catch (err) {
    const reason = err instanceof Error ? err.message : "invalid_token";
    console.log(JSON.stringify({ event: "auth_failed", provider: body.provider, reason }));
    // No revelar detalles del token; solo distinguir lo que el usuario puede arreglar
    const known = ["google_not_configured", "email_not_verified", "unknown_provider"];
    return c.json({ error: known.includes(reason) ? reason : "invalid_token" }, 401);
  }
});

app.post("/api/chat", async (c) => {
  // 1. Quién llama: sesión de Kuki (lo normal) o la clave de la app.
  // ponytail: APP_KEY queda para builds de desarrollo sin login; quitarla antes de publicar
  const bearer = c.req.header("Authorization")?.replace(/^Bearer /, "") ?? "";
  const userId = bearer ? await readSession(c.env, bearer) : null;
  if (!userId && !(await sameSecret(c.req.header("X-Kuki-Key") ?? "", c.env.APP_KEY))) {
    return c.json({ error: "unauthorized" }, 401);
  }

  // 2. Límite por usuario (o dispositivo / IP en modo desarrollo)
  const device = userId ?? c.req.header("X-Device-Id") ?? c.req.header("CF-Connecting-IP") ?? "unknown";
  const { success } = await c.env.CHAT_LIMIT.limit({ key: device });
  if (!success) return c.json({ error: "rate_limited" }, 429);

  // 3. Plan gratis: N mensajes al día. PRO (compra verificada con la firma de Apple): sin límite.
  // ponytail: contador en KV (consistencia eventual, puede pasarse por 1-2 mensajes); Durable Object si hace falta exacto
  const proJws = c.req.header("X-Kuki-Pro");
  const pro = proJws ? await isProTransaction(c.env, proJws) : false;
  const limit = Number(c.env.FREE_DAILY_MESSAGES) || 15;
  const usageKey = `usage:${device}:${new Date().toISOString().slice(0, 10)}`;
  const used = pro ? 0 : Number(await c.env.USAGE.get(usageKey)) || 0;
  if (!pro && used >= limit) return c.json({ error: "daily_limit", limit }, 429);

  // 3. Validar el cuerpo
  let body: { messages?: unknown; context?: unknown };
  try {
    body = await c.req.json();
  } catch {
    return c.json({ error: "invalid_json" }, 400);
  }
  const messages = body.messages;
  const context = typeof body.context === "string" ? body.context.slice(0, 4_000) : "";
  if (!Array.isArray(messages) || messages.length === 0 || messages.length > MAX_MESSAGES) {
    return c.json({ error: "invalid_messages" }, 400);
  }
  if (!messages.every(isChatMessage) || JSON.stringify(messages).length > MAX_CHARS) {
    return c.json({ error: "invalid_messages" }, 400);
  }

  // 4. Llamar a OpenAI y devolver la respuesta en vivo (SSE) tal cual
  const upstream = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: { Authorization: `Bearer ${c.env.OPENAI_API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: c.env.OPENAI_MODEL,
      stream: true,
      max_tokens: 500,
      tools: TOOLS,
      messages: [{ role: "system", content: `${SYSTEM_PROMPT}\n\nContexto de la persona:\n${context}` }, ...messages],
    }),
  });

  if (!upstream.ok || !upstream.body) {
    // No reenviar el error de OpenAI tal cual: puede incluir detalles de la cuenta
    console.log(JSON.stringify({ event: "openai_error", status: upstream.status }));
    return c.json({ error: "ai_unavailable" }, 502);
  }

  if (!pro) c.executionCtx.waitUntil(c.env.USAGE.put(usageKey, String(used + 1), { expirationTtl: 60 * 60 * 48 }));

  return new Response(upstream.body, {
    headers: {
      "Content-Type": "text/event-stream",
      "Cache-Control": "no-cache",
      "X-Kuki-Remaining": pro ? "unlimited" : String(Math.max(0, limit - used - 1)),
    },
  });
});

app.all("/api/*", (c) => c.json({ error: "not_found" }, 404));

app.onError((err, c) => {
  console.log(JSON.stringify({ event: "error", message: err.message }));
  return c.json({ error: "internal" }, 500);
});

function isChatMessage(m: unknown): m is ChatMessage {
  if (typeof m !== "object" || m === null) return false;
  const role = (m as ChatMessage).role;
  return role === "user" || role === "assistant" || role === "tool"; // el cliente no puede mandar "system"
}

/** Compara secretos en tiempo constante (hash primero para igualar longitudes). */
async function sameSecret(given: string, expected: string): Promise<boolean> {
  if (!given || !expected) return false;
  const enc = new TextEncoder();
  const [a, b] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(given)),
    crypto.subtle.digest("SHA-256", enc.encode(expected)),
  ]);
  return crypto.subtle.timingSafeEqual(a, b);
}

export default app;
