# Guía Técnica: Integración Nativa con ARCA (ex AFIP)

Documentación actualizada según el código real (`src/lib/arca/wsaa.ts`, `wsfe.ts`, `status.ts`, `src/lib/encryption.ts`, `src/features/settings/server/arca-actions.ts`).

---

## Cambios clave respecto a la versión anterior de esta guía

- Las credenciales viven en la tabla `tenant_arca_credentials`, **una fila por tenant y por ambiente** (`production: true/false`), no en variables de entorno genéricas.
- La variable de entorno correcta es **`ARCA_SECRET_KEY`** (no `ARCA_ENCRYPTION_KEY`).
- El cifrado es AES-256-GCM pero con derivación de clave por **`scrypt`** con salt aleatorio por credencial (no una clave fija reusada).
- Al guardar un certificado nuevo, el sistema **valida contra AFIP en el momento** llamando a `getWSToken()`; si AFIP rechaza el certificado, se hace rollback y se borra lo guardado.
- Existe un archivo `authorize.ts` con una función `authorizeInvoice()` que **simula** un CAE con `Math.random()` — parece código legacy de una etapa anterior a la integración real. El flujo real y vigente es `issueInvoice()` en `features/invoices/server/actions.ts`, que sí llama a AFIP de verdad vía `wsfe.ts`. **Confirmar si `authorize.ts` se puede eliminar.**

---

## Arquitectura del Cliente ARCA

```
┌──────────────────────────────────────────────────────────────────────┐
│                          SaaS Backend                                │
│                                                                        │
│  lib/arca/wsaa.ts ────────────────▶ lib/arca/wsfe.ts                  │
│  (getWSToken)                       (getLastVoucher, createInvoice)  │
│         │                                     │                      │
│         │ firma TRA con                       │                      │
│         ▼ node-forge (PKCS#7/CMS)              │                      │
│  tenant_arca_credentials (Supabase)             │                      │
│  - certificate_crt (plano)                      │                      │
│  - certificate_key (encriptado AES-256-GCM)     │                      │
│  - wsaa_token / wsaa_sign (cache)                │                      │
└─────────────┼───────────────────────────────────┼──────────────────┘
              ▼ SOAP                              ▼ SOAP
       ARCA WSAA (login)                  ARCA WSFEv1 (facturación)
```

---

## 1. Autenticación — `lib/arca/wsaa.ts` → `getWSToken(tenantId)`

### Flujo real

1. **Busca credenciales activas** en `tenant_arca_credentials` filtrando por `tenant_id` + `active = true`, ordenando por `updated_at desc` y tomando la primera (no filtra explícitamente por `production` acá — la fila más reciente decide el ambiente).
2. **Revisa cache**: si `wsaa_token`, `wsaa_sign` y `wsaa_expires_at` existen y faltan más de 5 minutos (`300_000 ms`) para el vencimiento, devuelve el token cacheado sin llamar a AFIP.
3. **Si no hay cache válido**, arma el TRA (Ticket de Requerimiento de Acceso):
   - `generationTime` = ahora - 1 minuto, `expirationTime` = ahora + 12hs, en horario `-03:00`.
   - `destination` cambia según `production`: `CN=wsaa,...` en producción, `CN=wsaahomo,...` en homologación.
   - El `source` se arma dinámicamente leyendo los atributos `CN`, `O`, `C` del certificado del tenant + `SERIALNUMBER=CUIT {cuit}`.
4. **Desencripta la clave privada** (`decryptKey`) y firma el TRA en PKCS#7/CMS con `node-forge` (SHA-256, sin atributos autenticados).
5. **Envía el CMS firmado** por SOAP a `loginCms` en:
   - Testing: `https://wsaahomo.afip.gov.ar/ws/services/LoginCms`
   - Producción: `https://wsaa.afip.gov.ar/ws/services/LoginCms`
6. **Parsea la respuesta**: extrae `token`, `sign`, `expirationTime` del XML (con reemplazo manual de entidades HTML `&lt;`, `&gt;`, etc., no un parser XML real).
7. **Cachea el nuevo token** haciendo `UPDATE` sobre la fila de `tenant_arca_credentials`.
8. **Caso especial `coe.alreadyAuthenticated`**: si AFIP dice que ya hay un ticket activo pero no lo tenemos cacheado, se lanza un error pidiendo re-subir el certificado desde la Bóveda — no hay forma de recuperar ese ticket.
9. Si hay `faultstring` o la respuesta no matchea nada esperado, tira error genérico de WSAA.

---

## 2. Facturación Electrónica — `lib/arca/wsfe.ts`

### `getLastVoucher(tenantId, ptoVta, tipoCbte)`
Llama a `FECompUltimoAutorizado` y devuelve el último número de comprobante autorizado (0 si no hay ninguno).

### `createInvoice(input: InvoiceInput)`
1. Obtiene token/sign vía `getWSToken`.
2. Consulta `getLastVoucher` y calcula `next = last + 1`.
3. Arma el XML de `FECAESolicitar` con:
   - `Concepto` (1=Productos, 2=Servicios, 3=Ambos) — si es 2 o 3, agrega `FchServDesde`, `FchServHasta`, `FchVtoPago`.
   - Array de `AlicIva` agrupado por alícuota (ver más abajo cómo se arma en el módulo de invoices).
   - `CbtesAsoc` opcional — usado para vincular una Nota de Crédito con su factura original.
4. Envía el SOAP a `FECAESolicitar` en:
   - Testing: `https://wswhomo.afip.gov.ar/wsfev1/service.asmx`
   - Producción: `https://servicios1.afip.gov.ar/wsfev1/service.asmx`
5. Si `Resultado !== "A"`, extrae `Obs`/`Err` del XML y tira error con el detalle completo de AFIP.
6. Si sale bien, devuelve `{ cae, caeVto, numero, puntoVenta, raw }`.

### Mapeo de tipo de comprobante → código AFIP
`A → 1`, `B → 6`, `C → 11`, `NC_A → 3`, `NC_B → 8`, `NC_C → 13`, `X → 99`.

### Mapeo de condición fiscal del cliente → doc/condición IVA receptor
| Condición AFIP del cliente | `docTipo` | `condicionIvaReceptor` |
|---|---|---|
| Responsable Inscripto | 80 (CUIT) | 1 |
| Monotributo | 80 (CUIT) | 6 |
| Exento | 80 (CUIT) | 4 |
| Consumidor Final | 99 (sin doc) | 5 |

---

## 3. Estado de Conexión ARCA — `lib/arca/status.ts` → `getArcaConnectionStatus(tenantId)`

Usado por la UI para mostrar el badge de estado (`ArcaStatusBadge`, `ArcaAlertBanner`). Devuelve uno de tres estados:

| Estado | Condición |
|---|---|
| `no_cert` | No hay fila activa en `tenant_arca_credentials`, o no tiene `certificate_crt` |
| `cert_uploaded` | Tiene certificado pero nunca hizo handshake WSAA, o el último token tiene más de 24hs |
| `connected` | Tiene certificado y el `wsaa_expires_at` es de hace menos de 24hs |

Prioriza la fila de `production: true` si existe una junto con la de testing.

---

## 4. Encriptación de Credenciales — `lib/encryption.ts`

- **Algoritmo:** AES-256-GCM.
- **Variable de entorno:** `ARCA_SECRET_KEY` (mínimo 32 caracteres — el módulo tira error al importarse si no cumple).
- **Derivación de clave:** `scrypt(SECRET, salt, 32)` con un **salt aleatorio de 16 bytes generado por credencial** (no una clave fija reusada entre tenants).
- **IV:** 12 bytes aleatorios por operación.
- **Formato de salida:** `v1:{salt_hex}:{iv_hex}:{authTag_hex}:{ciphertext_hex}` — versionado explícito (`v1`) para poder migrar el esquema de cifrado en el futuro sin romper datos viejos.
- Solo se encripta `certificate_key` (la clave privada). El `certificate_crt` (certificado público) se guarda en texto plano — es información pública por naturaleza.

---

## 5. Guardado de Credenciales — `features/settings/server/arca-actions.ts` → `saveArcaCredentials()`

1. Valida que el tenant tenga `cuit` cargado (si no, pide completarlo primero en "Negocio").
2. Recibe dos archivos (`certificate`, `private_key`) + el ambiente (`production`/`testing`), máximo 500kb cada uno.
3. Valida que el `.crt` empiece con `-----BEGIN CERTIFICATE-----` y la `.key` con `-----BEGIN (RSA )?PRIVATE KEY-----`.
4. Encripta la clave privada.
5. **Borra** cualquier fila previa del mismo tenant + mismo ambiente (`production`), y hace **insert** de la nueva.
6. **Valida contra AFIP en caliente**: llama a `getWSToken(tenant.id)` inmediatamente después de guardar.
   - Si AFIP rechaza el certificado, se **borra la fila recién insertada** (rollback manual) y se devuelve el error de AFIP al usuario.
   - Si todo sale bien, el certificado queda activo y ya validado.

---

## 6. Certificados de Homologación (sin cambios)

```bash
openssl genrsa -out homologacion.key 2048
MSYS_NO_PATHCONV=1 openssl req -new -key homologacion.key \
  -subj "/C=AR/O=Testing/CN=Testing/serialNumber=CUIT 20184217466" \
  -out homologacion.csr
```

Subir el `.csr` a WSASS en el portal de AFIP, descargar el `.crt` firmado, y cargar el par `.crt` + `.key` desde **Ajustes → Credenciales ARCA** en el SaaS.

---

## Pendiente de confirmar / limpiar

- [ ] ¿`authorize.ts` (`authorizeInvoice` con CAE simulado) se puede eliminar del repo?
- [ ] ¿`get_next_invoice_number` (RPC) se sigue usando en algún flujo, o quedó reemplazado por `getLastVoucher()` de `wsfe.ts`?
- [ ] Confirmar por qué `getWSToken` no filtra explícitamente por `production` al buscar credenciales — parece asumir que solo hay una fila "activa" relevante a la vez.