# Módulo: POS (Terminal de Ventas)

**Estado:** ✅ Construido — no existía documentación previa para este módulo.

**Ubicación:** `src/features/pos/`
**Store:** `src/features/pos/store/usePosStore.tsx` (Zustand)
**Componentes:** `CartItem`, `CartList`, `CartSummary`, `CustomerSelector`, `DiscountInput`, `FreeItemModal`, `InvoiceSuccessModal`, `POSSelector`, `POSTerminal`, `ProductGrid`, `ProductSearch`

---

## Store `usePosStore` — estado

| Campo | Qué es |
|---|---|
| `tenantId` | Tenant activo — al cambiar, resetea todo el carrito (protección multi-tenant en memoria) |
| `cart` | Array de `CartItem` (producto o ítem libre) |
| `products` | Catálogo cacheado en el store para descuento de stock en vivo sin refetch |
| `selectedCustomer` | Cliente elegido para la factura (o `null` = Consumidor Final) |
| `selectedPosId` | Punto de venta AFIP elegido |
| `discount` | `{ type: 'percentage' \| 'fixed', value }` o `null` |
| `paymentMethod` | `efectivo \| debito \| credito \| transferencia` (enum `PaymentMethod`) |
| `concept` | 1 = Productos, 2 = Servicios, 3 = Ambos (AFIP) |
| `servicePeriodFrom/To`, `paymentDueDate` | Requeridos por AFIP cuando `concept !== 1` |

## Reglas de negocio del carrito

- **Stock en vivo:** `addItem` y `updateQuantity` chequean contra `products` (no contra el snapshot original del `CartItem`) — si otra venta consumió stock mientras el carrito estaba abierto, no deja agregar de más.
- **Ítems libres:** `addFreeItem` permite cargar un concepto sin producto asociado (servicio, ajuste manual), con IVA configurable.
- **Reset por tenant:** si `setTenant()` detecta que el `tenantId` cambió (no que se seteó por primera vez), limpia todo el carrito — evita que sobrevivan ítems de un tenant a otro en la misma sesión de superadmin/multi-cuenta.
- **`getCartJson()`** arma exactamente el payload que espera `createInvoice()` del módulo de invoicing — es el punto de conexión entre el store de UI y el server action que llama a AFIP.

## Cálculos derivados (getters)

- `getSubtotal()` — suma de `subtotal` de cada ítem.
- `getTotalIvaAmount()` — suma de `subtotal * (ivaRate / 100)` por ítem.
- `getDiscountAmount()` — porcentual o fijo, con `Math.min` para que un descuento fijo nunca supere el subtotal.
- `getTotal()` — `subtotal + iva - descuento`.

> Nota: este cálculo del lado del cliente es solo para mostrar en pantalla. El server (`invoices/server/actions.ts` → `validateTotals`) recalcula todo de forma independiente antes de aceptar la venta — el store no es la fuente de verdad para lo que se factura.

---

## Página — `app/(dashboard)/pos/page.tsx` (confirmado)

- **Control de acceso por rol a nivel de página**: si `role === 'member'`, muestra un mensaje de "sin permiso" y no renderiza la terminal — a diferencia de otros módulos donde el permiso se controla en los botones de acción, acá se corta antes de mostrar la UI completa.
- Resuelve el primer punto de venta activo del tenant (`is_active: true`, ordenado por `number`) y lo pasa como `defaultPosId` — si no hay ninguno configurado, muestra un mensaje pidiendo crear uno desde Ajustes en vez de la terminal.
- Consulta `getArcaConnectionStatus(tenant.id)` (ver `ARCA_INTEGRATION.md`) y le pasa el resultado a `POSTerminal` como prop `arcaStatus` — la terminal sabe si ARCA está conectado antes de intentar facturar.

## Pendiente de documentar
Falta la doc de `POSTerminal.tsx` en sí (atajos de teclado, cómo usa `arcaStatus` para bloquear o advertir) y `POSSelector.tsx`. Si querés que quede completo, pasame esos archivos.