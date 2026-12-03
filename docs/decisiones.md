# Decisiones

Registro corto de decisiones de producto y técnicas: qué se decidió, por qué y qué implica. Lo más reciente arriba.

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
