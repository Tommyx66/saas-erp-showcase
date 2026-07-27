-- =============================================
-- MIGRATION 001: Schema Inicial
-- Tablas: tenants, tenant_users, customers, products, orders, order_items
-- Enums: afip_condition_type, order_status, user_role
-- =============================================

-- ENUMS
CREATE TYPE public.afip_condition_type AS ENUM (
  'Consumidor Final',
  'Monotributo',
  'Responsable Inscripto',
  'Exento'
);

CREATE TYPE public.order_status AS ENUM (
  'draft',
  'pending',
  'completed',
  'cancelled'
);

CREATE TYPE public.user_role AS ENUM (
  'owner',
  'admin',
  'member'
);

-- TENANTS
CREATE TABLE public.tenants (
  id         uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  name       text NOT NULL,
  slug       text NOT NULL UNIQUE,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- TENANT_USERS
CREATE TABLE public.tenant_users (
  id         uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id    uuid NOT NULL REFERENCES auth.users(id),
  tenant_id  uuid NOT NULL REFERENCES public.tenants(id),
  role       public.user_role NOT NULL DEFAULT 'member',
  created_at timestamptz DEFAULT now(),
  UNIQUE(user_id, tenant_id)
);

-- CUSTOMERS
CREATE TABLE public.customers (
  id              uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  tenant_id       uuid NOT NULL REFERENCES public.tenants(id),
  name            text NOT NULL,
  email           text,
  phone           text,
  cuit            text,
  afip_condition  public.afip_condition_type,
  address         text,
  created_at      timestamptz DEFAULT now(),
  updated_at      timestamptz DEFAULT now()
);

-- PRODUCTS
CREATE TABLE public.products (
  id         uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  tenant_id  uuid NOT NULL REFERENCES public.tenants(id),
  name       text NOT NULL,
  code       text,
  price      numeric NOT NULL CHECK (price > 0),
  cost       numeric CHECK (cost >= 0),
  stock      integer DEFAULT 0 CHECK (stock >= 0),
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  UNIQUE(tenant_id, code)
);

-- ORDERS
CREATE TABLE public.orders (
  id           uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  tenant_id    uuid NOT NULL REFERENCES public.tenants(id),
  customer_id  uuid REFERENCES public.customers(id),
  user_id      uuid REFERENCES auth.users(id),
  status       public.order_status NOT NULL DEFAULT 'draft',
  total_amount numeric DEFAULT 0,
  created_at   timestamptz DEFAULT now(),
  updated_at   timestamptz DEFAULT now()
);

-- ORDER_ITEMS
CREATE TABLE public.order_items (
  id         uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  tenant_id  uuid NOT NULL REFERENCES public.tenants(id),
  order_id   uuid NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  product_id uuid REFERENCES public.products(id),
  quantity   integer NOT NULL CHECK (quantity > 0),
  unit_price numeric NOT NULL CHECK (unit_price >= 0)
);

-- RLS
ALTER
