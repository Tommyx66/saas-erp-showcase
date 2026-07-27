-- =============================================
-- MIGRATION 002: Tablas de Facturación Electrónica
-- Tablas: points_of_sale, invoices, invoice_items
-- Enums: invoice_type, invoice_status
-- =============================================

-- ENUMS
CREATE TYPE public.invoice_type AS ENUM (
  'Factura A',
  'Factura B',
  'Factura C',
  'Nota Crédito A',
  'Nota Crédito B',
  'Nota Crédito C',
  'Remito X'
);

CREATE TYPE public.invoice_status AS ENUM (
  'draft',
  'issued',
  'cancelled',
  'rejected'
);

-- UNIQUE COMPUESTOS (necesarios para FKs compuestas en invoices)
ALTER TABLE public.customers ADD CONSTRAINT customers_id_tenant_unique UNIQUE (id, tenant_id);
ALTER TABLE public.orders ADD CONSTRAINT orders_id_tenant_unique UNIQUE (id, tenant_id);

-- POINTS OF SALE
CREATE TABLE public.points_of_sale (
  id          uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  tenant_id   uuid NOT NULL REFERENCES public.tenants(id),
  number      integer NOT NULL CHECK (number BETWEEN 1 AND 99999),
  description text,
  is_active   boolean DEFAULT true,
  created_at  timestamptz DEFAULT now(),
  UNIQUE(tenant_id, number)
);

-- INVOICES
CREATE TABLE public.invoices (
  id                uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  tenant_id         uuid NOT NULL REFERENCES public.tenants(id),
  customer_id       uuid NOT NULL,
  order_id          uuid,
  user_id           uuid NOT NULL REFERENCES auth.users(id),
  point_of_sale_id  uuid NOT NULL REFERENCES public.points_of_sale(id),
  invoice_type      public.invoice_type NOT NULL,
  invoice_number    bigint,
  status            public.invoice_status DEFAULT 'draft',
  cae               text,
  cae_expiration    date,
  afip_response     jsonb,
  subtotal          numeric DEFAULT 0,
  tax_amount        numeric DEFAULT 0,
  total_amount      numeric DEFAULT 0,
  issue_date        date DEFAULT CURRENT_DATE,
  pdf_url           text,
  notes             text,
  created_at        timestamptz DEFAULT now(),
  updated_at        timestamptz DEFAULT now(),
  -- FK compuestas para garantizar aislamiento
  FOREIGN KEY (customer_id, tenant_id) REFERENCES public.customers(id, tenant_id),
  FOREIGN KEY (order_id, tenant_id) REFERENCES public.orders(id, tenant_id)
);

-- INVOICE_ITEMS
CREATE TABLE public.invoice_items (
  id          uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  invoice_id  uuid NOT NULL REFERENCES public.invoices(id) ON DELETE CASCADE,
  tenant_id   uuid NOT NULL REFERENCES public.tenants(id),
  product_id  uuid REFERENCES public.products(id),
  description text NOT NULL,
  quantity    numeric NOT NULL CHECK (quantity > 0),
  unit_price  numeric NOT NULL CHECK (unit_price >= 0),
  iva_rate    numeric DEFAULT 21 CHECK (iva_rate IN (0, 2.5, 5, 10.5, 21, 27)),
  iva_amount  numeric DEFAULT 0,
  subtotal    numeric DEFAULT 0
);

-- INDEXES
CREATE INDEX idx_invoices_tenant ON public.invoices(tenant_id);
CREATE INDEX idx_invoices_customer ON public.invoices(customer_id);
CREATE INDEX idx_invoices_status ON public.invoices(status);
CREATE INDEX idx_invoices_issue_date ON public.invoices(issue_date);
CREATE INDEX idx_invoice_items_invoice ON public.invoice_items(invoice_id);

-- RLS
ALTER TABLE public.points_of_sale ENABLE ROW LEVEL SECURITY;
CREATE POLICY "tenant_isolation_points_of_sale" ON public.points_of_sale FOR ALL
  USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
  WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);

ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
CREATE POLICY "tenant_isolation_invoices" ON public.invoices FOR ALL
  USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
  WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);

ALTER TABLE public.invoice_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY "tenant_isolation_invoice_items" ON public.invoice_items FOR ALL
  USING (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid)
  WITH CHECK (tenant_id = (auth.jwt() ->> 'tenant_id')::uuid);