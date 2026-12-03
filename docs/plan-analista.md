# Plan: Kuki analista

Versión completa y navegable (privada): https://claude.ai/artifact/X4GnDU2CoTH193KBd7yBYD

Resumen para tener a mano en el repo.

## Visión
Kuki es el analista financiero que llevas en el bolsillo: entiende tus extractos, te dice la verdad sobre tus deudas y te acompaña mes a mes hasta salir de ellas, ahorrar y estar listo para pedir tu crédito de vivienda.

## Principios
1. **Extender Kuki**, no construir otra app.
2. **El "aha" es el diagnóstico**: en menos de 2 minutos ves endeudamiento, banderas rojas y plan.
3. **El motor calcula, la IA explica.**
4. **Tus datos en tu iPhone**: lectura en el teléfono; al servidor solo texto sin datos personales y con permiso.
5. **Salir de deudas es gratis**; PRO cobra por profundidad y comodidad. Sin vender datos ni ofrecer créditos.
6. **Empresa y abogado** antes de integrar centrales de riesgo o hablar de inversión.

## Fases
| Fase | Cuándo | Qué |
|---|---|---|
| 0 | Dic 2026 | Lanzar la v1 |
| 1 · MVP | Ene–mar 2027 | Ingresos, deudas, diagnóstico, onboarding, extractos ([backlog](mvp-backlog.md)) |
| 2 | Abr–jun 2027 | Proyección 12 meses, favores financieros, crédito de vivienda, Android |
| 3 | Jul–dic 2027 | Open Finance, centrales de riesgo, educación en inversión, México |

## Diagnóstico: umbrales iniciales (supuestos, calibrar)
| Indicador | Cálculo | Verde | Amarillo | Rojo |
|---|---|---|---|---|
| Endeudamiento | cuotas ÷ ingreso fijo neto | < 30% | 30–40% | > 40% |
| Liquidez | días que dura el saldo | > 30 | 10–30 | < 10 |
| Saldo antes del pago | mínimo 3 días antes del ingreso | > 10% del ingreso | 0–10% | 0 o sobregiro |
| Costo de la deuda | tasa E.A. promedio ponderada | < 15% | 15–25% | > 25% |

## Fórmulas del motor (`Shared/DebtEngine.swift`)
```
Tasa mensual      i = (1 + E.A.)^(1/12) − 1
Cuota fija        C = S · i / (1 − (1 + i)^(−n))
Reducir plazo     misma cuota, menos meses → menos intereses
Reducir cuota     mismos meses, cuota menor → más liquidez
Avalancha         el extra a la tasa más alta
Bola de nieve     el extra al saldo más pequeño
```

## Pendiente de verificar (legal y mercado)
Estado de Open Finance en Colombia (Decreto 1297 de 2022 y reglas de la SFC), alcance de asesoría vigilada (Decreto 661 de 2018), guías vigentes de App Store y Google Play para apps financieras, cobertura y costo de Belvo/Prometeo.
