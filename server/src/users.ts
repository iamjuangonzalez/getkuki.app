/**
 * Cuentas en D1: identidad y plan, más una copia cifrada de los datos de la app para restaurarlos en otro equipo.
 * Datos sensibles (correo, nombre) cifrados con AES-GCM. El id del proveedor se guarda como HMAC.
 * Las dos llaves salen del secreto USER_DATA_KEY (32 bytes en base64) con HKDF.
 * Si se pierde USER_DATA_KEY, los correos y nombres no se pueden recuperar: guárdalo en un gestor de contraseñas.
 */

type Keys = { aes: CryptoKey; hmac: CryptoKey; backup: CryptoKey };
let cached: { raw: string; keys: Keys } | null = null;

async function keys(env: Env): Promise<Keys | null> {
  const raw = env.USER_DATA_KEY;
  if (!raw) return null;
  if (cached?.raw === raw) return cached.keys;
  const bytes = Uint8Array.from(atob(raw), (c) => c.charCodeAt(0));
  if (bytes.length !== 32) throw new Error("user_data_key_invalid");
  const base = await crypto.subtle.importKey("raw", bytes, "HKDF", false, ["deriveKey"]);
  const derive = (info: string, alg: Parameters<typeof crypto.subtle.deriveKey>[2], usages: Parameters<typeof crypto.subtle.deriveKey>[4]) =>
    crypto.subtle.deriveKey({ name: "HKDF", hash: "SHA-256", salt: new Uint8Array(), info: new TextEncoder().encode(info) },
      base, alg, false, usages);
  const k = {
    aes: await derive("kuki-users-aes", { name: "AES-GCM", length: 256 }, ["encrypt", "decrypt"]),
    hmac: await derive("kuki-users-hmac", { name: "HMAC", hash: "SHA-256", length: 256 }, ["sign"]),
    backup: await derive("kuki-backup-aes", { name: "AES-GCM", length: 256 }, ["encrypt", "decrypt"]),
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
  return new TextDecoder().decode(await crypto.subtle.decrypt({ name: "AES-GCM", iv: iv! }, k.aes, data!));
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
export async function touchUser(env: Env, u: { id: string; email: string | null; name: string | null }, pro: boolean, appVersion?: string, push?: { token?: string; env?: string }) {
  const k = await keys(env);
  if (!k || !env.DB) return;
  await upsertUser(env, u, appVersion);
  await env.DB.prepare(`UPDATE users SET plan = ?2 WHERE id = ?1`).bind(await userKey(k, u.id), pro ? "pro" : "free").run();
  // Token de APNs (último iPhone que abrió la cuenta). ponytail: un dispositivo por cuenta; tabla aparte si hace falta varios.
  if (push?.token && /^[0-9a-f]{64,200}$/.test(push.token) && (push.env === "sandbox" || push.env === "production"))
    await env.DB.prepare(`UPDATE users SET push_token = ?2, push_env = ?3 WHERE id = ?1`).bind(await userKey(k, u.id), push.token, push.env).run();
}

/** Eliminar cuenta: devuelve el token de Apple guardado (para revocarlo) y borra el registro.
 * Lanza error si falta la llave o la base: la app debe reintentar, no creer que se borró. */
export async function deleteUser(env: Env, providerId: string): Promise<string | null> {
  const k = await keys(env);
  if (!k || !env.DB) throw new Error("users_not_configured");
  return deleteUserById(env, k, await userKey(k, providerId));
}

/** Igual que deleteUser pero con el id interno (lo usa el administrador). Borra también la copia. */
export async function deleteUserById(env: Env, k: Keys, id: string): Promise<string | null> {
  const row = await env.DB.prepare(`SELECT apple_refresh_enc FROM users WHERE id = ?1`).bind(id).first<{ apple_refresh_enc: string | null }>();
  await env.DB.prepare(`DELETE FROM backups WHERE user_id = ?1`).bind(id).run();
  await env.DB.prepare(`DELETE FROM users WHERE id = ?1`).bind(id).run();
  return row?.apple_refresh_enc ? await decrypt(k, row.apple_refresh_enc) : null;
}

/** Suspendida o con plan puesto a mano desde el administrador. Sin base: ninguna de las dos. */
export async function userStatus(env: Env, providerId: string): Promise<{ banned: boolean; planOverride: string | null }> {
  const k = await keys(env);
  if (!k || !env.DB) return { banned: false, planOverride: null };
  const row = await env.DB.prepare(`SELECT banned_at, plan_override FROM users WHERE id = ?1`)
    .bind(await userKey(k, providerId)).first<{ banned_at: number | null; plan_override: string | null }>();
  return { banned: Boolean(row?.banned_at), planOverride: row?.plan_override ?? null };
}

// D1 guarda hasta 2 MB por fila; comprimido, eso alcanza para decenas de miles de movimientos.
// ponytail: una fila por cuenta; pasar a R2 si alguna copia se acerca al tope
export const MAX_BACKUP_BYTES = 1_900_000;

const gzip = async (data: Uint8Array, format: "compress" | "decompress") =>
  new Uint8Array(await new Response(new Blob([data as unknown as ArrayBuffer]).stream()
    .pipeThrough(format === "compress" ? new CompressionStream("gzip") : new DecompressionStream("gzip"))).arrayBuffer());

/** Guarda la copia: comprime, cifra (atada al id de la cuenta) y reemplaza la anterior. Devuelve la fecha, o null si no cabe. */
export async function saveBackup(env: Env, providerId: string, json: Uint8Array, items: number): Promise<number | null> {
  const k = await keys(env);
  if (!k || !env.DB) throw new Error("users_not_configured");
  const id = await userKey(k, providerId);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const sealed = new Uint8Array(await crypto.subtle.encrypt(
    { name: "AES-GCM", iv, additionalData: new TextEncoder().encode(id) }, k.backup, await gzip(json, "compress")));
  const blob = new Uint8Array(12 + sealed.length);
  blob.set(iv); blob.set(sealed, 12);
  if (blob.length > MAX_BACKUP_BYTES) return null;
  const t = now();
  await env.DB.prepare(
    `INSERT INTO backups (user_id, data_enc, size, items, updated_at) VALUES (?1, ?2, ?3, ?4, ?5)
     ON CONFLICT (user_id) DO UPDATE SET data_enc = excluded.data_enc, size = excluded.size, items = excluded.items, updated_at = excluded.updated_at`,
  ).bind(id, blob, blob.length, items, t).run();
  return t;
}

/** Lee la copia de la cuenta (el JSON tal como lo mandó la app), o null si no hay. */
export async function loadBackup(env: Env, providerId: string): Promise<{ json: Uint8Array; updatedAt: number } | null> {
  const k = await keys(env);
  if (!k || !env.DB) throw new Error("users_not_configured");
  const id = await userKey(k, providerId);
  const row = await env.DB.prepare(`SELECT data_enc, updated_at FROM backups WHERE user_id = ?1`)
    .bind(id).first<{ data_enc: ArrayBuffer | number[]; updated_at: number }>();
  if (!row) return null;
  const blob = new Uint8Array(row.data_enc);   // D1 devuelve el BLOB como ArrayBuffer o arreglo de números
  const gz = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv: blob.slice(0, 12), additionalData: new TextEncoder().encode(id) }, k.backup, blob.slice(12));
  return { json: await gzip(new Uint8Array(gz), "decompress"), updatedAt: row.updated_at };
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
