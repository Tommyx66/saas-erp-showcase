# Type Safety End-to-End

Este proyecto tiene **cero variables `any`**. Los tipos fluyen desde PostgreSQL hasta el último input del formulario en una cadena ininterrumpida.

---

## El Pipeline

```
PostgreSQL (Supabase)
    │  Define tablas, enums, constraints
    │
    ▼  npx supabase gen types typescript --linked
    │
database.ts (src/types/database.ts)
    │  Genera tipos Row, Insert, Update por tabla
    │  Genera tipos para cada Enum
    │
    ▼  Referencia directa en schemas
    │
Zod Schemas (features/*/schemas/*.ts)
    │  Valida en runtime
    │  z.infer<typeof schema> genera el tipo del formulario
    │
    ▼  zodResolver(schema)
    │
React Hook Form
    │  useForm<InferredType>()
    │  Errores tipados, campos tipados
    │
    ▼  onSubmit → Server Action
    │
Supabase Client
    │  .from('tabla').insert(payload)
    │  TypeScript verifica que payload matchee TablesInsert<'tabla'>
    │
    ▼
PostgreSQL — Constraints validan una última vez
```

---

## Ejemplo Concreto: Módulo Customers

### 1. PostgreSQL define el enum

```sql
CREATE TYPE public.afip_condition_type AS ENUM (
  'Consumidor Final',
  'Monotributo',
  'Responsable Inscripto',
  'Exento'
);
```

### 2. `database.ts` genera el tipo

```typescript
// Auto-generado — NO editar
export type Database = {
  public: {
    Enums: {
      afip_condition_type:
        | 'Consumidor Final'
        | 'Monotributo'
        | 'Responsable Inscripto'
        | 'Exento'
    }
  }
}
```

### 3. Zod schema referencia el enum

```typescript
// src/features/customers/schemas/customer.ts
import { z } from 'zod'
import { Database } from '@/types/database'

type AfipCondition = Database['public']['Enums']['afip_condition_type']
const afipValues: [AfipCondition, ...AfipCondition[]] = [
  'Consumidor Final', 'Monotributo', 'Responsable Inscripto', 'Exento'
]

export const customerSchema = z.object({
  name: z.string().min(2, 'Mínimo 2 caracteres'),
  email: z.string().email('Email inválido').optional().or(z.literal('')),
  cuit: z.string().length(11, 'CUIT debe tener 11 dígitos').optional().or(z.literal('')),
  afip_condition: z.enum(afipValues).optional(),
  // ...
})

export type CustomerFormValues = z.infer<typeof customerSchema>
```

### 4. React Hook Form consume el tipo

```typescript
// src/features/customers/components/CustomerForm.tsx
const methods = useForm<CustomerFormValues>({
  resolver: zodResolver(customerSchema),
  defaultValues: {
    name: '',
    email: '',
    afip_condition: 'Consumidor Final',  // Default acá, NO en Zod
  }
})
```

### 5. Server Action recibe datos tipados

```typescript
// src/features/customers/server/actions.ts
export async function createCustomer(values: CustomerFormValues) {
  const { supabase } = await resolveTenant()

  const { error } = await supabase
    .from('customers')
    .insert({
      name: values.name,
      email: values.email?.trim() || null,  // undefined → null
      cuit: values.cuit?.trim() || null,
      afip_condition: values.afip_condition ?? null,
    })
}
```

---

## El Problema: `undefined` vs `null`

HTML y Zod usan `undefined` o `""` para campos vacíos. PostgreSQL requiere `null`.

| Fuente | Campo vacío | Campo con valor |
|--------|-------------|-----------------|
| HTML input | `""` | `"Juan"` |
| Zod (después de parse) | `undefined` | `"Juan"` |
| PostgreSQL | `null` | `"Juan"` |

### Solución

En el `onSubmit` o en el Server Action, se mapea explícitamente:

```typescript
email: values.email?.trim() || null,
```

Esto convierte `undefined`, `""` y `"  "` a `null` para Supabase.

---

## ADR: Por qué NO usamos `.default()` en Zod

> Ver detalle completo en [decisions/001-zod-default-removal.md](../decisions/001-zod-default-removal.md)

**Problema:** `z.string().default('Consumidor Final')` genera dos tipos distintos:
- `z.input` → el campo es `string | undefined` (acepta no enviarlo)
- `z.output` → el campo es `string` (siempre tiene valor)

`zodResolver` trabaja con `z.input`, pero `useForm<T>` espera `z.output`. Esto causa:

```
Type 'undefined' is not assignable to type 'string'
```

**Solución adoptada:** Nunca usar `.default()` en schemas que se conectan a React Hook Form. Los defaults van en `defaultValues` del `useForm()`.

---

## Comando para Regenerar Tipos

Después de cualquier cambio en Supabase (nueva tabla, nueva columna, nuevo enum):

```bash
npx supabase gen types typescript --linked > src/types/database.ts
```

Después de regenerar, correr `npm run build` para verificar que nada se rompió. TypeScript señalará cada archivo que necesita actualizarse.