# Módulo: Inventory

**Ubicación:** `src/features/inventory/`  
**Página:** `src/app/(dashboard)/inventory/page.tsx`

---

## Estructura

```
features/inventory/
├── components/
│   ├── ProductForm.tsx           # Formulario con margen en tiempo real
│   ├── ProductList.tsx           # Tabla interactiva con búsqueda, filtros y permisos
│   ├── NewProductModal.tsx       # Modal de alta
│   ├── EditProductModal.tsx      # Modal de edición
│   └── DeleteProductButton.tsx   # Soft delete con confirmación
├── schemas/
│   └── product.ts                # Zod schema (precio ≥ costo, IVA, descripción)
└── server/
    └── actions.ts                # Server Actions (CRUD + soft delete + reactivate)
```

---

## Schema Zod — `product.ts`

```typescript
export const productSchema = z.object({
  name: z.string().min(1).max(255),
  stock: z.number().int().min(0),
  cost: z.number().min(0),
  price: z.number().min(0),
  iva_rate: z.number().min(0).max(100).optional(),
  description: z.string().max(500).optional().or(z.literal('')),
}).refine(data => data.price >= data.cost, {
  message: 'El precio debe ser ≥ al costo',
  path: ['price'],
})
```

**Código auto-generado:** La DB genera `code` con `DEFAULT substr(md5(random()), 1, 8)`. No se edita desde el frontend.

---

## Server Actions — `actions.ts`

| Action | Qué hace |
|--------|----------|
| `createProduct(data)` | Inserta producto. Maneja `23505` (código duplicado). |
| `getProducts(filters?)` | Query con filtros opcionales (búsqueda, inactivos). |
| `updateProduct(id, data)` | Actualiza producto por ID. |
| `deleteProduct(id)` | **Soft delete** → `UPDATE SET is_active = false`. |
| `reactivateProduct(id)` | Reactiva producto → `UPDATE SET is_active = true`. |

---

## Permisos por Rol

| Acción | `owner` | `admin` | `member` |
|--------|---------|---------|----------|
| Ver listado | ✅ | ✅ | ✅ |
| Crear | ✅ | ✅ | ❌ |
| Editar | ✅ | ✅ | ❌ |
| Desactivar / Reactivar | ✅ | ❌ | ❌ |

---

## ProductForm — Features

- **Margen en tiempo real:** Calcula `((price - cost) / cost) × 100` y lo muestra verde/rojo.
- **IVA configurable:** Default 21%, editable por producto.
- **Descripción opcional:** Textarea con max 500 chars.
- **Validación precio ≥ costo:** Bloquea el submit si se viola.