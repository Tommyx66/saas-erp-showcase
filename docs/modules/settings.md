# Módulo: Settings

**Estado:** ✅ Construido — no existía documentación previa.

**Ubicación:** `src/features/settings/`
**Server Actions:** `server/actions.ts`, `server/arca-actions.ts`, `server/logo-actions.ts`, `server/pos-actions.ts`
**Componentes:** `AccountForm.tsx`, `ArcaCredentialsForm.tsx`, `LogoUpload.tsx`, `PosManagement.tsx`, `SettingsTabs.tsx`, `TenantForm.tsx`

---

## 1. Datos del Negocio — `actions.ts` → `updateTenantSettings()`

Actualiza el perfil fiscal del tenant (`name`, `legal_name`, `cuit`, `address`, `iibb`, `start_date`, `afip_condition`, `clae_code`).

Reglas:
- Requiere que el usuario tenga rol `owner` o `admin` en `tenant_users` — `member` no puede editar.
- Valida el CUIT con el **algoritmo Módulo 11** completo (no solo longitud).
- **`clae_code` es obligatorio** para poder guardar — el comentario en el código dice que es requerido para facturación electrónica (WSFE lo pide).
- Si el `UPDATE` no afecta ninguna fila (`updated.length === 0`), asume que RLS bloqueó el update y devuelve error explícito en vez de fallar en silencio.
- Revalida `/dashboard/user` y `/dashboard`.

### `updateUserPassword()`
Cambio de contraseña con doble verificación: primero re-autentica con `signInWithPassword` usando la contraseña actual, y solo si eso pasa, llama a `auth.updateUser({ password })`. Mínimo 8 caracteres.

---

## 2. Logo del Negocio — `logo-actions.ts`

### `uploadLogoAction(formData)`
1. Recibe el archivo como `FormData` con key `'file'`.
2. Lo convierte a `Buffer` (evita timeouts al subir `File` directo en algunos entornos serverless).
3. Sube a Supabase Storage, bucket **`tenant-assets`**, con nombre único `logo-{tenantId}-{timestamp}.{ext}` y `upsert: true`.
4. Obtiene la URL pública del bucket (el bucket es público).
5. Guarda esa URL en `tenants.logo_url`.
6. Revalida `/dashboard/user`.

### `removeLogoAction()`
Solo borra la referencia `logo_url` en la tabla `tenants` — **no borra el archivo físico** del bucket. Si se quiere ahorrar espacio de storage, habría que agregar esa limpieza.

---

## 3. Puntos de Venta — `pos-actions.ts`

CRUD de `points_of_sale`, validado con Zod (`schemas/pos.ts`):

| Action | Regla de negocio |
|---|---|
| `getPosListAction()` | Lista ordenada por `number` |
| `createPosAction(input)` | Rechaza si ya existe un POS con el mismo `number` para el tenant |
| `updatePosAction(id, input)` | Actualiza `description` e `is_active` |
| `deletePosAction(id)` | **Bloquea el borrado si el POS tiene facturas asociadas** — sugiere desactivarlo en su lugar |

---

## 4. Credenciales ARCA — `arca-actions.ts`

Ver el detalle completo en [`ARCA_INTEGRATION.md`](../ARCA_INTEGRATION.md#5-guardado-de-credenciales--featuressettingsserverarca-actionsts--savearcacredentials). Resumen: sube certificado + clave, valida formato PEM, encripta la clave, y valida en el momento contra AFIP (con rollback si falla).

---

## Pendiente de documentar
Falta el detalle de los componentes de UI (`SettingsTabs.tsx`, `ArcaCredentialsForm.tsx`, `PosManagement.tsx`) — si querés que quede completo, pasalos.