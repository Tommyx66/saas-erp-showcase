# Guía: Deploy a Producción

> **Estado:** 🔜 Esta guía se completará en la Fase 4 del proyecto.

---

## Notas Preliminares

Según el contrato, la infraestructura es responsabilidad del cliente. El desarrollo no incluye costos de hosting ni servidores.

## Stack de Deploy Recomendado

| Componente | Recomendación | Alternativa |
|-----------|---------------|-------------|
| **Next.js** | Vercel | Railway, Fly.io, VPS con Docker |
| **Base de datos** | Supabase (ya configurado) | — |
| **Dominio** | Proveedor del cliente | — |

## Checklist Pre-Deploy

- [ ] Supabase en modo producción (confirm email habilitado)
- [ ] Variables de entorno configuradas en el hosting
- [ ] `npm run build` pasa sin errores
- [ ] RLS verificado en todas las tablas
- [ ] Certificados AFIP (si aplica Opción A)
- [ ] Backup de base de datos configurado
- [ ] Dominio apuntando al hosting

## Variables de Entorno en Producción

```env
NEXT_PUBLIC_SUPABASE_URL=https://tu-proyecto.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=eyJ...
```

---

*Detalle completo a documentar cuando se inicie la etapa de deploy.*