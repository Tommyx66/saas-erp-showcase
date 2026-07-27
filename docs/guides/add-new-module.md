# Guía: Agregar un Módulo Nuevo

Patrón DDD para crear un feature nuevo en el sistema.

---

## Estructura a crear

Para un módulo llamado `{modulo}`:

```
src/features/{modulo}/
├── components/
│   ├── {Modulo}Form.tsx          # Formulario compartido (create + edit)
│   ├── New{Modulo}Modal.tsx      # Modal de alta
│   ├── Edit{Modulo}Modal.tsx     # Modal de edición
│   └── Delete{Modulo}Button.tsx  # Eliminación con confirmación
├── schemas/
│   └── {modulo}.ts               # Schema Zod
└── server/
    └── actions.ts                # Server Actions
```

---

## Paso a paso

### 1. Crear la tabla en Supabase

```sql
CREATE TABLE public.{modulo} (
  id         uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  tenant_id  uuid NOT NULL REFERENCES public.tenants(id),
  -- ... columnas del módulo
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- RLS obligatorio
ALTER TABLE public.{modulo} ENABLE ROW LEVEL SECURITY;

CREATE POLICY "tenant_isolation_{modulo}" ON public.{modulo} FOR ALL
  USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
  WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);
```

### 2. Regenerar tipos

```bash
npx supabase gen types typescript --linked > src/types/database.ts
```

### 3. Crear el schema Zod

```typescript
// src/features/{modulo}/schemas/{modulo}.ts
import { z } from 'zod'

export const {modulo}Schema = z.object({
  // Definir campos — usar z.coerce.number() para numéricos
  // Usar .optional().or(z.literal('')) para campos opcionales de texto
  // NO usar .default() — ver decisions/001-zod-default-removal.md
})

export type {Modulo}FormValues = z.infer<typeof {modulo}Schema>
```

### 4. Crear Server Actions

```typescript
// src/features/{modulo}/server/actions.ts
'use server'

import { resolveTenant } from '@/lib/supabase/resolve-tenant'
import { revalidatePath } from 'next/cache'
import type { {Modulo}FormValues } from '../schemas/{modulo}'

export async function create{Modulo}(values: {Modulo}FormValues) {
  const { supabase } = await resolveTenant()

  const { error } = await supabase.from('{modulo}').insert({
    // Mapear values → payload
    // Recordar: values.campo?.trim() || null para opcionales
  })

  if (error) {
    if (error.code === '23505') return { error: 'Registro duplicado' }
    return { error: error.message }
  }

  revalidatePath('/dashboard/{modulo}')
  return { success: true }
}
```

### 5. Crear componentes

Seguir el patrón de `features/customers/`:

- `{Modulo}Form.tsx` con `useForm` + `zodResolver`
- Modales con Framer Motion (`AnimatePresence` + `motion.div`)
- Delete con confirmación inline

### 6. Crear la página

```typescript
// src/app/(dashboard)/dashboard/{modulo}/page.tsx
import { resolveTenant } from '@/lib/supabase/resolve-tenant'

export default async function {Modulo}Page() {
  const { supabase } = await resolveTenant()

  const { data } = await supabase
    .from('{modulo}')
    .select('*')
    .order('created_at', { ascending: false })

  return (
    // UI con tabla + modales
  )
}
```

### 7. Agregar al Navbar

En `src/components/Navbar.tsx`, agregar el link de navegación.

### 8. Verificar

```bash
npm run build
```

Si compila sin errores, el módulo está correctamente tipado de punta a punta.