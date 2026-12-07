-- Notificaciones push desde el administrador: token de APNs del último iPhone que abrió la cuenta.
ALTER TABLE users ADD COLUMN push_token TEXT;
ALTER TABLE users ADD COLUMN push_env TEXT;   -- 'sandbox' (Xcode) | 'production' (TestFlight / App Store)

-- Campañas por correo desde el administrador: 1 = la persona tocó "no quiero más correos" (enlace en cada correo).
ALTER TABLE users ADD COLUMN email_opt_out INTEGER NOT NULL DEFAULT 0;
