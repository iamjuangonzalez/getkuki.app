# Decisiones

Registro corto de decisiones de producto y técnicas: qué se decidió, por qué y qué implica. Lo más reciente arriba.

---

## 2026-12-03 · Tarjeta de crédito: la compra es el gasto, el pago no

**Decisión:** una compra con tarjeta de crédito cuenta como gasto del mes y sube la deuda de esa tarjeta. El pago (abono) a una tarjeta de crédito **no** resta de "Te quedan", porque solo pasa plata de la cuenta a la deuda. Los abonos a créditos donde la compra no pasó por Kuki (libre inversión, vehículo…) sí siguen contando.

**Por qué:** si la compra y el pago cuentan, la misma plata se resta dos veces (aprobado por Juan).

**Implica:** M-8.4/M-8.5. Los medios de pago pasan a tener tipo y últimos 4, y una tarjeta de crédito se enlaza con su deuda en Metas.

---

## 2026-12-02 · Extractos: la IA los lee, no un lector por formato

**Decisión:** el lector de extractos usa IA (OpenAI, vía nuestro servidor) para entender cualquier banco y formato. Antes de enviar, el teléfono arma el texto por filas y quita datos personales. La IA devuelve JSON con un esquema fijo; el teléfono verifica que los números cuadren y la persona confirma antes de guardar. Los cálculos (plan, diagnóstico) siguen en el motor.

**Por qué:** hay demasiados bancos y formatos; mantener un lector por cada uno no escala (pedido de Juan). La prueba con extractos reales mostró que el texto por filas sale limpio (~7 mil caracteres una tarjeta, ~27 mil una cuenta trimestral).

**Implica:** los extractos (sin datos personales) pasan por OpenAI, así que se pide el permiso de IA y se avisa claro. El servidor no guarda nada. Reemplaza la idea de "plantillas por banco" del plan; [extractos-formato.md](extractos-formato.md) queda como referencia para las pruebas y la verificación.

---

## 2026-12-02 · Onboarding corto y visual, sin pedir datos

**Decisión:** el ingreso son 4 pantallas que muestran lo que hace Kuki con animaciones. No se piden deudas, gastos fijos ni metas, ni hay pantallas de "así arrancas" o de avisos.

**Por qué:** la versión con pasos de datos se sentía larga y aburrida (feedback de Juan). Explicar los avisos es obvio.

**Implica:** los datos se piden dentro de la app cuando aportan (M-4.3 / M-5). Esto reemplaza la idea del plan de mostrar el diagnóstico en el onboarding; el "aha" llega en el Home cuando hay datos.

---

## 2026-12-02 · Diagnóstico sin extractos: indicadores adaptados

**Decisión:** mientras no haya extractos, el diagnóstico usa lo que Kuki ya sabe. "Liquidez" se mide como "¿te alcanza lo que queda para lo que falta del mes?" y "saldo antes del pago" se reemplaza por "cómo cerraste el mes pasado". Lo que entra al mes es el promedio de los últimos 3 meses con ingresos.

**Por qué:** Kuki no conoce el saldo real de la cuenta; inventarlo daría números falsos.

**Implica:** cuando llegue el lector de extractos (M-7) se pueden sumar el saldo real y las banderas de compras diferidas. Los umbrales siguen siendo supuestos (M-3.5).

---

## 2026-12-02 · Quitar el presupuesto mensual, sin reemplazarlo todavía

**Decisión:** Kuki ya no pide un valor base: ni presupuesto en el onboarding ni en Ajustes. "Te quedan" es lo que te entró este mes menos lo que gastaste.

**Por qué:** muchos ingresos son variables, y tener presupuesto *y* registrar ingresos confundía. Pedir el sueldo como valor fijo tendría el mismo problema.

**Implica:** backlog M-1. Los ingresos planeados (fijos y variables, confirmados o estimados) se integran en la fase 2, junto con la proyección a 12 meses, para no desviarnos del MVP.

---

## 2026-12-02 · Compra PRO resuelta

Los dos planes (mensual y anual) ya llegan desde Apple. El error `noAccount` de TestFlight ya no aplica. Juan lo resolvió en App Store Connect.

---

## 2026-12-02 · El motor calcula, la IA explica

**Decisión:** tasas, cuotas, fechas y planes salen de `Shared/DebtEngine.swift` (funciones puras con pruebas). La IA nunca inventa un número financiero.

**Por qué:** un error en un número de deuda rompe la confianza y puede llevar a malas decisiones.

**Implica:** cada cálculo nuevo (diagnóstico, proyección) va con pruebas cuyos valores esperados se calculan aparte. Si llega Android, usa los mismos casos.

---

## 2026-12-02 · Extender Kuki en vez de una app nueva

Kuki ya tiene captura automática, metas y deudas, gastos fijos y chat. El analista se construye encima. Ver [plan-analista.md](plan-analista.md).
