# Modelo de Seguridad: 3 Capas

La seguridad de este sistema opera en capas independientes. Cada capa protege contra un tipo diferente de amenaza, y si una falla, la siguiente actúa como fallback.

---

## Diagrama General

```
                    ┌─────────────────────────────┐
  Browser ────────▶ │  CAPA 1: Edge Middleware     │ ← UX (no es seguridad real)
                    │  src/proxy.ts                │
                    └──────────────┬──────────────┘
                                   │
                    ┌──────────────▼──────────────┐
  Server ─────────▶ │  CAPA 2: resolveTenant()    │ ← Lógica de negocio
                    │  src/lib/supabase/           │
                    │  resolve-tenant.ts           │
                    └──────────────┬──────────────┘
                                   │
                    ┌──────────────▼──────────────┐
  PostgreSQL ─────▶ │  CAPA 3: Row Level Security │ ← SEGURIDAD REAL
                    │  Políticas en cada tabla     │
                    └─────────────────────────────┘
```

---

## Capa 1: Edge Middleware — `src/proxy.ts`

**Tipo:** Protección UX (no es seguridad real)

### Qué hace

1. Crea un cliente Supabase en el Edge
2. Llama a `supabase.auth.getUser()` para refrescar la sesión
3. Si **no hay usuario** y la ruta no es pública → redirige a `/login`
4. Si **hay usuario** e intenta ir a `/login` o `/register` → redirige a `/dashboard`

### Rutas públicas

```typescript
const isPublicRoute = isLoginPage || isRegisterPage || isAuthRoute
```

### Por qué NO es seguridad real

El middleware corre en el Edge (Vercel/Cloudflare). Protege rutas, pero no protege datos. Un atacante podría:
- Hacer requests directos a la API de Supabase sin pasar por el middleware
- Manipular cookies del lado del cliente

**Si esta capa falla:** El usuario ve la UI pero no puede hacer nada porque la Capa 2 y 3 lo bloquean.

---

## Capa 2: Server Guard — `resolveTenant()`

**Tipo:** Lógica de negocio  
**Archivo:** `src/lib/supabase/resolve-tenant.ts`  
**Se llama en:** `src/app/(dashboard)/layout.tsx`

### Qué hace

1. Obtiene el usuario autenticado
2. Busca su `tenant_id` en `tenant_users`
3. Si no tiene tenant → redirige a `/onboarding`
4. Retorna `{ supabase, tenant, user }` para los componentes hijos

### Flujo de decisión

```
¿Hay user? ──NO──▶ redirect('/login')
    │
   YES
    │
¿Tiene tenant? ──NO──▶ redirect('/onboarding')
    │
   YES
    │
Retorna { supabase, tenant, user }
```

### Por qué existe

- Garantiza que todo usuario en el dashboard tenga un tenant asignado
- Provee el contexto (`tenant.name`, `tenant.id`) a toda la UI
- Es el único punto donde se resuelve el tenant — DRY

**Si esta capa falla:** El usuario podría ver el dashboard vacío, pero las queries a la DB retornarían 0 resultados porque RLS sigue activo.

---

## Capa 3: Row Level Security — PostgreSQL

**Tipo:** Seguridad real (kernel de base de datos)

### Patrón de política

Todas las tablas de negocio usan el mismo patrón:

```sql
ALTER TABLE public.{tabla} ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_{tabla}"
ON public.{tabla}
FOR ALL
USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

- `USING` → filtra las operaciones de lectura (SELECT) y las de modificación (UPDATE, DELETE)
- `WITH CHECK` → valida las operaciones de escritura (INSERT, UPDATE)

### Cómo funciona el JWT

El `custom_access_token_hook` (función PostgreSQL) se ejecuta en cada login y refresh de token. Inyecta `tenant_id` en los claims del JWT. Cuando Supabase ejecuta una query, `auth.jwt()` lee ese claim para filtrar.

### Tablas protegidas

| Tabla | RLS Activo | Política |
|-------|:----------:|----------|
| `tenants` | ✅ | Basada en `tenant_users` lookup |
| `tenant_users` | ✅ | Basada en `auth.uid()` |
| `customers` | ✅ | `tenant_id` del JWT |
| `products` | ✅ | `tenant_id` del JWT |
| `orders` | ✅ | `tenant_id` del JWT |
| `order_items` | ✅ | `tenant_id` del JWT |
| `invoices` | ✅ | `tenant_id` del JWT |
| `invoice_items` | ✅ | `tenant_id` del JWT |
| `points_of_sale` | ✅ | `tenant_id` del JWT |

**Si esta capa falla:** No puede fallar sin acceso de superadmin a la DB. RLS se aplica a nivel de kernel de PostgreSQL.

---

## Escenarios de Ataque

| Escenario | Capa 1 | Capa 2 | Capa 3 | Resultado |
|-----------|:------:|:------:|:------:|-----------|
| Usuario sin sesión accede a `/dashboard` | 🛡️ Redirige a login | — | — | Bloqueado |
| Usuario autenticado sin tenant | ✅ Pasa | 🛡️ Redirige a onboarding | — | Bloqueado |
| Dev olvida `WHERE tenant_id` en una query | ✅ Pasa | ✅ Pasa | 🛡️ RLS filtra automáticamente | Seguro |
| Atacante envía request directo a Supabase API | ❌ Bypass | ❌ Bypass | 🛡️ JWT no tiene tenant de otro user | Seguro |
| Atacante modifica JWT | ❌ Bypass | ❌ Bypass | 🛡️ Supabase verifica firma del JWT | Seguro |