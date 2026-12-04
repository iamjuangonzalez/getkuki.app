/**
 * Cuentas en D1. Solo identidad y plan; las finanzas no pasan por aquí.
 * Datos sensibles (correo, nombre) cifrados con AES-GCM. El id del proveedor se guarda como HMAC.
 * Las dos llaves salen del secreto USER_DATA_KEY (32 bytes en base64) con HKDF.
 * Si se pierde USER_DATA_KEY, los correos y nombres no se pueden recuperar: guárdalo en un gestor de contraseñas.
 */

type Keys = { aes: CryptoKey; hmac: CryptoKey };
let cached: { raw: string; keys: Keys } | null = null;

async function keys(env: Env): Promise<Keys | null> {
  const raw = env.USER_DATA_KEY;
  if (!raw) return null;
  if (cached?.raw === raw) return cached.keys;
  const bytes = Uint8Array.from(atob(raw), (c) => c.charCodeAt(0));
  if (bytes.length !== 32) throw new Error("user_data_key_invalid");
  const base = await crypto.subtle.importKey("raw", bytes, "HKDF", false, ["deriveKey"]);
  const derive = (info: string, alg: Parameters<typeof crypto.subtle.deriveKey>[2], usages: string[]) =>
    crypto.subtle.deriveKey({ name: "HKDF", hash: "SHA-256", salt: new Uint8Array(), info: new TextEncoder().encode(info) },
      base, alg, false, usages);
  const k = {
    aes: await derive("kuki-users-aes", { name: "AES-GCM", length: 256 }, ["encrypt", "decrypt"]),
    hmac: await derive("kuki-users-hmac", { name: "HMAC", hash: "SHA-256", length: 256 }, ["sign"]),
  };
  cached = { raw, keys: k };
  return k;
}

const b64 = (b: ArrayBuffer | Uint8Array) => btoa(String.fromCharCode(...new Uint8Array(b)));

/** Id estable y anónimo de la cuenta: HMAC del id del proveedor ("apple:xxx"). */
export async function userKey(k: Keys, providerId: string): Promise<string> {
  const sig = await crypto.subtle.sign("HMAC", k.hmac, new TextEncoder().encode(providerId));
  return [...new Uint8Array(sig)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

/** "iv.cifrado" en base64. */
export async function encrypt(k: Keys, text: string): Promise<string> {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const data = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, k.aes, new TextEncoder().encode(text));
  return `${b64(iv)}.${b64(data)}`;
}

/** Para el admin: descifra lo que guardó encrypt. */
export async function decrypt(k: Keys, value: string): Promise<string> {
  const [iv, data] = value.split(".").map((p) => Uint8Array.from(atob(p), (c) => c.charCodeAt(0)));
  return new TextDecoder().decode(await crypto.subtle.decrypt({ name: "AES-GCM", iv }, k.aes, data));
}

export { keys as userKeys };

const now = () => Math.floor(Date.now() / 1000);
const version = (v: string | undefined) => (v ?? "").slice(0, 20) || null;

/** Al iniciar sesión: crea la cuenta o actualiza correo, nombre y última visita. No pisa datos con vacíos. */
export async function upsertUser(env: Env, u: { id: string; email: string | null; name: string | null }, appVersion?: string) {
  const k = await keys(env);
  if (!k || !env.DB) return; // sin llave o sin base: el login sigue funcionando
  const id = await userKey(k, u.id);
  const email = u.email ? await encrypt(k, u.email) : null;
  const name = u.name ? await encrypt(k, u.name) : null;
  const t = now();
  await env.DB.prepare(
    `INSERT INTO users (id, provider, email_enc, name_enc, app_version, created_at, last_seen_at)
     VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?6)
     ON CONFLICT (id) DO UPDATE SET
       email_enc = COALESCE(excluded.email_enc, users.email_enc),
       name_enc = COALESCE(excluded.name_enc, users.name_enc),
       app_version = COALESCE(excluded.app_version, users.app_version),
       last_seen_at = excluded.last_seen_at`,
  ).bind(id, u.id.split(":")[0], email, name, version(appVersion), t).run();
}

/** La app avisa que se abrió: última visita, plan y versión. Si la cuenta no existe (sesión anterior a la tabla), la crea. */
export async function touchUser(env: Env, u: { id: string; email: string | null; name: string | null }, pro: boolean, appVersion?: string) {
  const k = await keys(env);
  if (!k || !env.DB) return;
  await upsertUser(env, u, appVersion);
  await env.DB.prepare(`UPDATE users SET plan = ?2 WHERE id = ?1`).bind(await userKey(k, u.id), pro ? "pro" : "free").run();
}

/** Eliminar cuenta: devuelve el token de Apple guardado (para revocarlo) y borra el registro.
 * Lanza error si falta la llave o la base: la app debe reintentar, no creer que se borró. */
export async function deleteUser(env: Env, providerId: string): Promise<string | null> {
  const k = await keys(env);
  if (!k || !env.DB) throw new Error("users_not_configured");
  const id = await userKey(k, providerId);
  const row = await env.DB.prepare(`SELECT apple_refresh_enc FROM users WHERE id = ?1`).bind(id).first<{ apple_refresh_enc: string | null }>();
  await env.DB.prepare(`DELETE FROM users WHERE id = ?1`).bind(id).run();
  return row?.apple_refresh_enc ? await decrypt(k, row.apple_refresh_enc) : null;
}

/** Guarda (cifrado) el refresh token de Apple de la cuenta. */
export async function saveAppleToken(env: Env, providerId: string, refreshToken: string) {
  const k = await keys(env);
  if (!k || !env.DB) return;
  await env.DB.prepare(`UPDATE users SET apple_refresh_enc = ?2 WHERE id = ?1`)
    .bind(await userKey(k, providerId), await encrypt(k, refreshToken)).run();
}

/** Suma 1 al contador y devuelve el total, de forma atómica. Limpia vencidos de vez en cuando. */
export async function bumpUsage(env: Env, key: string, ttlSeconds: number): Promise<number> {
  const t = now();
  if (Math.random() < 0.01) await env.DB.prepare(`DELETE FROM usage WHERE expires_at < ?1`).bind(t).run();
  const row = await env.DB.prepare(
    `INSERT INTO usage (key, count, expires_at) VALUES (?1, 1, ?2)
     ON CONFLICT (key) DO UPDATE SET count = usage.count + 1 RETURNING count`,
  ).bind(key, t + ttlSeconds).first<{ count: number }>();
  return row?.count ?? 1;
}

/** Devuelve 1 al contador (si la IA falló, no se cobra el intento). */
export async function refundUsage(env: Env, key: string) {
  await env.DB.prepare(`UPDATE usage SET count = MAX(count - 1, 0) WHERE key = ?1`).bind(key).run();
}
