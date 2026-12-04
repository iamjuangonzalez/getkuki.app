-- Contadores del plan gratis (mensajes por día, extractos por mes). D1 suma de forma atómica,
-- así pedir en paralelo no se salta el límite. Se borran solos al vencer (expires_at).
CREATE TABLE usage (
  key        TEXT PRIMARY KEY,   -- "chat:<usuario>:2026-12-04" o "statements:<usuario>:2026-12"
  count      INTEGER NOT NULL,
  expires_at INTEGER NOT NULL    -- segundos Unix
);
CREATE INDEX usage_expires ON usage (expires_at);

-- Token de Apple para revocarlo al eliminar la cuenta (Guía 5.1.1(v)), cifrado como el correo.
ALTER TABLE users ADD COLUMN apple_refresh_enc TEXT;
