// Prueba rápida del cifrado y de las consultas de users.ts (sin base real).
// Correr: node --experimental-strip-types src/users.check.ts
import assert from "node:assert/strict";
import { decrypt, deleteUser, touchUser, upsertUser, userKeys } from "./users.ts";

const calls: { sql: string; args: unknown[] }[] = [];
const DB = { prepare: (sql: string) => ({ bind: (...args: unknown[]) => ({ run: async () => { calls.push({ sql, args }); } }) }) };
const env = { USER_DATA_KEY: btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32)))), DB } as unknown as Env;

await upsertUser(env, { id: "apple:000123.abc", email: "persona@correo.com", name: "Ana Pérez" }, "1.0 (11)");
const [id, provider, emailEnc, nameEnc] = calls[0].args as string[];
const k = (await userKeys(env))!;
assert.match(id, /^[0-9a-f]{64}$/);                       // el id del proveedor no queda en claro
assert.equal(provider, "apple");
assert.ok(!emailEnc.includes("persona"));                  // correo cifrado
assert.equal(await decrypt(k, emailEnc), "persona@correo.com");
assert.equal(await decrypt(k, nameEnc), "Ana Pérez");

await upsertUser(env, { id: "apple:000123.abc", email: "persona@correo.com", name: null });
assert.equal(calls[1].args[3], null);                      // sin nombre: no pisa el guardado (COALESCE)
assert.notEqual(calls[1].args[2], emailEnc);               // mismo correo, cifrado distinto (IV aleatorio)

await deleteUser(env, "apple:000123.abc");
assert.equal(calls[2].args[0], id);                        // borra la misma cuenta

// Ping de alguien sin registro: lo crea (upsert) y luego guarda el plan
await touchUser(env, { id: "google:999", email: "otra@correo.com", name: null }, true, "1.0 (12)");
assert.match(calls[3].sql, /INSERT INTO users/);
assert.deepEqual(calls[4].args.slice(1), ["pro"]);
calls.length = 3;

await upsertUser({ DB } as unknown as Env, { id: "x", email: null, name: null });
assert.equal(calls.length, 3);                             // sin llave: no guarda nada y no falla
console.log("users.check: ok");
