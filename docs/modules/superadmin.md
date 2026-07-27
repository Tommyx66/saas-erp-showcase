# Módulo: Superadmin

**Estado:** ✅ Construido (parcial) — no existía documentación previa. Solo tengo `actions.ts`; falta `login/actions.ts` (el login del superadmin en sí) y la página `tenants/page.tsx`.

**Ubicación:** `src/app/superadmin/`
**Server Actions:** `src/features/superadmin/actions.ts`

---

## Autenticación — modelo distinto al resto del sistema

El resto del sistema usa Supabase Auth + RLS con `tenant_id` en el JWT. El superadmin **no** — usa una cookie simple:

```typescript
async function assertSuperAdmin() {
  const cookieStore = await cookies()
  const saSession = cookieStore.get('sa_session')
  if (!saSession || saSession.value !== '1') throw new Error('No autorizado')
  return createServiceClient()
}
```

- Chequea que exista una cookie `sa_session` con valor exacto `'1'`.
- Si pasa, devuelve un **Service Client** de Supabase (bypassea RLS por completo — acceso total a todas las tablas de todos los tenants).

> Esto es un modelo de autenticación bastante más simple/liviano que el del resto de la app. Vale la pena confirmar cómo se **setea** esa cookie (`sa_session=1`) — probablemente en `src/app/superadmin/login/actions.ts`, que no fue provisto todavía — y si hay expiración configurada o algún otro control además del valor `'1'`.

## `toggleTenantActive(tenantId, currentValue)`

Única acción documentada por ahora. Invierte `tenants.is_active` para el tenant dado, usando el Service Client (sin filtrar por RLS, como corresponde a un panel global). Revalida `/superadmin/tenants`.

Esto es lo que le permite al superadmin **suspender una cuenta** — cuando `is_active = false`, en algún punto del flujo de la app normal (`/suspended/page.tsx`, no provisto) el tenant debería quedar bloqueado.

## Cómo se setea la cookie — `superadmin/login/actions.ts` → `superAdminLogin()`

El acceso a `/superadmin` requiere **tres factores combinados**, no solo la cookie:

1. Un código secreto de un solo campo extra en el form (`code`), comparado contra `process.env.SUPERADMIN_CODE`. Si no coincide, corta ahí — ni siquiera intenta el login de Supabase.
2. Login normal contra Supabase Auth (`signInWithPassword`) con email/password.
3. Verifica que el usuario autenticado tenga `app_metadata.is_superadmin === true` — si no, hace `signOut()` inmediatamente y devuelve el mismo error genérico "Credenciales inválidas" (no distingue si falló el código, la contraseña, o el flag de superadmin — evita dar pistas).

Solo si los tres pasan, setea la cookie:

```typescript
cookieStore.set('sa_session', '1', {
  httpOnly: true,
  secure: process.env.NODE_ENV === 'production',
  sameSite: 'strict',
  maxAge: 60 * 60 * 8,   // 8 horas
  path: '/superadmin',    // solo se envía en rutas /superadmin
})
```

`httpOnly` + `sameSite: 'strict'` + `path` acotado mitigan bastante el riesgo de que este mecanismo más simple (comparado con RLS) sea explotable — no es tan liviano como parecía en un primer vistazo del `assertSuperAdmin()` de `features/superadmin/actions.ts`.

### `superAdminLogout()`
Cierra sesión de Supabase y borra la cookie `sa_session`, luego redirige a `/superadmin/login`.

---

## `SUPERADMIN_CODE` — agregar a variables de entorno
Faltaba en `local-setup.md`. Es un secreto adicional (no vinculado a ningún usuario) que actúa como segundo factor antes incluso de probar el login. Agregarlo al `.env.local`.

---

## Página `/suspended` — qué ve un tenant suspendido

`src/app/suspended/page.tsx`: pantalla de bloqueo con mensaje "Cuenta Suspendida" y un único botón "Cerrar Sesión" (`form action={logout}` del módulo de auth). No ofrece ninguna otra acción ni contacto — el texto solo dice "Contactá al administrador del sistema". Se llega acá presumiblemente cuando `tenants.is_active = false` (seteado por `toggleTenantActive`), aunque el punto exacto del código que redirige hacia esta página (probablemente el middleware o `resolveTenant()`) no fue provisto todavía.

## Pendiente de documentar
- `src/app/superadmin/tenants/page.tsx` — qué datos de `tenants_admin` se muestran y con qué acciones
- Confirmar en qué punto exacto (`proxy.ts` o `resolveTenant()`) se chequea `tenants.is_active` para redirigir a `/suspended`