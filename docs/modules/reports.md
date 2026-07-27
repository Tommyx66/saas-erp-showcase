# Módulo: Reports

**Estado:** ✅ Construido — no existía documentación previa.

**Ubicación:** `src/features/reports/`
**Componente principal:** `components/ReportsClient.tsx` (Client Component, recibe los datos ya calculados desde el Server Component de la página)

---

## Qué muestra

Todo se calcula client-side con `useMemo` a partir de dos arrays que le pasan como props: `invoices` y `topCustomers` (ya vienen de una query del servidor — este componente no hace fetch propio).

### KPIs (4 tarjetas)
- **Facturado (12m):** suma de `total` de todas las facturas, restando las Notas de Crédito (`type` que empieza con `NC_`).
- **Promedio mensual:** `totalYTD / cantidad de meses con datos`.
- **IVA cobrado:** suma de `tax`, mismo tratamiento de signo para NC.
- **Clientes únicos:** cantidad de clientes distintos en `topCustomers`.

### Gráfico de facturación mensual
Barras por mes (`YYYY-MM` agrupado), altura proporcional al máximo del período. Las Notas de Crédito **restan** del total del mes en el que aparecen (no se re-imputan al mes de la factura original).

### Top clientes
Ranking de los 8 clientes con mayor facturación acumulada (usa `Math.abs()` — no distingue si el monto viene de facturas o NC canceladas, así que un cliente con muchas NC podría no bajar tanto como debería en este ranking).

### Distribución por tipo de comprobante
Cuenta cuántas facturas hay de cada `type` (A/B/C), **excluyendo notas de crédito** del conteo, y muestra el porcentaje sobre el total de facturas no-NC.

---

## Detalle a tener en cuenta

- El manejo de signos para NC es manual en cada bloque (`isNC = inv.type?.startsWith('NC_')`) — si en el futuro se agrega un nuevo prefijo de tipo de comprobante, hay que actualizar esta lógica en los 3 lugares donde aparece (mensual, top clientes usa `Math.abs` sin filtrar NC, distribución por tipo).
- No hay filtro de rango de fechas visible en este componente — asume que `invoices` ya viene acotado a "últimos 12 meses" desde donde se llama (la página server-side que lo consume no fue provista, así que no puedo confirmar el rango exacto).

## Página server-side — `app/(dashboard)/reports/page.tsx` (confirmado)

- **Rango de fechas confirmado**: últimos 12 meses exactos (`since.setMonth(since.getMonth() - 11); since.setDate(1)` — desde el día 1 del mes de hace 11 meses hasta hoy).
- Ambas queries (`invoices` para el gráfico mensual, `topCustomers` para el ranking) filtran **solo `status: 'issued'`** — los borradores y anulados no entran en ningún reporte.
- `topCustomers` trae hasta 100 facturas ordenadas por `total` descendente y excluye explícitamente las que no tienen `customer_id` (ventas a Consumidor Final sin cliente cargado no aparecen en el ranking de top clientes, aunque sí se cuentan en los KPIs generales de facturación).
- No hay selector de rango en la UI — el período de 12 meses está hardcodeado en el Server Component, no es configurable desde el frontend.