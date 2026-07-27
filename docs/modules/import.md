# Módulo: Import (CSV masivo)

**Estado:** ✅ Construido — no existía documentación previa.

**Ubicación:** `src/features/import/`
**Server Actions:** `server/import-actions.ts`

---

## Parser CSV — `parseCsv()`

Parser propio, sin librería externa:
1. Normaliza saltos de línea (`\r\n` → `\n`).
2. Usa la primera línea como headers, los normaliza a `snake_case` en minúscula (espacios → `_`).
3. Cada fila siguiente se separa por coma simple (**no maneja comillas ni comas dentro de valores** — un campo con coma dentro rompería el parseo).

## `importProductsCsvAction(csv)`

Columnas esperadas (en español): `nombre`, `codigo`, `precio`, `costo`, `stock`, `iva_rate`, `descripcion`.

- `nombre` obligatorio; si falta, reporta error de línea y sigue con las demás.
- `precio` debe parsear como número ≥ 0.
- `costo`, `stock`, `iva_rate` tienen defaults (`0`, `0`, `21`) si vienen vacíos o inválidos — **no rechaza la fila**, solo usa el default.
- Inserta fila por fila (no hace batch insert) y acumula errores por línea sin frenar el resto del archivo.
- Devuelve `{ ok: number, errors: string[] }`.

## `importCustomersCsvAction(csv)`

Columnas esperadas: `nombre`, `cuit`, `email`, `telefono`, `direccion`, `condicion_iva`.

- `nombre` obligatorio.
- `condicion_iva` default `'Consumidor Final'` si no viene; si viene un valor que no está en la lista válida (`Consumidor Final`, `Responsable Inscripto`, `Monotributo`, `Exento`), rechaza esa fila puntual con error.
- Mismo patrón: inserta fila por fila, acumula errores, no frena el import completo.

## Notas

- Ninguna de las dos funciones valida duplicados antes de insertar (código de producto repetido, CUIT repetido) — el error, si ocurre, viene directo del constraint de Postgres (`23505`) y se reporta tal cual lo devuelve Supabase, sin mensaje amigable.
- No hay validación de tamaño máximo de archivo/filas en esta capa.

## UI: `CsvImport.tsx`

- Selector de modo (Productos / Clientes) que cambia qué action se llama.
- **Plantilla descargable**: genera un `Blob` en el cliente con una fila de ejemplo hardcodeada (`TEMPLATES.products` / `TEMPLATES.customers`) y dispara la descarga sin pasar por el server.
- Lee el archivo con `FileReader.readAsText(file, 'UTF-8')` — todo el parseo posterior ocurre en el server action (`parseCsv`), el componente solo pasa el string crudo.
- Usa `useTransition` para el estado de carga en vez de un `useState` manual.
- Muestra resultados: cantidad importada en verde, lista de errores línea por línea en rojo (scrolleable si son muchos).