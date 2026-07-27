# Módulo: Invoicing (Facturación Electrónica)

**Estado:** ✅ Construido y en uso — el doc anterior lo marcaba como "🔜 próxima fase", eso quedó desactualizado.

**Ubicación:** `src/features/invoices/`
**Server Actions:** `src/features/invoices/server/actions.ts`
**Integración AFIP:** `src/lib/arca/wsfe.ts`, `src/lib/arca/wsaa.ts` (ver [`ARCA_INTEGRATION.md`](../ARCA_INTEGRATION.md))

---

## Server Actions (`features/invoices/server/actions.ts`)

### `createInvoice(cartData)` — emisión desde el POS
Flujo principal de venta. Recibe el carrito completo (items, cliente, punto de venta, descuento, método de pago, concepto AFIP) y:

1. Valida que si `concept !== 1` (servicios/ambos), venga el período de servicio (`service_period_from/to`).
2. **Prorratea el descuento al centavo exacto** sobre cada ítem individualmente (evita errores de redondeo que AFIP rechaza — errores 10023 y 10061).
3. Formatea fechas a `AAAAMMDD` para AFIP (evita error 10049).
4. Valida stock disponible de cada producto no-gratuito antes de facturar.
5. Resuelve el punto de venta (usa el pasado explícito o el primero activo).
6. Determina el tipo de comprobante según la condición AFIP del cliente: Responsable Inscripto → A, Monotributo → C, resto → B.
7. Agrupa los ítems por alícuota de IVA (`buildIvaArray`) para el request a AFIP.
8. Llama a `wsfeCreateInvoice()` (AFIP real).
9. Persiste la factura en `invoices` con snapshot del tenant (`tenant_name`, `tenant_legal_name`, `logo_url`) — así la factura no cambia si el tenant edita su perfil después.
10. Inserta los `invoice_items`.
11. Descuenta stock ítem por ítem vía RPC `decrement_product_stock`.
12. Revalida los tags `invoices`, `dashboard-stats`, `products`.

### `createInvoiceDraft(input)` — borrador manual
Crea una factura en estado `draft` sin llamar a AFIP todavía (para el flujo manual, no desde el POS).

### `issueInvoice(invoiceId)` — emitir un borrador
Toma un borrador existente, arma el request WSFE con los datos ya guardados, llama a AFIP real, y actualiza la factura a `status: 'issued'` con el CAE obtenido.

> Este es el flujo real de autorización. `authorize.ts` (con CAE simulado por `Math.random()`) parece código legacy previo a esta integración — ver nota en `ARCA_INTEGRATION.md`.

### `cancelInvoice(invoiceId)`
Anula un borrador (`status: 'cancelled'`). No permite anular una factura ya `issued` — para eso hay que emitir una Nota de Crédito.

### `createCreditNote({ invoiceId, reason })`
1. Solo permite NC sobre facturas `issued`.
2. Mapea el tipo original a su NC correspondiente (`A→NC_A`, `B→NC_B`, `C→NC_C`).
3. Llama a WSFE pasando `cbtesAsoc` (vincula la NC con el comprobante original — evita error AFIP 10197).
4. Guarda la NC con montos **negativos** (`subtotal`, `tax`, `total`, y cada `invoice_item`), y `related_invoice_id` apuntando a la factura original.

### Queries: `getInvoices({ page, pageSize })` y `getInvoiceById(invoiceId)`
Listado paginado con joins a `points_of_sale` y `customers`; detalle completo con `invoice_items` incluidos.

---

## Validación de Totales (`validateTotals`)

Antes de aceptar los importes que manda el cliente (frontend), el server recalcula subtotal, IVA y total a partir de los ítems y compara contra lo recibido con una tolerancia de `$1.50` (por redondeos decimales). Si no coincide, rechaza la operación — evita que un cliente manipulado envíe totales falsos.

---

## Notas de Crédito — reglas de negocio

- Solo se puede emitir NC sobre una factura `issued` (no sobre `draft` ni `cancelled`).
- El tipo de comprobante debe tener contraparte de NC (A, B, C) — no se puede hacer NC de tipo `X`.
- AFIP requiere que la NC declare explícitamente qué comprobante anula (`CbtesAsoc`), si no, la rechaza.

---

## UI: `InvoiceDetail.tsx`

Vista de detalle de una factura. Según el estado (`draft` / `issued` / `cancelled`) muestra distintas acciones:

- **`draft`**: botones "Emitir factura" (→ `issueInvoice`) y "Anular borrador" (→ `cancelInvoice`).
- **`issued`**: botón "Imprimir / PDF" (→ `printInvoice`, ver más abajo) y, si el tipo es A/B/C (no NC), botón "Nota de Crédito" que abre `CreditNoteModal`.
- Si la factura es una NC (`related_invoice_id` presente), muestra un link a la factura original.
- Muestra período de servicio solo si `concept !== 1`.

## UI: `NewInvoiceForm.tsx`

Formulario manual de facturación (alternativa a facturar desde el POS):
- Busca clientes y productos con debounce de 200ms directo contra Supabase desde el cliente (`ilike` sobre `name`).
- El tipo de factura se calcula en vivo según la condición AFIP del cliente seleccionado (mismo mapeo que en el server: RI→A, Monotributo→C, resto→B) — es solo para mostrarlo en la UI; el server vuelve a decidirlo de forma independiente en `createInvoice()`.
- Al confirmar, llama a la **misma** `createInvoice()` del server action (no hay una action separada para "manual" — la única diferencia con el POS es que acá arma el `cartData` a mano en vez de leerlo de `usePosStore`).
- Si `concept !== 1`, exige fechas de período de servicio antes de dejar submitear.

## Envío por Email — `email-actions.ts` → `sendInvoiceEmailAction(invoiceId)`

1. Requiere que el cliente de la factura tenga `email` cargado — si no, error explícito.
2. Arma un HTML de email inline (tabla de ítems + total + CAE/vencimiento) y lo manda vía **Resend** (`POST https://api.resend.com/emails`).
3. El remitente (`from`) se decide según `RESEND_DOMAIN`: si es el default de pruebas (`resend.dev`), usa `onboarding@resend.dev`; si hay un dominio propio configurado, usa `facturas@{dominio}`.
4. Requiere `RESEND_API_KEY` en variables de entorno.

## "PDF" de Factura — `utils/downloadPdf.ts` + `utils/printInvoice.ts`

> **Importante:** no genera un PDF real con una librería (no hay `pdf-lib`, `puppeteer`, etc. en este flujo). `downloadInvoicePdf()` arma el HTML de la factura (`buildInvoiceHTML`, en `printInvoice.ts` — no revisado en detalle) y abre una **ventana nueva del navegador** con `window.print()` disparado automáticamente tras 500ms (para dar tiempo a que cargue el QR). El nombre `Factura-{tipo}-{pos}-{numero}.pdf` es solo el `document.title` sugerido — el archivo final depende de que el usuario elija "Guardar como PDF" en el diálogo de impresión de su navegador, no es una descarga directa garantizada.

## UI: `InvoiceList.tsx`

Listado con filtro client-side por búsqueda (nombre de cliente, número o CAE), estado y tipo. Cada fila tiene un `PrintButton` embebido que:
- Si la factura no tiene `cae`, muestra los íconos de imprimir/descargar deshabilitados (opacidad 25%, sin acción).
- Si tiene `cae`, al click hace un **fetch propio a Supabase desde el cliente** (no reusa `getInvoiceById` del server) para traer la factura completa + tenant, arma el objeto `IssuedInvoiceResult` y llama a `printInvoice()` o `downloadInvoicePdf()`.
- Nota: en este fetch client-side, `docTipo`, `docNro` y `tipoCbte` quedan **hardcodeados** a `99`, `0`, `6` respectivamente (no se recalculan según el cliente real) — esto es distinto de como se arma el mismo objeto en `InvoiceDetail.tsx`, donde sí se recalculan. Es una inconsistencia menor: el QR impreso desde la lista podría no reflejar el tipo de documento real del receptor si no es Consumidor Final.

## UI: `CreditNoteModal.tsx`

Modal simple (Framer Motion + `createPortal`) que pide un motivo obligatorio y llama a `createCreditNote()`. Al confirmar, redirige a la nueva NC creada.

## El HTML real de la factura — `utils/printInvoice.ts`

### `buildAfipQrUrl(invoice)`
Arma el payload JSON reglamentario de AFIP (RG 4291): `ver`, `fecha`, `cuit`, `ptoVta`, `tipoCmp`, `nroCmp`, `importe`, `moneda`, `ctz`, `tipoDocRec`, `nroDocRec`, `tipoCodAut: "E"`, `codAut` (el CAE). Lo codifica en Base64 y arma la URL `https://www.afip.gob.ar/fe/qr/?p={base64}`.

### `buildInvoiceHTML(invoice, logoBase64)`
Genera el HTML completo imprimible: header con logo/nombre/CUIT del tenant, badge grande con el tipo de comprobante, metadata (número, cliente, período de servicio si aplica), tabla de ítems, totales, y el bloque de CAE + QR.

- El **QR se renderiza como imagen** vía un servicio externo (`api.qrserver.com`), no generado localmente — depende de que ese servicio esté disponible al momento de imprimir.
- El logo se resuelve por separado: `printInvoice()` hace `fetch()` de la URL pública del logo (`tenants.logo_url`) y lo convierte a Base64 con `FileReader` antes de inyectarlo en el HTML — necesario para que el logo aparezca al imprimir sin depender de que el navegador cargue una URL externa en el momento exacto de imprimir.

### `printInvoice(invoice)` — el flujo real de impresión
1. Descarga y convierte el logo a Base64 (si existe).
2. Arma el HTML completo con `buildInvoiceHTML`.
3. Crea un **`<iframe>` oculto** (no una ventana nueva, a diferencia de `downloadInvoicePdf` en `downloadPdf.ts`), le escribe el HTML, espera 500ms.
4. Cambia `document.title` temporalmente al nombre del archivo deseado (ej. `Factura_B_0001-00000123`) — trick para que el diálogo "Guardar como PDF" del navegador sugiera ese nombre — dispara `iframe.contentWindow.print()`, y restaura el título original inmediatamente después.
5. Remueve el iframe 2 segundos después.

> Nota: hay **dos** mecanismos de impresión/descarga ligeramente distintos conviviendo — `printInvoice.ts` (iframe oculto, con manipulación de `document.title`) y `downloadPdf.ts` (ventana nueva vía `window.open`). Ambos terminan dependiendo de que el usuario elija "Guardar como PDF" en el diálogo nativo del navegador; ninguno genera un PDF real en el servidor. `pdf_url` (columna de `invoices`) no se ve usada en ningún flujo revisado hasta ahora — probablemente quedó de un diseño anterior que sí subía el PDF a storage.