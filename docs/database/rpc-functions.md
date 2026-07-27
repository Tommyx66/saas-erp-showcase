# Funciones RPC (PostgreSQL)

> Actualizado según las funciones que aparecen tipadas en `database.ts`. El código SQL de las nuevas (`decrement_product_stock`, `get_next_invoice_number`) no está en este documento porque no fue provisto — solo su firma. Si querés que quede completo, pasame el SQL de esas dos funciones.

---

## 1. `create_tenant_with_user`

Sin cambios respecto al diseño original.

```typescript
Args: {
  p_name: string;
  p_slug: string;
}
Returns: string; // uuid del tenant creado
```

Se usa en el onboarding para crear el tenant y asignar al usuario como `owner` en una transacción atómica.

---

## 2. `create_complete_order`

**Cambió: ahora tiene dos firmas (overload).**

```typescript
// Firma 1
Args: {
  p_items: Json;
  p_tenant_id: string;
}
Returns: string;

// Firma 2 (agrega el usuario explícito)
Args: {
  p_items: Json;
  p_tenant_id: string;
  p_user_id: string;
}
Returns: string;
```

El flujo conceptual (insertar orden + items + descontar stock, atómico) se mantiene, pero en la práctica el POS actual (`invoices/server/actions.ts`) ya no pasa por esta función para el flujo de venta — usa `createInvoice()` directamente, que llama a `decrement_product_stock` ítem por ítem en lugar de una función "todo en uno". Revisar si `create_complete_order` sigue en uso en algún flujo o quedó legacy.

---

## 3. `custom_access_token_hook`

Sin cambios. Se ejecuta en cada login/refresh e inyecta `tenant_id` en los claims del JWT.

```typescript
Args: {
  event: Json;
}
Returns: Json;
```

---

## 4. `decrement_product_stock` — nueva

```typescript
Args: { p_product_id: string; p_quantity: number; p_tenant_id: string }
Returns: void
```

Se llama desde `createInvoice()` (features/invoices/server/actions.ts) una vez por cada ítem no-gratuito del carrito, después de emitir el comprobante ante AFIP y guardar la factura. Reemplaza el descuento de stock que antes vivía dentro de `create_complete_order`.

---

## 5. `get_next_invoice_number` — nueva

```typescript
Args: {
  p_pos_id: string;
  p_tenant_id: string;
  p_type: string;
}
Returns: number;
```

Nota: en el código de `invoices/server/actions.ts` que revisamos, el número de comprobante se obtiene en realidad desde `wsfe.ts` → `getLastVoucher()` (que consulta `FECompUltimoAutorizado` directo a AFIP) + 1, no desde esta RPC. Falta confirmar en qué flujo se usa `get_next_invoice_number` — podría ser para los borradores manuales (`createInvoiceDraft`) o quedó de una versión anterior.
