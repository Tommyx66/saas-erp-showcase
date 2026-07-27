# Schema de Base de Datos

Documentación actualizada según el `database.ts` real generado por Supabase (Postgrest 14.5).

---

## Diagrama de Relaciones

```
auth.users
    │
    └──▶ tenant_users (user_id FK)
              │
              └──▶ tenants (tenant_id FK)
                      │
         ┌────────────┼────────────┬──────────────┬─────────────────┬────────────────────────┐
         ▼            ▼            ▼              ▼                 ▼                        ▼
    customers     products     orders        invoices        points_of_sale      tenant_arca_credentials
         │            │          │  │            │  │
         │            │          │  └──▶ order_items │
         │            │          │                  └──▶ invoice_items
         │            └──────────┘
         └─────────────────┘

tenants ──▶ (view) tenants_admin   [usada por el panel Superadmin]
```

---

## Enums

### `afip_condition_type`
`'Consumidor Final' | 'Monotributo' | 'Responsable Inscripto' | 'Exento'`

### `order_status`
`'draft' | 'pending' | 'completed' | 'cancelled'`

### `user_role`
`'owner' | 'admin' | 'member'`

### `invoice_type`
`'A' | 'B' | 'C' | 'NC_A' | 'NC_B' | 'NC_C' | 'X'`

> Cambió respecto a la versión inicial: antes eran strings largos (`"Factura A"`, `"Nota Crédito A"`); ahora son códigos cortos.

### `invoice_status`
`'draft' | 'issued' | 'cancelled' | 'rejected'`

---

## Tablas

### `tenants`

| Columna | Tipo | Notas |
|---|---|---|
| `id` | `uuid` | PK |
| `name` | `text` | NOT NULL |
| `slug` | `text` | NOT NULL |
| `cuit` | `text` | — |
| `legal_name` | `text` | — |
| `afip_condition` | `afip_condition_type` | — |
| `address` | `text` | — |
| `iibb` | `text` | — |
| `start_date` | `text` | — |
| `logo_url` | `text` | — |
| `clae_code` | `text` | Código de Actividad AFIP (WSFE lo requiere) |
| `iva_condition_legacy` | `text` | Campo legacy, revisar si sigue en uso |
| `is_active` | `boolean` | Usado por Superadmin para suspender cuentas |
| `sender_email` | `text` | Email "from" al enviar facturas por Resend |
| `sender_name` | `text` | Nombre "from" al enviar facturas por Resend |
| `created_at` / `updated_at` | `timestamptz` | — |

### `tenant_users`
Tabla puente. `user_id`, `tenant_id`, `role` (`user_role`), `created_at`.

### `customers`
`id`, `tenant_id`, `name`, `email`, `phone`, `cuit`, `dni`, `afip_condition`, `address`, `is_active`, `created_at`, `updated_at`.

### `products`
`id`, `tenant_id`, `name`, `code` (autogenerado), `price`, `cost`, `stock`, `iva_rate`, `description`, `is_active`, `created_at`, `updated_at`.

### `orders`
`id`, `tenant_id`, `customer_id`, `user_id`, `status` (`order_status`), `total_amount`, `notes`, `idempotency_key`, `created_at`, `updated_at`.

> `idempotency_key` es nuevo — protege contra doble-submit en el POS.

### `order_items`
`id`, `tenant_id`, `order_id`, `product_id`, `quantity`, `unit_price`.

### `points_of_sale`
`id`, `tenant_id`, `number`, `description`, `is_active`, `created_at`.

### `invoices` — reescrita respecto al diseño original

| Columna | Tipo | Notas |
|---|---|---|
| `id` | `uuid` | PK |
| `tenant_id` | `uuid` | FK |
| `customer_id` | `uuid \| null` | Nullable — factura a Consumidor Final sin cliente cargado |
| `order_id` | `uuid \| null` | — |
| `user_id` | `uuid \| null` | — |
| `point_of_sale_id` | `uuid` | FK, NOT NULL |
| `type` | `invoice_type` | Antes se llamaba `invoice_type` |
| `invoice_number` | `number \| null` | Número asignado por AFIP |
| `status` | `invoice_status \| null` | — |
| `cae` | `text \| null` | — |
| `cae_vto` | `text \| null` | Antes `cae_expiration` |
| `afip_response` | `Json \| null` | XML/JSON crudo de la respuesta AFIP |
| `subtotal` | `number` | — |
| `tax` | `number` | Antes `tax_amount` |
| `total` | `number` | Antes `total_amount` |
| `concept` | `number` | Concepto AFIP: 1=Productos, 2=Servicios, 3=Ambos |
| `customer_type` | `text \| null` | `"registered"` o `"final_consumer"` |
| `related_invoice_id` | `uuid \| null` | Self-FK — vincula una Nota de Crédito con su factura original |
| `service_period_from` / `service_period_to` | `text \| null` | Requerido si `concept` ≠ 1 |
| `payment_due_date` | `text \| null` | — |
| `payment_method` | `text \| null` | — |
| `issue_date` / `issued_at` | `text \| null` | — |
| `pdf_url` | `text \| null` | — |
| `logo_url`, `tenant_name`, `tenant_legal_name` | `text \| null` | Snapshot del tenant al momento de emitir (para que la factura no cambie si el tenant edita su perfil después) |
| `notes` | `text \| null` | — |

### `invoice_items`
`id`, `invoice_id`, `tenant_id`, `product_id`, `description`, `quantity`, `unit_price`, `iva_rate`, `iva_amount`, `subtotal`.

### `tenant_arca_credentials` — tabla nueva

No existía en el diseño original. Reemplaza el concepto de "una clave de encriptación genérica" por credenciales ARCA completas y cacheadas **por tenant**:

| Columna | Tipo | Notas |
|---|---|---|
| `id` | `uuid` | PK |
| `tenant_id` | `uuid` | FK, `isOneToOne: true` — un tenant tiene una fila activa por entorno (test/prod) |
| `cuit` | `text` | NOT NULL |
| `certificate_crt` | `text` | Certificado X.509 en PEM, texto plano |
| `certificate_key` | `text` | Clave privada — **encriptada** con AES-256-GCM (ver `ARCA_INTEGRATION.md`) |
| `production` | `boolean` | `true` = ambiente productivo, `false` = homologación |
| `active` | `boolean` | Soft toggle |
| `wsaa_token` / `wsaa_sign` | `text \| null` | Cache del ticket de acceso WSAA |
| `wsaa_expires_at` | `timestamptz \| null` | Vencimiento del ticket cacheado |
| `created_at` / `updated_at` | `timestamptz` | — |

---

## Vista `tenants_admin`

Nueva. Usada por el panel Superadmin:
`id`, `name`, `slug`, `cuit`, `is_active`, `owner_email`, `user_count`, `created_at`.

---

## Funciones RPC

Ver [`rpc-functions.md`](./rpc-functions.md) — cambiaron respecto al diseño original.