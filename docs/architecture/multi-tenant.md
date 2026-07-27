# Arquitectura Multi-tenant

## Principio de Diseño

Este sistema utiliza un modelo **single-database, shared-schema** donde todos los tenants comparten las mismas tablas de PostgreSQL. El aislamiento de datos no depende del código de la aplicación — está garantizado a nivel de base de datos mediante **Row Level Security (RLS)**.

> Si un desarrollador olvida un `WHERE tenant_id = X` en una query, la base de datos igual filtra correctamente. Es imposible acceder a datos de otro tenant.

---

## Flujo Completo

```
┌─────────────┐     ┌──────────────────┐     ┌─────────────────────┐
│   Usuario    │────▶│  Supabase Auth   │────▶│ custom_access_token  │
│  hace login  │     │  (email + pass)  │     │ _hook (PostgreSQL)   │
└─────────────┘     └──────────────────┘     └──────────┬──────────┘
                                                         │
                                              Busca en tenant_users
                                              el tenant_id del user
                                                         │
                                                         ▼
                                              ┌─────────────────────┐
                                              │  JWT con tenant_id   │
                                              │  en los claims       │
                                              └──────────┬──────────┘
                                                         │
                    ┌────────────────────────────────────┘
                    │
                    ▼
┌──────────────────────────────────────────────────────────────────┐
│  Toda query a PostgreSQL pasa por RLS:                           │
│  USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)         │
│                                                                  │
│  SELECT * FROM products;                                         │
│  → Internamente: SELECT * FROM products WHERE tenant_id = 'abc'; │
└──────────────────────────────────────────────────────────────────┘
```

---

## Componentes Clave

### 1. Tabla `tenant_users` (Tabla Puente)

Relaciona usuarios de `auth.users` con tenants. Un usuario pertenece a un tenant con un rol específico.

```sql
CREATE TABLE public.tenant_users (
  id         uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    uuid NOT NULL REFERENCES auth.users(id),
  tenant_id  uuid NOT NULL REFERENCES public.tenants(id),
  role       user_role NOT NULL DEFAULT 'member',
  created_at timestamptz DEFAULT now(),
  UNIQUE(user_id, tenant_id)
);
```

### 2. `custom_access_token_hook` (Función PostgreSQL)

Se ejecuta automáticamente en cada login/refresh de token. Busca el `tenant_id` del usuario y lo inyecta como claim en el JWT:

```sql
CREATE OR REPLACE FUNCTION public.custom_access_token_hook(event jsonb)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  claims jsonb;
  tenant_id_value uuid;
BEGIN
  -- Buscar el tenant del usuario
  SELECT tu.tenant_id INTO tenant_id_value
  FROM public.tenant_users tu
  WHERE tu.user_id = (event->>'user_id')::uuid
  LIMIT 1;

  -- Construir claims
  claims := event->'claims';

  IF tenant_id_value IS NOT NULL THEN
    claims := jsonb_set(claims, '{tenant_id}', to_jsonb(tenant_id_value::text));
  ELSE
    claims := jsonb_set(claims, '{tenant_id}', 'null');
  END IF;

  -- Retornar evento con claims modificados
  event := jsonb_set(event, '{claims}', claims);
  RETURN event;
END;
$$;
```

### 3. `resolveTenant()` (Server Guard)

Ubicado en `src/lib/supabase/resolve-tenant.ts`. Se llama en el layout protegido (`src/app/(dashboard)/layout.tsx`):

```typescript
export async function resolveTenant() {
  const supabase = await createClient()
  const { data: { user } } = await supabase.auth.getUser()

  if (!user) redirect('/login')

  // Busca el tenant del usuario
  const { data: tenantUser } = await supabase
    .from('tenant_users')
    .select('tenant_id, tenants(*)')
    .eq('user_id', user.id)
    .single()

  if (!tenantUser) redirect('/onboarding')

  return {
    supabase,
    tenant: tenantUser.tenants,
    user
  }
}
```

---

## ¿Por qué RLS y no filtrado en la aplicación?

| Enfoque | Riesgo | Protección |
|---------|--------|------------|
| `WHERE tenant_id = X` en el código | Un dev olvida el WHERE → leak de datos | 0% — depende de disciplina humana |
| RLS en PostgreSQL | El WHERE está en la DB, siempre se aplica | 100% — la DB rechaza datos de otro tenant |

La seguridad real nunca puede depender de que todos los desarrolladores escriban código perfecto. RLS es un **firewall a nivel de fila** que actúa independientemente de la calidad del código de la aplicación.

---

## Tablas con `tenant_id`

Toda tabla de datos de negocio lleva `tenant_id` como FK a `tenants(id)` con default automático desde el JWT:

```sql
tenant_id uuid NOT NULL DEFAULT ((auth.jwt() ->> 'tenant_id')::uuid)
```

Tablas protegidas:
- `customers`
- `products`
- `orders`
- `order_items`
- `invoices`
- `invoice_items`
- `points_of_sale`

La tabla `tenant_users` se protege con una política diferente basada en `auth.uid()`.