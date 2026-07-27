# Módulo: Auth

**Ubicación:** `src/features/auth/actions.ts`  
**Página de Login:** `src/app/(auth)/login/page.tsx`  
**Página de Registro:** `src/app/register/page.tsx`  
**Onboarding:** `src/app/(auth)/onboarding/page.tsx`

---

## Server Actions

### `login(formData: FormData)`

1. Extrae `email` y `password` del FormData
2. Llama a `supabase.auth.signInWithPassword()`
3. Ejecuta `revalidatePath('/', 'layout')` para limpiar caché de Next.js
4. Retorna `{ success: true }` o `{ error: 'mensaje' }`

### `register(formData: FormData)`

1. Extrae `email`, `password`, `full_name`, `phone`
2. Llama a `supabase.auth.signUp()` con metadata: `{ full_name, phone }`
3. Maneja error `user_already_exists` con mensaje claro
4. Retorna `{ success: true }` o `{ error: 'mensaje' }`

### `logout()`

1. Llama a `supabase.auth.signOut()`
2. Ejecuta `revalidatePath('/', 'layout')`
3. Redirige a `/login`

### `createTenantAction(formData: FormData)`

1. Extrae `name` del FormData
2. Genera slug: `nombre-limpio-XXXX` (4 dígitos random)
3. Llama a `supabase.rpc('create_tenant_with_user', { p_name, p_slug })`
4. **Crítico:** Llama a `refreshSession()` para regenerar el JWT con el nuevo `tenant_id`
5. Redirige a `/dashboard`

---

## Flujo de Onboarding

```
Usuario se registra
        │
        ▼
Hace login → JWT SIN tenant_id (es nuevo)
        │
        ▼
Edge Middleware → pasa (tiene sesión)
        │
        ▼
resolveTenant() → NO encuentra tenant_users → redirect('/onboarding')
        │
        ▼
Onboarding page → Formulario "Nombre de tu empresa"
        │
        ▼
createTenantAction() → RPC crea tenant + tenant_users
        │
        ▼
refreshSession() → Nuevo JWT AHORA tiene tenant_id
        │
        ▼
redirect('/dashboard') → resolveTenant() → encuentra tenant → OK
```

**¿Por qué `refreshSession()`?** El JWT original se creó cuando el usuario no tenía tenant. El `custom_access_token_hook` no encontró registro en `tenant_users`, así que inyectó `tenant_id: null`. Después de crear el tenant, hay que forzar un refresh para que el hook inyecte el `tenant_id` real.