<div align="center">

# 🚀 SaaS ERP
**Plataforma de Gestión Comercial Multi-tenant con Facturación Electrónica ARCA (ex AFIP)**

[![TypeScript](https://img.shields.io/badge/TypeScript-007ACC?style=for-the-badge&logo=typescript&logoColor=white)](https://www.typescriptlang.org/)
[![Next.js](https://img.shields.io/badge/next%20js-000000?style=for-the-badge&logo=nextdotjs&logoColor=white)](https://nextjs.org/)
[![React](https://img.shields.io/badge/React-20232A?style=for-the-badge&logo=react&logoColor=61DAFB)](https://react.dev/)
[![Tailwind CSS](https://img.shields.io/badge/Tailwind_CSS-38B2AC?style=for-the-badge&logo=tailwind-css&logoColor=white)](https://tailwindcss.com/)
[![Framer Motion](https://img.shields.io/badge/Framer-black?style=for-the-badge&logo=framer&logoColor=blue)](https://www.framer.com/motion/)
[![Supabase](https://img.shields.io/badge/Supabase-181818?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com/)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-316192?style=for-the-badge&logo=postgresql&logoColor=white)](https://postgresql.org/)

Sistema SaaS multi-tenant para la gestión comercial completa de una Pyme: Punto de Venta, inventario, clientes, reportes, importación masiva, y facturación electrónica **real** ante ARCA/AFIP — sin intermediarios ni ejecutables externos de OpenSSL.

</div>

---

## 📸 Vista Previa del Sistema

<div align="center">

### 🔐 Autenticación & Portal
| Portal Corporativo / Login |
|:---:|
| ![Portal Corporativo](./public/readme/1.png) |

---

### 📊 Dashboard & Métricas
| Panel Principal (KPIs & Métricas de Negocio) |
|:---:|
| ![Dashboard General](./public/readme/3.png) |

---

### 🛒 Punto de Venta (POS) & Facturación
| Terminal de Caja | Procesamiento de Venta |
|:---:|:---:|
| ![POS Terminal](./public/readme/2.png) | ![Procesamiento POS](./public/readme/7.png) |

| Comprobante Emitido | Factura AFIP (Vista Impresión) |
|:---:|:---:|
| ![Comprobante Emitido](./public/readme/8.png) | ![Factura PDF](./public/readme/9.png) |

---

### 📦 Inventario & Productos
| Catálogo de Inventario | Formulario de Alta de Artículo |
|:---:|:---:|
| ![Gestión de Inventario](./public/readme/4.png) | ![Nuevo Producto Modal](./public/readme/5.png) |

---

### 📄 Comprobantes Emitidos
| Historial de Comprobantes Fiscales |
|:---:|
| ![Historial de Facturas](./public/readme/6.png) |

---

### ⚙️ Configuración del Negocio (Settings)
| Configuración General | Bóveda AFIP / Credenciales | Puntos de Venta (POS) |
|:---:|:---:|:---:|
| ![Ajustes del Negocio](./public/readme/10.png) | ![Bóveda AFIP / Credenciales](./public/readme/11.png) | ![Configuración POS](./public/readme/12.png) |

</div>

---

## 📑 Tabla de Contenidos

- [Vista Previa del Sistema](#-vista-previa-del-sistema)
- [Arquitectura Multi-tenant](#-arquitectura-multi-tenant)
- [Módulos del Sistema](#-módulos-del-sistema)
- [Facturación Electrónica ARCA](#-facturación-electrónica-arca-ex-afip)
- [Stack Tecnológico](#-stack-tecnológico)
- [Estructura del Proyecto](#-estructura-del-proyecto)
- [Getting Started](#-getting-started)
- [Documentación Técnica Completa](#-documentación-técnica-completa)
- [Limitaciones Conocidas](#-limitaciones-conocidas--deuda-técnica)

---

## 🏛️ Arquitectura Multi-tenant

Aislamiento de datos en 3 capas, con **Row Level Security (RLS)** de PostgreSQL como última línea de defensa real:

```text
Request → Edge Middleware (proxy.ts) → resolveTenant() → Supabase Client (JWT) → PostgreSQL RLS
              │                               │                                         │
        Redirige si                     Extrae tenant_id                        USING (tenant_id = auth.jwt())
        no hay sesión                   del JWT, valida rol                     filtra automáticamente
```

- **Edge Middleware**: protección de UX, redirige sesiones inválidas.
- **`resolveTenant()`**: resuelve el tenant activo y el rol del usuario (`owner` / `admin` / `member`).
- **RLS en PostgreSQL**: aunque el código de la app tenga un bug y olvide un `WHERE`, la base de datos igual filtra por `tenant_id` inyectado en el JWT vía `custom_access_token_hook`.

Además existe un panel **Superadmin**, con un modelo de acceso separado (código secreto + flag `is_superadmin` + cookie httpOnly con scope `/superadmin`) para suspender cuentas (`tenants.is_active`) y gestionarlas globalmente vía Service Client (bypassea RLS).

Ver detalle completo en [`docs/database/schema.md`](./docs/database/schema.md), [`docs/database/rls-policies.md`](./docs/database/rls-policies.md) y [`docs/modules/superadmin.md`](./docs/modules/superadmin.md).

---

## 📦 Módulos del Sistema

| Módulo | Estado | Resumen |
|---|---|---|
| **Auth** | ✅ | Login, registro, onboarding (creación de tenant + refresh de JWT) |
| **Customers** | ✅ | CRUD con validación CUIT Módulo 11, soft delete, permisos por rol |
| **Inventory** | ✅ | CRUD de productos, validación precio ≥ costo, códigos únicos por tenant |
| **POS** | ✅ | Terminal de ventas con Zustand, stock en vivo, descuentos, ítems libres, conceptos AFIP (productos/servicios) |
| **Invoicing** | ✅ | Emisión real a AFIP (borradores + directo desde POS), Notas de Crédito con validación cruzada, envío por email (Resend), impresión/PDF client-side |
| **Settings** | ✅ | Datos fiscales del tenant, logo, puntos de venta, credenciales ARCA (con validación en caliente contra AFIP) |
| **Reports** | ✅ | Facturación mensual (12 meses), top clientes, distribución por tipo de comprobante |
| **Import** | ✅ | Importación masiva de productos y clientes vía CSV, fila por fila con reporte de errores |
| **Superadmin** | ✅ | Suspensión de cuentas, autenticación con doble factor (código + flag) |

Cada uno tiene su doc dedicada en [`docs/modules/`](./docs/modules/).

---

## 🧾 Facturación Electrónica ARCA (ex AFIP)

Cliente 100% TypeScript/Node.js (sin binarios de OpenSSL) para hablar con los Web Services de AFIP:

- **WSAA** (`lib/arca/wsaa.ts`): arma y firma el Ticket de Requerimiento de Acceso en PKCS#7/CMS con `node-forge`, cachea el token/sign por tenant en `tenant_arca_credentials`.
- **WSFEv1** (`lib/arca/wsfe.ts`): consulta el último comprobante autorizado y solicita el CAE con el desglose de IVA correspondiente.
- **Credenciales por tenant**: certificado (texto plano) + clave privada (**encriptada** con AES-256-GCM + scrypt, salt aleatorio por credencial) guardados en Supabase, con validación en caliente contra AFIP al momento de subirlos (rollback automático si AFIP rechaza el certificado).
- **Notas de Crédito**: vinculadas a la factura original vía `CbtesAsoc`, con montos negativos y `related_invoice_id`.

Detalle completo, incluyendo mapeos de tipo de comprobante y condición fiscal, en [`docs/ARCA_INTEGRATION.md`](./docs/ARCA_INTEGRATION.md).

---

## 🛠️ Stack Tecnológico

| Categoría | Tecnología | Rol |
|---|---|---|
| Framework | Next.js 16.2 (App Router) | Server Actions, streaming |
| UI | React 19.2 + Tailwind CSS 4 | Server/Client Components híbridos |
| Lenguaje | TypeScript 5 (strict) | Tipado end-to-end sin `any` |
| Base de datos | Supabase / PostgreSQL | RLS nativo, Auth Hooks, Storage |
| Criptografía ARCA | `node-forge` | Firma PKCS#7/CMS pura en Node.js |
| Validación | Zod 4 + React Hook Form | Esquemas estrictos sin `.default()` (ver [ADR-001](./docs/decisions/001-zod-default-removal.md)) |
| Estado | Zustand 5 | Carrito del POS |
| Animaciones | Framer Motion 12 | Modales, transiciones |
| Emails | Resend | Envío de facturas por correo |

---

## 📁 Estructura del Proyecto

```text
src/
├── app/
│   ├── (auth)/                 # Login, forgot-password, onboarding
│   ├── (dashboard)/            # Layout protegido — resolveTenant guard
│   │   ├── dashboard/           # KPIs + customers + invoices + user
│   │   ├── import/               # Importación CSV
│   │   ├── inventory/            # Catálogo + historial de stock
│   │   ├── pos/                  # Terminal de ventas
│   │   └── reports/                # Analítica de facturación
│   ├── api/                    # Rutas API (arca, invoice, me)
│   ├── auth/                   # Callback OAuth, reset-password
│   ├── register/
│   ├── superadmin/              # Panel global — login, tenants
│   └── suspended/               # Pantalla de cuenta suspendida
│
├── components/                  # Navbar, banners ARCA, fondos animados
├── features/                    # Un folder por dominio (DDD)
│   ├── auth/ customers/ import/ inventory/
│   ├── invoices/                  # actions, email, PDF/impresión, tipos
│   ├── pos/                       # store Zustand + componentes de terminal
│   ├── reports/ settings/ superadmin/
│
├── lib/
│   ├── arca/                    # wsaa.ts, wsfe.ts, status.ts
│   ├── supabase/                  # client, server, admin, service, resolvers
│   ├── encryption.ts              # AES-256-GCM para credenciales ARCA
│   └── date.ts, formatters.ts, permissions.ts
│
├── proxy.ts                      # Edge Middleware
└── types/database.ts             # Autogenerado por Supabase CLI
```


```bash
npm run dev
npx supabase gen types typescript --linked > src/types/database.ts
```

---

## 📚 Documentación Técnica Completa

| Doc | Contenido |
|---|---|
| [`docs/ARCA_INTEGRATION.md`](./docs/ARCA_INTEGRATION.md) | WSAA, WSFE, encriptación, validación en caliente |
| [`docs/database/schema.md`](./docs/database/schema.md) | Tablas, enums, vista `tenants_admin` |
| [`docs/database/rpc-functions.md`](./docs/database/rpc-functions.md) | Funciones PostgreSQL |
| [`docs/database/rls-policies.md`](./docs/database/rls-policies.md) | Políticas RLS por tabla |
| [`docs/modules/auth.md`](./docs/modules/auth.md) | Login, onboarding |
| [`docs/modules/customers.md`](./docs/modules/customers.md) | CRUD clientes |
| [`docs/modules/inventory.md`](./docs/modules/inventory.md) | CRUD productos |
| [`docs/modules/pos.md`](./docs/modules/pos.md) | Terminal de ventas, store Zustand |
| [`docs/modules/invoicing.md`](./docs/modules/invoicing.md) | Emisión, NC, email, impresión/PDF |
| [`docs/modules/settings.md`](./docs/modules/settings.md) | Perfil fiscal, logo, POS, credenciales ARCA |
| [`docs/modules/reports.md`](./docs/modules/reports.md) | KPIs y gráficos de facturación |
| [`docs/modules/import.md`](./docs/modules/import.md) | Importación CSV masiva |
| [`docs/modules/superadmin.md`](./docs/modules/superadmin.md) | Panel global, suspensión de cuentas |
| [`docs/guides/local-setup.md`](./docs/guides/local-setup.md) | Setup paso a paso |
| [`docs/guides/supabase-setup.md`](./docs/guides/supabase-setup.md) | Configuración de Supabase desde cero |
| [`docs/guides/add-new-module.md`](./docs/guides/add-new-module.md) | Patrón para agregar un feature nuevo |
| [`docs/decisions/001-zod-default-removal.md`](./docs/decisions/001-zod-default-removal.md) | ADR: por qué no se usa `.default()` en Zod |

---


<div align="center">
Diseñado con rigor técnico para ser el núcleo operativo de cualquier empresa.
<sub>Desarrollado por <a href="https://github.com/Tommyx66"><b>Tomás Zarriello</b></a></sub>
</div>