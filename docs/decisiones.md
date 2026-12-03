# Decisiones

Registro corto de decisiones de producto y técnicas: qué se decidió, por qué y qué implica. Lo más reciente arriba.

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
