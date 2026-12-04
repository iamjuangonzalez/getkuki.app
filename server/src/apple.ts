import { importPKCS8, SignJWT } from "jose";

/**
 * Iniciar sesión con Apple: cambiar el código por un refresh token y revocarlo al eliminar la cuenta
 * (App Review 5.1.1(v)). Necesita la llave "Sign in with Apple" (.p8) del equipo:
 * secretos APPLE_TEAM_ID, APPLE_KEY_ID y APPLE_PRIVATE_KEY (el contenido del .p8).
 */

const configured = (env: Env) => Boolean(env.APPLE_TEAM_ID && env.APPLE_KEY_ID && env.APPLE_PRIVATE_KEY);

/** client_secret: JWT firmado con la llave .p8, válido 5 minutos. */
async function clientSecret(env: Env): Promise<string> {
  const key = await importPKCS8(env.APPLE_PRIVATE_KEY.replace(/\\n/g, "\n"), "ES256");
  return new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: env.APPLE_KEY_ID })
    .setIssuer(env.APPLE_TEAM_ID)
    .setSubject(env.APPLE_BUNDLE_ID)
    .setAudience("https://appleid.apple.com")
    .setIssuedAt()
    .setExpirationTime("5m")
    .sign(key);
}

async function post(env: Env, path: string, fields: Record<string, string>) {
  const body = new URLSearchParams({ client_id: env.APPLE_BUNDLE_ID, client_secret: await clientSecret(env), ...fields });
  return fetch(`https://appleid.apple.com/auth/${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });
}

/** Código de un solo uso de la app → refresh token (o null si no se pudo). */
export async function appleRefreshToken(env: Env, code: string): Promise<string | null> {
  if (!configured(env)) return null;
  const r = await post(env, "token", { code, grant_type: "authorization_code" });
  if (!r.ok) {
    console.log(JSON.stringify({ event: "apple_token_failed", status: r.status }));
    return null;
  }
  const data = (await r.json()) as { refresh_token?: string };
  return data.refresh_token ?? null;
}

/** Revoca el acceso de Kuki a la cuenta de Apple. */
export async function revokeApple(env: Env, refreshToken: string): Promise<boolean> {
  if (!configured(env)) return false;
  const r = await post(env, "revoke", { token: refreshToken, token_type_hint: "refresh_token" });
  console.log(JSON.stringify({ event: "apple_revoke", status: r.status }));
  return r.ok;
}
