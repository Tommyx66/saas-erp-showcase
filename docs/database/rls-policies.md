# Políticas de Row Level Security (RLS)

Todas las tablas del sistema tienen RLS habilitado. Este documento lista cada política aplicada.

---

## Patrón Estándar

Toda tabla de negocio con columna `tenant_id` usa este patrón:

```sql
ALTER TABLE public.{tabla} ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_{tabla}"
ON public.{tabla}
FOR ALL
USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

- **`USING`**: Filtra SELECT, UPDATE y DELETE — solo ven filas de su tenant
- **`WITH CHECK`**: Filtra INSERT y UPDATE — solo pueden escribir en su tenant

---

## Prerequisito: `custom_access_token_hook`

Para que `auth.jwt() ->> 'tenant_id'` funcione, el JWT debe contener el claim `tenant_id`. Esto se logra con la función `custom_access_token_hook` que se ejecuta en cada login/refresh. Ver [rpc-functions.md](./rpc-functions.md).

---

## Políticas por Tabla

### `customers`

```sql
ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_customers"
ON public.customers
FOR ALL
USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

### `products`

```sql
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_products"
ON public.products
FOR ALL
USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

### `orders`

```sql
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_orders"
ON public.orders
FOR ALL
USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

### `order_items`

```sql
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_order_items"
ON public.order_items
FOR ALL
USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

### `invoices`

```sql
ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_invoices"
ON public.invoices
FOR ALL
USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

### `invoice_items`

```sql
ALTER TABLE public.invoice_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_invoice_items"
ON public.invoice_items
FOR ALL
USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

### `points_of_sale`

```sql
ALTER TABLE public.points_of_sale ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_points_of_sale"
ON public.points_of_sale
FOR ALL
USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

### `tenant_users` (patrón diferente)

Esta tabla NO filtra por `tenant_id` del JWT, porque es la tabla que **define** la relación usuario↔tenant. Filtra por `auth.uid()`:

```sql
ALTER TABLE public.tenant_users ENABLE ROW LEVEL SECURITY;

CREATE POLICY "users_see_own_memberships"
ON public.tenant_users
FOR ALL
USING (user_id = auth.uid())
WITH CHECK (user_id = auth.uid());
```

### `tenants` (patrón diferente)

Los tenants son visibles si el usuario tiene una membresía en `tenant_users`:

```sql
ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;

CREATE POLICY "users_see_own_tenants"
ON public.tenants
FOR ALL
USING (id IN (SELECT tenant_id FROM public.tenant_users WHERE user_id = auth.uid()))
WITH CHECK (id IN (SELECT tenant_id FROM public.tenant_users WHERE user_id = auth.uid()));
```

---

## Verificación

Para confirmar que todas las tablas tienen RLS activo:

```sql
SELECT tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY tablename;
```

Todas deben mostrar `rowsecurity = true`.