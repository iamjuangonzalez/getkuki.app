// Prueba rápida del cifrado y de las consultas de users.ts (sin base real).
// Correr: node --experimental-strip-types src/users.check.ts
import assert from "node:assert/strict";
import { decrypt, deleteUser, loadBackup, saveAppleToken, saveBackup, touchUser, upsertUser, userKeys, userStatus } from "./users.ts";

const calls: { sql: string; args: unknown[] }[] = [];
let stored: string | null = null; // apple_refresh_enc que devolvería el SELECT
let backupRow: { data_enc: Uint8Array; updated_at: number } | null = null;
let statusRow: { banned_at: number | null; plan_override: string | null } | null = null;
const DB = {
  prepare: (sql: string) => ({
    bind: (...args: unknown[]) => ({
      run: async () => { calls.push({ sql, args }); },
      first: async () => {
        calls.push({ sql, args });
        if (sql.includes("FROM backups")) return backupRow;
        if (sql.includes("banned_at")) return statusRow;
        return { apple_refresh_enc: stored };
      },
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
assert.match(calls[calls.length - 2].sql, /DELETE FROM backups/);   // la copia se borra con la cuenta
assert.equal(last().args[0], id);                          // borra la misma cuenta

// Sin llave: el login no guarda nada, pero eliminar cuenta falla (la app reintenta)
const before = calls.length;
await upsertUser({ DB } as unknown as Env, { id: "x", email: null, name: null });
assert.equal(calls.length, before);
await assert.rejects(deleteUser({ DB } as unknown as Env, "x"));
// Copia: se guarda comprimida y cifrada, atada a la cuenta, y vuelve idéntica
const json = new TextEncoder().encode(JSON.stringify({ movements: [{ uid: "m1", title: "Almuerzo", amount: -18000 }], goals: [], fixed: [] }));
assert.ok(await saveBackup(env, "apple:000123.abc", json, 1));
const [bid, blob] = last().args as [string, Uint8Array];
assert.equal(bid, id);
assert.ok(!new TextDecoder().decode(blob).includes("Almuerzo"));   // no queda en claro
backupRow = { data_enc: blob, updated_at: 1 };
assert.deepEqual((await loadBackup(env, "apple:000123.abc"))!.json, json);
await assert.rejects(loadBackup(env, "google:otro"));               // la copia de otra cuenta no descifra
backupRow = null;
assert.equal(await loadBackup(env, "apple:000123.abc"), null);

// Suspendida y plan puesto a mano
statusRow = { banned_at: 1700000000, plan_override: "pro" };
assert.deepEqual(await userStatus(env, "apple:000123.abc"), { banned: true, planOverride: "pro" });
statusRow = null;
assert.deepEqual(await userStatus(env, "apple:nuevo"), { banned: false, planOverride: null });
console.log("users.check: ok");
