# Módulo: Customers

**Ubicación:** `src/features/customers/`  
**Página:** `src/app/(dashboard)/dashboard/customers/page.tsx`

---

## Estructura

```
features/customers/
├── components/
│   ├── CustomerForm.tsx          # Formulario compartido (create + edit)
│   ├── CustomerList.tsx          # Tabla interactiva con búsqueda, filtros y permisos
│   ├── AfipSelector.tsx          # Selector animado de condición fiscal
│   ├── EditCustomerModal.tsx     # Modal de edición con pre-fill
│   ├── NewCustomerModal.tsx      # Modal de alta
│   └── DeleteCustomerButton.tsx  # Soft delete con confirmación
├── schemas/
│   └── customer.ts               # Zod schema con validación CUIT Módulo 11
└── server/
    └── actions.ts                 # Server Actions (CRUD + soft delete + reactivate)
```

---

## Schema Zod — `customer.ts`

```typescript
export const customerSchema = z.object({
  name: z.string().trim().min(3).max(100),
  email: z.string().trim().email().optional().or(z.literal('')),
  phone: z.string().trim()
    .refine(val => val.replace(/\D/g, '').length === 10, 'Debe tener 10 dígitos')
    .optional().or(z.literal('')),
  cuit: z.string().trim()
    .refine(val => val.replace(/\D/g, '').length === 11)
    .refine(val => isValidCuit(val), 'CUIT inválido para AFIP')
    .optional().or(z.literal('')),
  dni: z.string().trim()
    .refine(val => val.replace(/\D/g, '').length >= 7)
    .optional().or(z.literal('')),
  afip_condition: z.enum(['Consumidor Final', 'Monotributo', 'Responsable Inscripto', 'Exento']),
  address: z.string().trim().optional().or(z.literal('')),
})
```

**Validación CUIT Módulo 11:** Implementación matemática real del algoritmo de verificación.

**Máscaras en tiempo real:** CUIT se muestra como `XX-XXXXXXXX-X`, teléfono como `11 1234-5678` o `2262 12-3456`.

---

## Server Actions — `actions.ts`

| Action | Qué hace |
|--------|----------|
| `createCustomer(data)` | Inserta cliente. Maneja error `23505` (CUIT duplicado). |
| `getCustomers(filters?)` | Query con filtros opcionales (búsqueda, AFIP, inactivos). |
| `updateCustomer(id, data)` | Actualiza cliente por ID. |
| `deleteCustomer(id)` | **Soft delete** → `UPDATE SET is_active = false`. |
| `reactivateCustomer(id)` | Reactiva cliente → `UPDATE SET is_active = true`. |

---

## Permisos por Rol

| Acción | `owner` | `admin` | `member` |
|--------|---------|---------|----------|
| Ver listado | ✅ | ✅ | ✅ |
| Crear | ✅ | ✅ | ❌ |
| Editar | ✅ | ✅ | ❌ |
| Desactivar / Reactivar | ✅ | ❌ | ❌ |

---

## CustomerList (Client Component)

Componente interactivo que recibe datos del Server Component y agrega:
- Búsqueda instantánea client-side (nombre, CUIT, email)
- Filtros por condición AFIP (URL params → server-side)
- Toggle "Mostrar inactivos" (URL params → server-side)
- Control de permisos según `userRole`
- Modales de creación y edición embebidos