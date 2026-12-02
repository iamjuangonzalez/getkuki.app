# Ficha de Kuki Finanzas en la App Store

Idioma: **Spanish (Mexico)**. Todo cabe en los límites de Apple; los números entre paréntesis son caracteres usados / máximo.

---

## Nombre (13/30)
```
Kuki Finanzas
```

## Subtítulo (28/30)
```
Tus gastos en orden, sin lío
```

## Texto promocional (140/170)
Se puede cambiar en cualquier momento sin enviar una versión nueva.
```
Kuki anota tus gastos desde Apple Pay, los SMS de tu banco y Siri. Mira cuánto te queda cada día y pregúntale lo que quieras a tu asistente.
```

## Descripción
```
¿Se te olvida anotar tus gastos? A Kuki no.

Kuki es la forma más fácil de saber cuánto te queda para el resto del mes. Anota tus gastos casi solo, te muestra cuánto puedes gastar al día y te avisa antes de que te pases.

ANOTA SIN ESFUERZO
• Pagos con Apple Pay que se anotan solos.
• Lee los SMS de tu banco y crea el movimiento por ti.
• "Oye Siri, anota un gasto en Kuki".
• Widgets con botones de gasto rápido y el botón de Acción del iPhone.
• O en 5 segundos con el teclado de Kuki.

SABE CUÁNTO TE QUEDA
• Tu saldo del mes y cuánto puedes gastar al día, de un vistazo.
• ¿Tus ingresos varían? Kuki puede usar lo que entra cada mes en vez de un presupuesto fijo.
• Alertas al llegar al 80% y al 100% de tu presupuesto.
• Recordatorio a la hora que elijas si se te olvidó anotar.

METAS Y DEUDAS
• Crea metas de ahorro (un viaje, tu fondo de emergencia) o registra tus deudas (tarjeta, préstamo).
• Kuki proyecta cuánto te va a sobrar en el mes y te sugiere a dónde moverlo: primero la deuda que más interés te cobra, luego lo que necesitas para llegar a tus metas a tiempo.
• Abona con un toque y mira cómo avanza cada meta.

TU MES, DE UN VISTAZO
• Toca a tu compañero y mira tu análisis: ingresos, gastos, ahorro, proyección a fin de mes, gasto por categoría y tus últimos 6 meses.

KUKI, TU ASISTENTE
• Pregúntale "¿cuánto llevo en domicilios este mes?" o pídele "anota 20 mil de almuerzo".
• Consejos claros para cuidar tu plata, sin regaños.

UN JUEGO QUE TE AYUDA A VOLVER
• Rachas de días seguidos anotando y niveles.
• Elige a tu compañero: marranito, gatico, perrito… y desbloquea más subiendo de nivel.

TUS DATOS, EN TU IPHONE
Tus movimientos se guardan en tu iPhone. Solo cuando chateas con Kuki se envía tu pregunta y un resumen de tu mes para responderte, y no guardamos tus conversaciones.

KUKI PRO
Gratis tienes todo para anotar y controlar tus gastos, 2 metas y 15 mensajes diarios con Kuki. Con Kuki PRO hablas con Kuki sin límite, creas metas ilimitadas y tienes todos los compañeros desde el primer día.
• Mensual o anual (el anual equivale a 10 meses: 2 meses gratis).
• La suscripción se renueva automáticamente salvo que la canceles al menos 24 horas antes del fin del periodo, desde Ajustes > tu nombre > Suscripciones.

Términos de uso: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Política de privacidad: https://getkuki.app/privacidad/
```

## Palabras clave (94/100)
Separadas por coma, sin espacios. No repiten palabras del nombre ni del subtítulo (Apple ya las indexa) y no usan marcas de otros (Apple rechaza eso).
```
presupuesto,ahorro,finanzas,control,dinero,plata,cuentas,quincena,ingresos,billetera,asistente
```

## URLs
| Campo | Valor |
|---|---|
| URL de soporte | `https://getkuki.app/soporte/` |
| URL de marketing | `https://getkuki.app` |
| Política de privacidad | `https://getkuki.app/privacidad/` |

## Categoría
- Principal: **Finanzas**
- Secundaria (opcional): **Productividad**

## Capturas (iPhone 6,9")
En `brand/appstore/`, en este orden:
1. `1-inicio.png` — Sabe cuánto te queda cada día
2. `2-agregar.png` — Anota un gasto en 5 segundos
3. `3-kuki.png` — Pregúntale a Kuki, tu asistente
4. `4-movimientos.png` — Todos tus gastos, en orden
5. `5-ajustes.png` — Elige a tu compañero

Apple las adapta solas a los tamaños más pequeños.

## Notas para el revisor (App Review Information)
```
Kuki es una app de finanzas personales. Para entrar, use "Continuar con Apple" (funciona con cualquier Apple ID) o Google.

Los movimientos se guardan en el dispositivo. El asistente Kuki (pestaña "Kuki") envía la pregunta y un resumen del mes a nuestro servidor (getkuki.app), que usa OpenAI para responder; no se guardan conversaciones.

Kuki PRO (suscripción mensual/anual) quita el límite de 15 mensajes diarios del asistente y de 2 metas, y desbloquea todos los compañeros en Más > Tu Kuki. Se compra en Más > Ver planes o al intentar crear una tercera meta.

Las automatizaciones (Apple Pay, SMS del banco) se configuran en la app Atajos; hay guías en Más > Automatizaciones.
```
Contacto: tu nombre, teléfono y correo. **Iniciar sesión requerido: No hace falta cuenta de demo**, porque Apple puede entrar con "Continuar con Apple".

---

## Pendiente antes de enviar (no es parte de la ficha)
- Privacidad de la app (cuestionario "App Privacy"): lo llenamos juntos.
- Clasificación por edad: cuestionario corto en App Information.
- Quitar del build final el diagnóstico de compras y la clave compartida `APP_KEY`.
- Comprobar la compra PRO con una cuenta de pruebas (sandbox).
