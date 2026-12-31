-- M3allem canonical schema v1: core domain tables, constraints and RLS.
-- All business state is server-owned. No browser-facing write path for lifecycle,
-- assignments, offers, subscription state, ledger or administrative actions.

CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated;

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name text NOT NULL CHECK (length(btrim(full_name)) BETWEEN 2 AND 120),
  phone_e164 text UNIQUE CHECK (phone_e164 IS NULL OR phone_e164 ~ '^\+[1-9][0-9]{7,14}$'),
  avatar_url text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.trades (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name_ar text NOT NULL,
  name_fr text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.cities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name_ar text NOT NULL,
  name_fr text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.neighborhoods (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  city_id uuid NOT NULL REFERENCES public.cities(id) ON DELETE RESTRICT,
  name_ar text NOT NULL,
  name_fr text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (city_id, name_ar)
);

CREATE TABLE public.artisans (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE REFERENCES public.profiles(id) ON DELETE CASCADE,
  trade_id uuid NOT NULL REFERENCES public.trades(id) ON DELETE RESTRICT,
  city_id uuid NOT NULL REFERENCES public.cities(id) ON DELETE RESTRICT,
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 2 AND 120),
  bio text,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','approved','rejected','suspended')),
  verification_level text NOT NULL DEFAULT 'unverified'
    CHECK (verification_level IN ('unverified','basic','verified')),
  free_leads_remaining integer NOT NULL DEFAULT 5 CHECK (free_leads_remaining BETWEEN 0 AND 5),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.artisan_service_areas (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  artisan_id uuid NOT NULL REFERENCES public.artisans(id) ON DELETE CASCADE,
  city_id uuid NOT NULL REFERENCES public.cities(id) ON DELETE RESTRICT,
  neighborhood_id uuid REFERENCES public.neighborhoods(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (artisan_id, city_id, neighborhood_id)
);

CREATE TABLE public.requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  customer_name text NOT NULL CHECK (length(btrim(customer_name)) BETWEEN 2 AND 120),
  customer_phone_e164 text NOT NULL CHECK (customer_phone_e164 ~ '^\+[1-9][0-9]{7,14}$'),
  trade_id uuid NOT NULL REFERENCES public.trades(id) ON DELETE RESTRICT,
  city_id uuid NOT NULL REFERENCES public.cities(id) ON DELETE RESTRICT,
  neighborhood_id uuid REFERENCES public.neighborhoods(id) ON DELETE RESTRICT,
  description text NOT NULL CHECK (length(btrim(description)) BETWEEN 10 AND 3000),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','verified','offered','accepted','assigned','in_progress','completed','rejected','expired','reassigned','cancelled','unassigned')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (neighborhood_id IS NULL OR city_id IS NOT NULL)
);

CREATE TABLE public.lead_offers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL REFERENCES public.requests(id) ON DELETE RESTRICT,
  artisan_id uuid NOT NULL REFERENCES public.artisans(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'offered'
    CHECK (status IN ('offered','accepted','rejected','expired','cancelled')),
  offered_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '25 minutes'),
  responded_at timestamptz,
  accepted_at timestamptz,
  acceptance_idempotency_key uuid UNIQUE,
  CHECK (expires_at > offered_at),
  CHECK ((status <> 'accepted') OR (accepted_at IS NOT NULL AND responded_at IS NOT NULL)),
  CHECK ((status NOT IN ('rejected','expired','cancelled')) OR responded_at IS NOT NULL),
  UNIQUE (request_id, artisan_id, offered_at)
);

CREATE UNIQUE INDEX lead_offers_one_open_offer_per_request
  ON public.lead_offers(request_id) WHERE status = 'offered';
CREATE INDEX lead_offers_artisan_status_idx ON public.lead_offers(artisan_id, status, expires_at);
CREATE INDEX lead_offers_request_idx ON public.lead_offers(request_id, offered_at DESC);

CREATE TABLE public.assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL REFERENCES public.requests(id) ON DELETE RESTRICT,
  offer_id uuid NOT NULL UNIQUE REFERENCES public.lead_offers(id) ON DELETE RESTRICT,
  artisan_id uuid NOT NULL REFERENCES public.artisans(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'assigned'
    CHECK (status IN ('assigned','in_progress','completed','cancelled','reassigned')),
  assigned_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  CHECK ((status <> 'completed') OR completed_at IS NOT NULL)
);
CREATE UNIQUE INDEX assignments_one_active_per_request
  ON public.assignments(request_id) WHERE status IN ('assigned','in_progress');
CREATE INDEX assignments_artisan_status_idx ON public.assignments(artisan_id, status);

CREATE TABLE public.request_status_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  request_id uuid NOT NULL REFERENCES public.requests(id) ON DELETE RESTRICT,
  old_status text,
  new_status text NOT NULL,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX request_status_history_request_idx ON public.request_status_history(request_id, created_at);

CREATE TABLE public.artisan_status_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  artisan_id uuid NOT NULL REFERENCES public.artisans(id) ON DELETE RESTRICT,
  old_status text,
  new_status text NOT NULL,
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.financial_ledger (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  artisan_id uuid NOT NULL REFERENCES public.artisans(id) ON DELETE RESTRICT,
  request_id uuid REFERENCES public.requests(id) ON DELETE RESTRICT,
  offer_id uuid REFERENCES public.lead_offers(id) ON DELETE RESTRICT,
  event_type text NOT NULL CHECK (event_type IN ('free_lead_consumed','paid_lead_simulated','credit_simulated','subscription_simulated')),
  amount_minor integer NOT NULL DEFAULT 0 CHECK (amount_minor >= 0),
  currency char(3) NOT NULL DEFAULT 'MAD' CHECK (currency = 'MAD'),
  is_simulated boolean NOT NULL DEFAULT true CHECK (is_simulated = true),
  idempotency_key uuid NOT NULL UNIQUE,
  related_ledger_id uuid REFERENCES public.financial_ledger(id) ON DELETE RESTRICT,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((event_type = 'free_lead_consumed' AND amount_minor = 0)
      OR (event_type IN ('paid_lead_simulated','credit_simulated','subscription_simulated')))
);
CREATE INDEX financial_ledger_artisan_created_idx ON public.financial_ledger(artisan_id, created_at DESC);

CREATE TABLE public.subscriptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  artisan_id uuid NOT NULL REFERENCES public.artisans(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','active','expired','cancelled','payment_failed')),
  price_minor integer NOT NULL DEFAULT 19900 CHECK (price_minor = 19900),
  currency char(3) NOT NULL DEFAULT 'MAD' CHECK (currency = 'MAD'),
  starts_at timestamptz,
  ends_at timestamptz,
  provider_reference text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((status <> 'active') OR (starts_at IS NOT NULL AND ends_at = starts_at + interval '30 days'))
);
CREATE INDEX subscriptions_artisan_status_idx ON public.subscriptions(artisan_id, status, ends_at);

CREATE TABLE public.reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL UNIQUE REFERENCES public.requests(id) ON DELETE RESTRICT,
  customer_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  artisan_id uuid NOT NULL REFERENCES public.artisans(id) ON DELETE RESTRICT,
  rating smallint NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment text CHECK (comment IS NULL OR length(comment) <= 2000),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.admin_actions (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  admin_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  action_type text NOT NULL,
  target_type text NOT NULL,
  target_id text NOT NULL,
  reason text NOT NULL CHECK (length(btrim(reason)) >= 5),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(metadata) = 'object'),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.notification_jobs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_user_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
  recipient_phone_e164 text,
  event_type text NOT NULL,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(payload) = 'object'),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','processing','sent','failed','cancelled')),
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  available_at timestamptz NOT NULL DEFAULT now(),
  processed_at timestamptz,
  idempotency_key text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (recipient_user_id IS NOT NULL OR recipient_phone_e164 IS NOT NULL)
);
CREATE INDEX notification_jobs_dispatch_idx ON public.notification_jobs(status, available_at)
  WHERE status IN ('pending','failed');

-- Ledger is append-only: corrections are represented by new credit/adjustment events.
CREATE OR REPLACE FUNCTION app_private.reject_ledger_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'financial_ledger is append-only; create a compensating event instead';
END;
$$;
REVOKE ALL ON FUNCTION app_private.reject_ledger_mutation() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER financial_ledger_append_only
  BEFORE UPDATE OR DELETE ON public.financial_ledger
  FOR EACH ROW EXECUTE FUNCTION app_private.reject_ledger_mutation();

-- Enable RLS on every application table.
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trades ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.neighborhoods ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.artisans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.artisan_service_areas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lead_offers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.request_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.artisan_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_ledger ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_actions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notification_jobs ENABLE ROW LEVEL SECURITY;

-- Explicit grants: reference data is read-only; business writes are narrowly granted.
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT SELECT ON public.trades, public.cities, public.neighborhoods TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.profiles TO authenticated;
GRANT SELECT, INSERT ON public.artisans TO authenticated;
GRANT SELECT ON public.artisan_service_areas, public.lead_offers, public.assignments,
  public.request_status_history, public.artisan_status_history,
  public.financial_ledger, public.subscriptions, public.reviews TO authenticated;
GRANT SELECT, INSERT ON public.requests TO anon, authenticated;
GRANT INSERT ON public.reviews TO authenticated;

-- Profiles: authenticated owner only.
CREATE POLICY profiles_select_own ON public.profiles
  FOR SELECT TO authenticated USING (id = (SELECT auth.uid()));
CREATE POLICY profiles_insert_own ON public.profiles
  FOR INSERT TO authenticated WITH CHECK (id = (SELECT auth.uid()));
CREATE POLICY profiles_update_own ON public.profiles
  FOR UPDATE TO authenticated USING (id = (SELECT auth.uid()))
  WITH CHECK (id = (SELECT auth.uid()));

-- Public reference catalogs.
CREATE POLICY trades_read_active ON public.trades
  FOR SELECT TO anon, authenticated USING (is_active);
CREATE POLICY cities_read_active ON public.cities
  FOR SELECT TO anon, authenticated USING (is_active);
CREATE POLICY neighborhoods_read_active ON public.neighborhoods
  FOR SELECT TO anon, authenticated USING (is_active);

-- Artisan registration can create only a pending profile with the initial free quota.
CREATE POLICY artisans_select_own ON public.artisans
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY artisans_insert_pending_own ON public.artisans
  FOR INSERT TO authenticated WITH CHECK (
    user_id = (SELECT auth.uid())
    AND status = 'pending'
    AND verification_level = 'unverified'
    AND free_leads_remaining = 5
  );
CREATE POLICY artisan_areas_select_own ON public.artisan_service_areas
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.artisans a
      WHERE a.id = artisan_id AND a.user_id = (SELECT auth.uid()))
  );

-- Client requests: guests may submit, signed-in users may submit and read their own.
CREATE POLICY requests_insert_anon ON public.requests
  FOR INSERT TO anon WITH CHECK (customer_user_id IS NULL AND status = 'pending');
CREATE POLICY requests_insert_authenticated ON public.requests
  FOR INSERT TO authenticated WITH CHECK (
    status = 'pending' AND
    (customer_user_id IS NULL OR customer_user_id = (SELECT auth.uid()))
  );
CREATE POLICY requests_select_customer ON public.requests
  FOR SELECT TO authenticated USING (customer_user_id = (SELECT auth.uid()));

-- Offers and assignments are visible only to the artisan or customer involved.
CREATE POLICY offers_select_own_artisan ON public.lead_offers
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.artisans a
      WHERE a.id = artisan_id AND a.user_id = (SELECT auth.uid()))
  );
CREATE POLICY assignments_select_customer ON public.assignments
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.requests r
      WHERE r.id = request_id AND r.customer_user_id = (SELECT auth.uid()))
  );
CREATE POLICY assignments_select_artisan ON public.assignments
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.artisans a
      WHERE a.id = artisan_id AND a.user_id = (SELECT auth.uid()))
  );

CREATE POLICY request_history_select_customer ON public.request_status_history
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.requests r
      WHERE r.id = request_id AND r.customer_user_id = (SELECT auth.uid()))
  );
CREATE POLICY request_history_select_artisan ON public.request_status_history
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.assignments x
      JOIN public.artisans a ON a.id = x.artisan_id
      WHERE x.request_id = request_id AND a.user_id = (SELECT auth.uid()))
  );
CREATE POLICY artisan_history_select_own ON public.artisan_status_history
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.artisans a
      WHERE a.id = artisan_id AND a.user_id = (SELECT auth.uid()))
  );
CREATE POLICY ledger_select_own ON public.financial_ledger
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.artisans a
      WHERE a.id = artisan_id AND a.user_id = (SELECT auth.uid()))
  );
CREATE POLICY subscriptions_select_own ON public.subscriptions
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.artisans a
      WHERE a.id = artisan_id AND a.user_id = (SELECT auth.uid()))
  );
CREATE POLICY reviews_select_customer ON public.reviews
  FOR SELECT TO authenticated USING (customer_user_id = (SELECT auth.uid()));
CREATE POLICY reviews_select_artisan ON public.reviews
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.artisans a
      WHERE a.id = artisan_id AND a.user_id = (SELECT auth.uid()))
  );
CREATE POLICY reviews_insert_completed_customer ON public.reviews
  FOR INSERT TO authenticated WITH CHECK (
    customer_user_id = (SELECT auth.uid())
    AND EXISTS (SELECT 1 FROM public.requests r
      JOIN public.assignments x ON x.request_id = r.id
      WHERE r.id = request_id AND r.customer_user_id = (SELECT auth.uid())
        AND r.status = 'completed' AND x.artisan_id = artisan_id
        AND x.status = 'completed')
  );

-- No client grants or policies for admin_actions and notification_jobs.
