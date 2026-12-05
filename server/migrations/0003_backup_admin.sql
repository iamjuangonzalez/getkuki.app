-- Copia de los datos de cada cuenta para restaurarlos en otro equipo.
-- data_enc: JSON comprimido (gzip) y cifrado (AES-GCM, llave propia derivada de USER_DATA_KEY). Nadie la lee en claro.
CREATE TABLE backups (
  user_id    TEXT PRIMARY KEY,   -- mismo id que users.id (HMAC)
  data_enc   BLOB NOT NULL,      -- iv (12 bytes) + cifrado
  size       INTEGER NOT NULL,   -- bytes guardados
  items      INTEGER NOT NULL,   -- movimientos + metas + gastos fijos
  updated_at INTEGER NOT NULL
);

-- Administrador (admin.getkuki.app, Worker aparte): suspender cuentas y regalar o quitar PRO.
-- Su propio registro de quién hizo qué vive en la base kuki-admin.
ALTER TABLE users ADD COLUMN banned_at INTEGER;
ALTER TABLE users ADD COLUMN plan_override TEXT;   -- 'pro' | 'free' | NULL (= lo que diga App Store)

