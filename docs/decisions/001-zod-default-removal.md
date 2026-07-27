# ADR-001: Eliminación de `.default()` en Schemas Zod

**Fecha:** Abril 2026  
**Estado:** Aceptada  
**Autores:** Tomás Zarriello

---

## Contexto

Al conectar schemas Zod con React Hook Form vía `zodResolver`, descubrimos una incompatibilidad de tipos cuando un campo usa `.default()`.

### El problema técnico

Zod con `.default()` genera **dos tipos distintos**:

```typescript
const schema = z.object({
  afip_condition: z.enum([...]).default('Consumidor Final')
})

type Input  = z.input<typeof schema>
// { afip_condition?: "Consumidor Final" | "Monotributo" | ... | undefined }

type Output = z.infer<typeof schema>
// { afip_condition: "Consumidor Final" | "Monotributo" | ... }
//                   ^ ya no es opcional
```

- `zodResolver` trabaja con `z.input` (tipo de entrada — acepta `undefined`)
- `useForm<T>` espera `z.infer` (tipo de salida — el campo es obligatorio)

Resultado: TypeScript error:

```
Type 'undefined' is not assignable to type '"Consumidor Final" | "Monotributo" | ...'
```

### Intentos fallidos

1. **`as any`**: Funciona pero elimina type safety — inaceptable en este proyecto.
2. **Separar tipos input/output**: Demasiada complejidad para el beneficio.
3. **Usar `z.input` en useForm**: Pierde inferencia de los defaults.

---

## Decisión

**Eliminar `.default()` de todos los schemas Zod** que se conecten a React Hook Form. Los valores por defecto se manejan exclusivamente en `defaultValues` del `useForm()`.

---

## Implementación

### Antes (roto)

```typescript
// Schema
const customerSchema = z.object({
  afip_condition: z.enum(afipValues).default('Consumidor Final'),
})

// Form — ERROR de tipos
const methods = useForm<CustomerFormValues>({
  resolver: zodResolver(customerSchema),
})
```

### Después (correcto)

```typescript
// Schema — sin .default()
const customerSchema = z.object({
  afip_condition: z.enum(afipValues).optional(),
})

// Form — defaults en el form, no en Zod
const methods = useForm<CustomerFormValues>({
  resolver: zodResolver(customerSchema),
  defaultValues: {
    afip_condition: 'Consumidor Final',  // ← acá va el default
  }
})
```

### En el Server Action

Si el campo no viene (undefined), se mapea a null antes de enviar a Supabase:

```typescript
afip_condition: values.afip_condition ?? null,
```

---

## Consecuencias

### Positivas

- `z.input` y `z.infer` son ahora idénticos → `zodResolver` y `useForm` concuerdan
- Zero `as any` en todo el proyecto
- Los defaults son explícitos y visibles en el componente

### Negativas

- Los defaults se duplican en cada componente que use el schema (mitigado: solo hay 1-2 forms por schema)

---

## Regla para el futuro

> **Nunca usar `.default()` en un schema Zod que se conecte a React Hook Form.** Los defaults siempre van en `defaultValues` del `useForm()`.