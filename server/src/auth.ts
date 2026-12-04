import { createRemoteJWKSet, jwtVerify, SignJWT } from "jose";

/**
 * Login sin base de datos: verificamos el token de Apple o Google y emitimos nuestra propia sesión firmada.
 * El servidor no guarda usuarios. ponytail: sin revocación de sesiones; agregar KV/D1 si hace falta cerrarlas a distancia.
 */

// Claves públicas de Apple y Google. Se cachean entre peticiones (no es estado de una petición).
const GOOGLE_JWKS = createRemoteJWKSet(new URL("https://www.googleapis.com/oauth2/v3/certs"));
const APPLE_JWKS = createRemoteJWKSet(new URL("https://appleid.apple.com/auth/keys"));

export type SessionUser = { id: string; email: string | null; name: string | null };

const SESSION_DAYS = 90;

/** Verifica el id_token del proveedor y devuelve quién es. Lanza error si no es válido. */
export async function verifyProviderToken(env: Env, provider: string, idToken: string): Promise<SessionUser> {
  if (provider === "google") {
    const audience = env.GOOGLE_CLIENT_IDS.split(",").map((s) => s.trim()).filter(Boolean);
    if (audience.length === 0) throw new Error("google_not_configured");
    const { payload } = await jwtVerify(idToken, GOOGLE_JWKS, {
      issuer: ["https://accounts.google.com", "accounts.google.com"],
      audience,
    });
    if (payload.email_verified === false) throw new Error("email_not_verified");
    return {
      id: `google:${payload.sub}`,
      email: typeof payload.email === "string" ? payload.email : null,
      name: typeof payload.name === "string" ? payload.name : null,
    };
  }
  if (provider === "apple") {
    const { payload } = await jwtVerify(idToken, APPLE_JWKS, {
      issuer: "https://appleid.apple.com",
      audience: env.APPLE_BUNDLE_ID,
    });
    // Apple no incluye el nombre en el token: la app lo manda aparte la primera vez
    return { id: `apple:${payload.sub}`, email: typeof payload.email === "string" ? payload.email : null, name: null };
  }
  throw new Error("unknown_provider");
}

export async function createSession(env: Env, user: SessionUser): Promise<string> {
  return new SignJWT({ email: user.email, name: user.name })
    .setProtectedHeader({ alg: "HS256" })
    .setSubject(user.id)
    .setIssuer("getkuki.app")
    .setIssuedAt()
    .setExpirationTime(`${SESSION_DAYS}d`)
    .sign(secret(env));
}

/** La sesión completa (id, correo y nombre) si es válida, o null. */
export async function readSessionUser(env: Env, token: string): Promise<SessionUser | null> {
  try {
    const { payload } = await jwtVerify(token, secret(env), { issuer: "getkuki.app", algorithms: ["HS256"] });
    if (!payload.sub) return null;
    const str = (v: unknown) => (typeof v === "string" ? v : null);
    return { id: payload.sub, email: str(payload.email), name: str(payload.name) };
  } catch {
    return null;
  }
}

/** Devuelve el id del usuario si la sesión es válida, o null. */
export async function readSession(env: Env, token: string): Promise<string | null> {
  try {
    const { payload } = await jwtVerify(token, secret(env), { issuer: "getkuki.app", algorithms: ["HS256"] });
    return payload.sub ?? null;
  } catch {
    return null;
  }
}

function secret(env: Env): Uint8Array {
  if (!env.SESSION_SECRET || env.SESSION_SECRET.length < 32) throw new Error("session_secret_missing");
  return new TextEncoder().encode(env.SESSION_SECRET);
}
