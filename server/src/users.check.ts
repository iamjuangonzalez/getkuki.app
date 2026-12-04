// Prueba rápida del cifrado y de las consultas de users.ts (sin base real).
// Correr: node --experimental-strip-types src/users.check.ts
import assert from "node:assert/strict";
import { decrypt, deleteUser, saveAppleToken, touchUser, upsertUser, userKeys } from "./users.ts";

const calls: { sql: string; args: unknown[] }[] = [];
let stored: string | null = null; // apple_refresh_enc que devolvería el SELECT
const DB = {
  prepare: (sql: string) => ({
    bind: (...args: unknown[]) => ({
      run: async () => { calls.push({ sql, args }); },
      first: async () => { calls.push({ sql, args }); return { apple_refresh_enc: stored }; },
    }),
  }),
};
const env = { USER_DATA_KEY: btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32)))), DB } as unknown as Env;
const k = (await userKeys(env))!;
const last = () => calls[calls.length - 1];

await upsertUser(env, { id: "apple:000123.abc", email: "persona@correo.com", name: "Ana Pérez" }, "1.0 (11)");
const [id, provider, emailEnc, nameEnc] = last().args as string[];
assert.match(id, /^[0-9a-f]{64}$/);                       // el id del proveedor no queda en claro
assert.equal(provider, "apple");
assert.ok(!emailEnc.includes("persona"));                  // correo cifrado
assert.equal(await decrypt(k, emailEnc), "persona@correo.com");
assert.equal(await decrypt(k, nameEnc), "Ana Pérez");

await upsertUser(env, { id: "apple:000123.abc", email: "persona@correo.com", name: null });
assert.equal(last().args[3], null);                        // sin nombre: no pisa el guardado (COALESCE)
assert.notEqual(last().args[2], emailEnc);                 // mismo correo, cifrado distinto (IV aleatorio)

// Ping de alguien sin registro: lo crea (upsert) y luego guarda el plan
await touchUser(env, { id: "google:999", email: "otra@correo.com", name: null }, true, "1.0 (12)");
assert.match(calls[calls.length - 2].sql, /INSERT INTO users/);
assert.deepEqual(last().args.slice(1), ["pro"]);

// Token de Apple: se guarda cifrado y al eliminar la cuenta se devuelve para revocarlo
await saveAppleToken(env, "apple:000123.abc", "r.token-de-apple");
stored = last().args[1] as string;
assert.ok(!stored.includes("token-de-apple"));
assert.equal(await deleteUser(env, "apple:000123.abc"), "r.token-de-apple");
assert.match(last().sql, /DELETE FROM users/);
assert.equal(last().args[0], id);                          // borra la misma cuenta

// Sin llave: el login no guarda nada, pero eliminar cuenta falla (la app reintenta)
const before = calls.length;
await upsertUser({ DB } as unknown as Env, { id: "x", email: null, name: null });
assert.equal(calls.length, before);
await assert.rejects(deleteUser({ DB } as unknown as Env, "x"));
console.log("users.check: ok");
