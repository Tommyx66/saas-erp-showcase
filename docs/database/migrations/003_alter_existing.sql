-- =============================================
-- MIGRATION 003: Alteraciones a Tablas Existentes
-- Prepara las tablas de Etapa 1-2 para facturación
-- =============================================

-- TENANTS: Agregar datos fiscales de la empresa
ALTER TABLE public.tenants ADD COLUMN IF NOT EXISTS cuit            text;
ALTER TABLE public.tenants ADD COLUMN IF NOT EXISTS legal_name      text;
ALTER TABLE public.tenants ADD COLUMN IF NOT EXISTS afip_condition  public.afip_condition_type;
ALTER TABLE public.tenants ADD COLUMN IF NOT EXISTS address         text;
ALTER TABLE public.tenants ADD COLUMN IF NOT EXISTS iibb            text;
ALTER TABLE public.tenants ADD COLUMN IF NOT EXISTS start_date      date;
ALTER TABLE public.tenants ADD COLUMN IF NOT EXISTS logo_url        text;

-- CUSTOMERS: Agregar DNI y soft delete
ALTER TABLE public.customers ADD COLUMN IF NOT EXISTS dni        text;
ALTER TABLE public.customers ADD COLUMN IF NOT EXISTS is_active  boolean DEFAULT true;

-- PRODUCTS: Agregar IVA, descripción y soft delete
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS iva_rate    numeric DEFAULT 21
  CHECK (iva_rate IN (0, 2.5, 5, 10.5, 21, 27));
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS description text;
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS is_active   boolean DEFAULT true;

-- ORDERS: Agregar notas
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS notes text;