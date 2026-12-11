# Backlog del MVP: Kuki analista

Lista de trabajo para pasar de "registro de gastos" a "analista financiero personal".
Se marca `[x]` cuando está hecho **y** probado. Cada ítem tiene su ID para referirse a él en commits y conversaciones.

- Plan completo (visión, arquitectura, cumplimiento, negocio): [plan-analista.md](plan-analista.md)
- Decisiones tomadas y por qué: [decisiones.md](decisiones.md)

**Estado:** `[ ]` pendiente · `[~]` en curso · `[x]` hecho y probado · `[-]` descartado

---

## Fase 0: lanzar la v1

| | ID | Qué | Quién |
|---|---|---|---|
| [x] | L-1 | Compra PRO: llegan el plan mensual y el anual | Juan (App Store Connect) |
| [x] | L-2 | Quitar del build final la pantalla "Diagnóstico de compras" | Claude |
| [x] | L-3 | Quitar la clave compartida `APP_KEY` de la app y rotarla en el servidor | Claude (deploy con tu OK) |
| [ ] | L-4 | Cuestionario de privacidad (App Privacy) y clasificación por edad | Juan, con guía |
| [ ] | L-5 | Subir las 8 capturas nuevas y pegar el texto de `brand/appstore/ficha.md` | Juan |
| [ ] | L-6 | Enviar a revisión de Apple | Juan |
| [x] | L-7 | Bajar `FREE_MONTHLY_STATEMENTS` de 30 a 1 en `server/wrangler.jsonc` y publicar | Claude |

> Recomendación: L-2 a L-6 pueden ir antes o en paralelo con la fase 1. Si la v1 sale con presupuesto y la v1.1 lo cambia por ingresos, no pasa nada.

---

## Fase 1: MVP del analista

Orden recomendado. Cada bloque se apoya en el anterior.

### M-1 · Quitar el presupuesto mensual
Kuki deja de pedir un valor base. "Te quedan" es lo que te entró este mes menos lo que gastaste, porque los ingresos pueden variar. Los ingresos planeados (sueldo, contratos) se integran después, con la proyección (fase 2).

- [x] **M-1.1** Quitar el paso "¿Cuánto quieres gastar al mes?" del onboarding.
- [x] **M-1.2** Quitar "Presupuesto mensual" de Ajustes.
- [x] **M-1.3** "Te quedan", "Tu mes", sugerencias de Metas, widgets y Kuki ✨ usan lo que entró en el mes. Sin ingresos este mes, el Home pide anotarlos.
- [x] **M-1.4** Alertas: "Ya gastaste el 80% / más de lo que te entró" en lugar de "del presupuesto".
- [x] **M-1.5** Quitar la herramienta `set_budget` del servidor (Worker). Mientras tanto, la app responde que ya no hay presupuesto. Requiere deploy con tu OK.

### M-2 · Inventario de deudas completo
Hoy una deuda es una meta con saldo, tasa y cuota. Para el analista falta:

- [x] **M-2.1 Tipo de deuda:** tarjeta, crédito de consumo, libre inversión, vehículo, vivienda, crédito digital, préstamo de una persona.
- [x] **M-2.2 Día de pago** de cada deuda, con aviso 3 días antes y el día de pago (como los gastos fijos).
- [x] **M-2.3 Cuota mensual obligatoria** al crear una deuda (sin ella no hay plan). La tasa sigue opcional, con ayuda "¿dónde la encuentro?".
- [x] **M-2.4 Las cuotas cuentan como gasto fijo** en la proyección, sin duplicar los abonos.
- [x] **M-2.7** Mostrar las cuotas próximas en "Próximos cobros" del Home, con "¿Ya pagaste la cuota?" que abre Abonar.
- [x] **M-2.5 Plan de pago** avalancha / bola de nieve con fecha de fin por deuda (KUKI-104).
- [x] **M-2.6 Simulador de abono:** reducir plazo o reducir cuota, con pasos en la app del banco (KUKI-105).

### M-3 · Diagnóstico (KUKI-103)
La pantalla "aha". Con los datos que ya tiene la app; los extractos la harán más precisa después.

- [x] **M-3.1 Motor del diagnóstico** (`Shared/Diagnosis.swift`, con pruebas): endeudamiento, "¿te alcanza este mes?", cómo cerraste el mes pasado y costo promedio de la deuda. Lo que entra al mes = promedio de los últimos 3 meses con ingresos.
- [x] **M-3.2 Banderas rojas:** cuotas > 40% de lo que entra, cerrar el mes en rojo, deuda con tasa > 25% E.A., más del 60% comprometido entre cuotas y fijos, deudas sin cuota.
  - [ ] Pendiente para cuando haya extractos (M-7): compras pequeñas diferidas a muchas cuotas, saldo en cero antes del pago, gastos fijos que suben.
- [x] **M-3.3 Puntaje Kuki 0–100** (verde 2, amarillo 1, rojo 0; se necesitan al menos 2 indicadores) con el aviso de que no es el puntaje de las centrales de riesgo.
- [x] **M-3.4 Pantalla de diagnóstico** con puntaje, alertas y una tarjeta por indicador ("qué significa" y "qué hacer"). Acceso desde el Home y desde "Tu mes".
- [ ] **M-3.5 Umbrales revisados** por alguien que analice crédito (son supuestos; ver plan).

### M-4 · Onboarding nuevo (KUKI-106)
Corto y visual: muestra lo que hace Kuki, no pide datos. Pedir deudas o gastos fijos en el ingreso lo hacía largo y aburrido (ver decisiones).

- [x] **M-4.1** Bienvenida + 3 pantallas con mini pantallas animadas: "Anota en segundos" (SMS y voz → gasto), "Sal de deudas con un plan" (barras que bajan y fecha de libre de deudas) y "Pregúntale a Kuki ✨" (chat).
- [x] **M-4.2** Sin pasos de datos ni pantalla de avisos: el permiso de notificaciones lo pide la app al entrar.
- [x] **M-4.3** Home vacío: tarjeta "Arma tu plan" con Una deuda · Una meta · Gastos fijos.
- [ ] **M-4.4** Medir con 3–5 personas que el ingreso se sienta corto. *Juan*

### M-5 · Home centrado en el plan
- [x] **M-5.1** Tarjeta "Tu plan": próxima deuda a atacar, abono sugerido del mes con botón "Abonar" y "libre de deudas en …". Sin deudas, muestra la meta de ahorro.
- [x] **M-5.2** Acceso al diagnóstico con el puntaje Kuki.
- [x] **M-5.3** Orden nuevo: Te quedan → Tu plan → Próximos cobros → Salud financiera → Movimientos → nivel (compacto, al final).

### M-6 · Kuki ✨ conoce tu plan
- [x] **M-6.1** El resumen que recibe el chat incluye el plan de deudas (orden, fecha de fin de cada una, intereses), la sugerencia del mes y el diagnóstico con alertas (`KukiTools.analystSummary`, con pruebas).
- [x] **M-6.2** Respuestas a "¿a qué deuda le abono?", "¿y si abono 100/200/500 mil al mes?", "¿y si abono 500 mil una vez?" y "¿reducir plazo o cuota?" con números del motor, ya calculados en el resumen.
- [x] **M-6.3** Herramienta `simulate_debt` en el servidor para montos libres (ej. "¿y si abono 340 mil?"). Requiere deploy del Worker con tu OK. Ir junto con M-1.5 (quitar `set_budget`) y actualizar el prompt para que mencione deudas y diagnóstico.

### M-7 · Lector de extractos con IA (KUKI-101, KUKI-102)
Cualquier banco y formato: el teléfono arma el texto y quita los datos personales, la IA lo entiende y devuelve datos estructurados, el teléfono los verifica y la persona confirma.

- [~] **M-7.0 Reunir extractos reales.** Hay 3 de Bancolombia (2 tarjetas y cuenta de ahorros, sep. 2026), formato documentado en [extractos-formato.md](extractos-formato.md). Faltan Davivienda y un segundo mes. *Juan*
- [~] **M-7.1 Importar PDF** (y PDF con clave) desde el botón "+" → "Subir extracto". Falta: "Compartir" desde otras apps, y fotos/pantallazos con Vision.
- [x] **M-7.2 Texto por filas en el teléfono:** agrupar las líneas del PDF por posición (PDFKit) para que cada fila quede "fecha | descripción | valor | saldo" y quitar las repeticiones. Probado con los 3 extractos de Bancolombia.
- [x] **M-7.3 Quitar datos personales en el teléfono** antes de enviar: nombre de la persona (el de su cuenta Kuki), direcciones, números de cuenta y cédula, teléfonos y correos.
- [x] **M-7.4 Lectura con IA** (publicada; probada con los 3 extractos: tarjetas en ~6 s, cuenta trimestral de 414 movimientos en ~1 min, por trozos en paralelo) (`/api/statement` en el servidor, OpenAI con salida en JSON con esquema fijo): tipo de documento, banco, totales, deudas con cuotas y tasa, y movimientos. Sirve para cualquier banco, sin lectores por formato.
- [x] **M-7.5 Verificación en el teléfono:** cuadrar los números (saldo anterior + abonos − cargos = saldo actual; deuda de tarjeta ≥ lo pendiente de cuotas y ≤ cupo; tasas razonables). Entrada/salida se corrige con el saldo de cada fila. Si no cuadra, se marca para revisar.
- [x] **M-7.6 Revisión antes de guardar:** la persona ve lo leído, corrige y elige qué guardar; sin duplicar lo que llegó por SMS o Apple Pay; pagos de tarjeta no cuentan como gasto.
- [~] **M-7.7 Deudas del extracto** (al guardar se crea o actualiza la tarjeta; las alertas se muestran en la revisión, falta llevarlas al diagnóstico) al inventario (tarjeta con su saldo, tasa y pago mínimo; compras diferidas) y banderas nuevas en el diagnóstico: compras pequeñas a muchas cuotas, refinanciaciones, intereses de mora, saldo en cero antes del pago.
- [~] **M-7.8 Límites:** (hecho en el servidor; falta mostrar en la app cuántos quedan) permiso de IA (el que ya existe), 1 extracto al mes gratis e ilimitados con PRO, tamaño máximo y límite por usuario en el servidor.

---

### M-8 · Nuevo gasto y medios de pago
- [x] **M-8.1** Diseño nuevo: teclado visible al abrir y se esconde al tocar un detalle; filas de Categoría, Medio de pago, Fecha y Nota.
- [x] **M-8.2** Hoja de categorías en grilla (de Kuki y propias, con "+ Nueva"); Kuki sugiere la categoría por la nota.
- [x] **M-8.3** Fecha del gasto (Hoy, Ayer u otro día).
- [x] **M-8.4** Medios de pago con tipo (efectivo, débito, crédito, billetera) y últimos 4 dígitos; los SMS y extractos los reconocen por "*1234".
- [x] **M-8.5** Tarjeta de crédito conectada a su deuda: la compra suma a la deuda y cuenta como gasto; el pago de la tarjeta no resta de "Te quedan" (no se cuenta dos veces). Ver decisiones.
- [x] **M-8.6** Datos de la tarjeta en Medios de pago (corte, pago, tasa, cupo, cuota de manejo): crea su deuda sola (no gasta cupo gratis), la primera cuota sigue el corte y la deuda muestra «Tu tarjeta» con consejos y próximos pagos. Una cuenta principal (no crédito) guarda el saldo; se quitó Efectivo y «Tu saldo».
- [x] **M-8.7** Tour guiado la primera vez: oscurece la pantalla, ilumina el control real y Kuki guía el primer gasto (+ → monto → categoría → Guardar) y luego el primer fijo. Avanza con los toques de verdad, se puede saltar y no sale a quien ya tiene gastos. En desarrollo: `-tour 1` lo fuerza.
- [x] **M-8.8** «Borrar todos mis datos» en Cuenta: borra movimientos, categorías, cuentas, fijos, metas y deudas del iPhone, iCloud y la copia (se pisa con una vacía; no se restaura la vieja mientras no suba). La cuenta en D1 sigue abierta; para borrarla está «Eliminar cuenta».

### M-9 · Sincronizar con iCloud (2026-12-04)
- [x] Movimientos, metas y gastos fijos van a CloudKit (base privada `iCloud.co.kuki.app`). Solo la app sincroniza; los widgets leen el mismo archivo sin sincronizar. Si falta el permiso de iCloud, la app sigue funcionando solo en el iPhone.
- [x] Por iCloud llave-valor pasan los medios de pago, los días sin gastos, las categorías propias y ocultas, la moneda y la mascota. Los recordatorios y la apariencia son de cada teléfono.
- [x] "Eliminar cuenta" borra uno por uno para que el borrado llegue también a iCloud.
- [x] Los textos de la app y de la web (privacidad, soporte, landing) dicen "en tu iPhone y tu iCloud".
- [x] Web publicada con los textos nuevos (2026-12-04).
- [ ] Juan: antes del próximo TestFlight, crear el esquema en desarrollo y desplegarlo a producción. Sin este paso los builds de TestFlight no sincronizan, aunque tampoco fallan.
  - Correr la app desde Xcode en un iPhone con iCloud y crear un movimiento, una meta y un gasto fijo.
  - En CloudKit Console → `iCloud.co.kuki.app` → "Deploy Schema Changes" a Production.
- [ ] Probar el cambio de celular: instalar en un segundo iPhone o en un simulador con la misma cuenta de iCloud y ver que llegan los datos.

### M-10 · Páginas legales (2026-12-04)
- [x] Términos de uso en `/terminos/` y `/en/terms/`. La licencia es la EULA estándar de Apple, se rige por la ley de Colombia y deja a salvo la Ley 1480.
- [x] Privacidad reescrita:
  - Un resumen "En corto".
  - Qué se envía a OpenAI desde el chat y desde el lector de extractos.
  - Una tabla de lo que guarda el servidor y por cuánto tiempo.
  - Una tabla de proveedores, la transferencia internacional y los derechos de la Ley 1581 con sus plazos.
- [x] Footers enlazan Términos. La app enlaza los términos en el login y en la tienda de PRO.
- [x] Ajustes → "Acerca de": términos, privacidad, escríbenos (soporte@getkuki.app) y versión con build (2026-12-06).
- [x] Web publicada (2026-12-04).
- [x] Responsable identificado con nombre y cédula en privacidad y términos.
- [ ] Juan: que un abogado revise términos y privacidad antes del lanzamiento.
- [ ] Juan: en App Store Connect, poner `https://getkuki.app/terminos/` como EULA personalizada o en la descripción.

### Ajustes · Seguridad y datos (2026-12-06)
- [x] Se quitó la automatización de SMS del banco (intent, lector y guía). Solo queda Apple Pay automático. Los movimientos viejos con origen "SMS" se siguen mostrando.
- [ ] Volver a tomar las capturas de App Store que muestran "SMS" (`brand/appstore/`).
- [x] Bloquear con Face ID (o el código del iPhone). Pide Face ID al volver a la app, no tras cancelar el aviso.
- [x] Exportar datos: diálogo con formato y periodo. Copia `.json` (todo, gratis) o movimientos del periodo en Excel `.xlsx` o `.csv` (PRO). El `.xlsx` lo genera la app sin librerías y lleva los montos como números.
- [x] Importar copia: solo agrega lo que falta por uid; nunca borra ni cambia nada.
- [ ] Probar Face ID en un iPhone real; en el simulador ya se probó.
- [x] Compra de PRO: indicador "Procesando tu compra…", pantalla de bienvenida y avisos si queda pendiente o falla. Se quitó el diagnóstico de compras.
- [ ] Probar una compra de PRO en TestFlight (sandbox) o desde Xcode (usa `Kuki.storekit`).

### M-11 · Cuentas en el servidor (2026-12-04)
Se guarda solo la cuenta. Las finanzas siguen en el iPhone y el iCloud; pasarlas al servidor sería otra migración más grande, para Android, finanzas compartidas o el portal de renta.
- [x] D1 `kuki` (binding `DB`; antes `kuki-users`), tabla `users`:
  - `id` es el HMAC del id de Apple o Google.
  - Correo y nombre se cifran con AES-GCM.
  - Además: proveedor, plan, versión, fecha de registro y última visita.
  - Las llaves salen de `USER_DATA_KEY` con HKDF (`server/src/users.ts`).
- [x] Se crea o actualiza al iniciar sesión. `/api/ping` registra última visita, plan y versión (la app lo llama al abrirse, máximo cada 6 horas). `DELETE /api/account` borra el registro y la app lo llama al eliminar la cuenta.
- [x] Prueba: `node --experimental-strip-types server/src/users.check.ts`.
- [x] Privacidad actualizada en español e inglés.
- [x] En producción (2026-12-04): tabla aplicada, `USER_DATA_KEY` creada y servidor publicado.
- [ ] Admin dentro de Cloudflare, detrás de Cloudflare Access: lista de usuarios con correo y nombre descifrados, activos y PRO. Será la base del CMS del portal de renta.

### M-12 · Estabilizar para lanzar (2026-12-04)
- [x] Servidor:
  - Sin `APP_KEY`: chat y extractos exigen sesión.
  - Cupos atómicos en D1, contados antes de llamar a OpenAI.
  - Límite por IP y `STATEMENT_LIMIT`.
  - Extracto con tope de tamaño.
  - El chat valida mensajes y `tool_calls`.
- [x] Eliminar cuenta: revoca el token de Apple (migración `0002`, `server/src/apple.ts`) y la app reintenta si falla.
- [x] Diagnóstico de compras solo en DEBUG. Manifiesto de privacidad con Product Interaction.
- [x] Cierres inesperados arreglados:
  - Dictado doble.
  - Foto del recibo.
  - Montos enormes (`Int(money:)`).
  - Deudas con id repetido.
  - `try!` de la base.
  - CloudPrefs.

  Prueba: `KukiTests/CrashGuardTests.swift`.
- [x] En producción (2026-12-04): migración `0002`, `APP_KEY` borrada, secretos de Apple (.p8) y deploy.
- [ ] Después del lanzamiento:
  - Ligar PRO al usuario (`appAccountToken`).
  - Sesiones revocables.
  - `Store.didChange` fuera del hilo principal.
  - Quitar la UI del importador de extractos.
  - Revisión del abogado.
  - Admin de cuentas.

### M-13 · Copia en la nube, sin cuenta y administrador (2026-12-04)
- [x] Copia cifrada por cuenta en D1:
  - `PUT/GET /api/backup`, tabla `backups` (migración `0003`).
  - JSON comprimido y cifrado con llave propia (`kuki-backup-aes`) atada al id de la cuenta.
  - La app sube al cambiar (huella SHA-256) y al pasar a segundo plano.
  - Al iniciar sesión o al abrir vacío, suma lo que falte por uid y limpia repetidos (`Kuki/CloudBackup.swift`).
- [x] Sin cuenta ("Continuar sin cuenta"):
  - Todo local más iCloud.
  - Kuki ✨ y PRO piden crear cuenta.
  - En Ajustes: "Crear cuenta" y nota de dónde están los datos.
- [x] Administrador en su propio repo (`kuki-admin`, Worker en `admin.getkuki.app`), con la misma base que bison (TanStack Start, Hono, Better Auth, Drizzle, shadcn):
  - Una sola base D1 (`kuki`): las tablas del admin llevan el prefijo `admin_*` y tienen su propia tabla de migraciones.
  - Equipo propio con invitación (enlace de un solo uso, 48 h) y roles owner, admin y soporte.
  - Resumen, Cuentas (correo descifrado, filtros en la URL, panel lateral) y Actividad.
  - Suspender, plan a mano y eliminar (revoca Apple). Permisos validados también en la API. No puede ver la copia.
  - La web (getkuki.app) y la API de la app siguen en `server/`.
- [x] Cuenta suspendida: 403 en auth, ping, chat, extractos y copia → la app cierra sesión y lo explica. Eliminar cuenta sigue funcionando.
- [x] Privacidad (ES/EN), notas para el revisor y pruebas (`users.check.ts`, `CloudBackupTests`).
- [ ] Juan: migración `0003` remota, deploy de `server/` (quita el admin viejo), secretos y deploy de `kuki-admin`, crear el owner con `/api/setup`, borrar la base `kuki-admin` que ya no se usa.
- [ ] Después:
  - Cambios por registro (borrados entre equipos con distinto Apple ID).
  - Índice HMAC del correo para buscar pasando ~10 mil cuentas.
  - Rol para la contadora (agregarlo en `kuki-admin/src/lib/permissions.ts`).

## Métricas (decidido 2026-12-02: por ahora solo herramientas gratis)
- [ ] App Store Connect: descargas, suscriptores PRO, ingresos. *Juan*
- [ ] OpenAI: revisar gasto en platform.openai.com/usage y poner tope mensual en Billing → Limits. *Juan*
- [ ] Cloudflare Web Analytics para getkuki.app (sin cookies). *Juan*
- [ ] Más adelante: pantalla en `getkuki.app/admin` con eventos anónimos (Analytics Engine, usuario cifrado, sin contenido). Requiere actualizar la política de privacidad.

## Después del MVP (fase 2)

No se trabaja hasta cerrar la fase 1, salvo que se decida lo contrario en `decisiones.md`.

- Ingresos planeados (fijos y variables, confirmados o estimados) y proyección a 12 meses con escenarios (KUKI-201).
- Favores financieros y créditos compartidos (KUKI-202).
- "Listo para pedir crédito de vivienda" (KUKI-204).
- App Android.
- Declaración de renta con contadora (idea, 2026-12-03, sin definir). Servicio aparte, con pago adicional para iniciarlo. La app sería el portal para recoger los datos: extractos de todos los bancos y cuentas, más documentos. Tendría una sección dedicada al estado de la declaración. Una contadora la gestiona a mano desde un admin propio. El lector de extractos actual se mantiene y sería la base para recoger esos datos.
- Push y campañas desde el administrador (2026-12-06). Desplegado.
  - [x] La app registra el token de APNs y lo manda en el ping (`users.push_token` / `push_env`, migración 0004).
  - [x] En el admin, push a una cuenta (panel de la cuenta) y Campañas por push o correo (Resend), por segmento: todas, PRO, gratis, activas o inactivas.
  - [x] Baja de correos con enlace firmado y one-click (`users.email_opt_out`).
  - [ ] Secretos del admin en producción: `APNS_KEY_ID`, `APNS_PRIVATE_KEY`, `RESEND_API_KEY`, `EMAIL_FROM` (Juan).
  - [ ] Primera push real desde producción (APNs exige HTTP/2; en local no funciona).
  - [ ] Los invitados no reciben push porque no tienen cuenta.
  - [ ] Correos a cuentas de Apple con "ocultar mi correo" (`@privaterelay.appleid.com`): registrar el dominio de envío en Apple Developer > Sign in with Apple for Email Communication.
  - Los avisos locales (racha, cobros, cuotas) se quedan en el teléfono.
- Gastos divididos (2026-12-10). Sin servidor: todo queda en el iPhone.
  - [x] «Dividir» entre 2 y 6 al anotar un gasto o desde su detalle. El mes cuenta solo tu parte (`Movement.owed`).
  - [x] Tarjeta «Te deben» en Inicio: «Cobrar» (compartir por WhatsApp) y «Me pagó», que devuelve la plata a la cuenta sin contarla como ingreso.
  - [ ] Probar en un iPhone real y subir en la próxima build.
  - Más adelante: nombres de quién debe, montos distintos por persona y «Kuki Hogar» (finanzas compartidas con cuenta, PRO).
- Topes por categoría (2026-12-11). No es un presupuesto general: cada categoría puede tener un máximo al mes.
  - [x] Se ponen en Ajustes → Categorías («Tope»), se sincronizan por iCloud y avisan al 80% y al 100%.
  - [x] En Análisis, la tarjeta «Tus topes» muestra cuánto llevas y cuánto queda.
  - [ ] Probar en un iPhone real y subir en la próxima build.
