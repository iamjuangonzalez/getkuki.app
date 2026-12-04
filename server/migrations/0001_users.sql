-- Cuentas de Kuki. Solo identidad y plan: las finanzas viven en el iPhone y el iCloud del usuario.
-- id = HMAC del id de Apple/Google (no se guarda el id del proveedor en claro).
-- email y nombre van cifrados con AES-GCM (secreto USER_DATA_KEY); se descifran solo en el admin.
CREATE TABLE users (
  id           TEXT PRIMARY KEY,
  provider     TEXT NOT NULL,             -- apple | google
  email_enc    TEXT,
  name_enc     TEXT,
  plan         TEXT NOT NULL DEFAULT 'free', -- free | pro
  app_version  TEXT,
  created_at   INTEGER NOT NULL,          -- segundos Unix
  last_seen_at INTEGER NOT NULL
);
CREATE INDEX users_last_seen ON users (last_seen_at);
