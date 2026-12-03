# Formato de los extractos (para el lector M-7)

Notas de cómo vienen los PDF, para escribir los lectores por banco. **Sin datos personales**: los ejemplos usan montos inventados.
Los PDF reales están en `docs/extractos/` (ignorada por git, nunca se suben).

Texto sacado con PDFKit (`PDFPage.string`), igual que lo hará la app en el iPhone.

---

## Bancolombia · Tarjeta de crédito (Visa/Mastercard)

Archivo: `<últimos 4>_<MES><AÑO>.pdf`. Sin clave. 2–4 páginas.

**Ojo:** cada etiqueta sale repetida 3 veces en la misma línea (`Tarjeta: ***1234 Tarjeta: ***1234 Tarjeta: ***1234`). Hay que quitar repeticiones antes de leer.

Formato de números: `$ 1.234.567,89` (punto de miles, coma decimal).

**Encabezado (página 1)**
| Campo | Cómo aparece |
|---|---|
| Últimos 4 | `Tarjeta: *********1234` |
| Deuda total al corte | línea `Deuda a la fecha de corte:` y el monto en la siguiente |
| Cupo | `Cupo total: $ 9.000.000,00` · `Disponible: $ …` |
| Periodo | `17 ago - 15 sep. 2026` |
| Pago total / mínimo | `Pago Total:` / `Pago mínimo:` y el monto en las líneas siguientes |
| Fecha límite | `Pagar antes de:` → `oct. 05, 2026` |
| Intereses del mes | `+ Intereses corrientes` → `$ …` · `+ Intereses de mora` → `$ …` |
| Otros cargos | `+ Otros cargos` (cuota de manejo, comisiones, IVA) |

**Tasas vigentes**
```
Compra 2 - 36 cuotas 2.1593% 29.2215%      ← mes vencido, efectivo anual
Avances 2.1593% 29.2215%
Mora 2.1593% 29.2215%
```

**Movimientos (página 2+)**
Dos bloques: `Nuevos movimientos entre …` y `Movimientos antes de …`. Cada compra ocupa dos líneas:
```
092829 11/08/2026 NOMBRE DEL COMERCIO
$ 310.000,00 2/36 $ 8.600,00 2,1593 % 29,2215 % $ 293.000,00
```
= autorización · fecha · descripción, y luego: valor original · cuota actual/total · cuota mensual · tasa MV · tasa EA · saldo pendiente.

Movimientos del mes sin cuotas (intereses, cuota de manejo, abonos):
```
15/09/2026 $ 8.020,29 $ 8.020,29 $ 0,00
INTERESES CORRIENTES
```
(aquí la descripción va **después** de la línea con montos). Abonos con valor negativo (`ABONO DEBITO AUTOMATICO`).

Descripciones útiles: `AMPLIACION DE PLAZO` (refinanciación), `REVERSION DE ABONO`, `CUOTA DE MANEJO`, `INTERESES CORRIENTES`.

**Qué saca Kuki:** cada compra diferida con saldo pendiente se vuelve una deuda candidata (o se agrupan como "Tarjeta ****1234": saldo = deuda al corte, cuota ≈ pago mínimo o suma de cuotas, tasa = la de compras). Banderas: compras < $500 mil a ≥ 12 cuotas, intereses de mora > 0, refinanciaciones.

---

## Bancolombia · Cuenta de ahorros

Archivo: `<número de cuenta>_<MES><AÑO>.pdf`. Trimestral (3 meses). ~8 páginas.

Formato de números: **`4,544,288.74`** (coma de miles, punto decimal) — distinto a la tarjeta.

**Resumen:** `SALDO ANTERIOR`, `TOTAL ABONOS`, `TOTAL CARGOS`, `SALDO ACTUAL`, `SALDO PROMEDIO`, cada uno con `$` y el monto en líneas separadas.

**Movimientos:** PDFKit los saca **por columnas**, no por filas: primero todas las descripciones juntas (`1/07 COMPRA EN … 1/07 IMPTO GOBIERNO 4X1000 2/07 PAGO AUTOM TC VISA …`) y luego los valores (`-17,109.00 4,525,777.77`). Hay que leer por posición en la página (`PDFSelection` / bounds de cada línea) o emparejar en orden la lista de descripciones con la de valores.

Descripciones frecuentes: `COMPRA EN <comercio>`, `COMPRA INTL <comercio>`, `PAGO QR <comercio>`, `TRANSF A <persona>`, `TRANSFERENCIA DESDE NEQUI`, `PAGO AUTOM TC VISA` (pago de la tarjeta: no es gasto nuevo), `IMPTO GOBIERNO 4X1000`, `ABONO INTERESES AHORROS`.

**Qué saca Kuki:** gastos e ingresos (sin duplicar SMS/Apple Pay), saldo real antes de cada ingreso grande (bandera "saldo en cero antes del pago"), transferencias a personas (posibles favores financieros), pagos de tarjeta (no se cuentan como gasto).

---

## Pendiente
- Davivienda: tarjeta y cuenta de ahorros.
- Bancolombia: un segundo mes de cada uno para confirmar que el formato no cambia.
- Extracto de un crédito (libre inversión, vehículo).
