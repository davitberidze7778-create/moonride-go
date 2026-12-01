-- MOONRIDE GO centralized payments — additive, data-preserving foundation.
-- Does not alter existing rides, payment attempts, wallet balances, tariffs, or feature flags.
-- Bank credentials remain server-side Edge Function secrets and are never stored here.

CREATE TABLE IF NOT EXISTS public.go_payment_intents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ride_id uuid NOT NULL REFERENCES public.go_rides(id) ON DELETE RESTRICT,
  passenger_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  provider text NOT NULL CHECK (provider IN ('bog','tbc')),
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency_code text NOT NULL CHECK (currency_code ~ '^[A-Z]{3}$'),
  status text NOT NULL DEFAULT 'created'
    CHECK (status IN ('created','pending','authorized','succeeded','failed','cancelled','expired','refund_pending','partially_refunded','refunded','disputed')),
  idempotency_key text NOT NULL UNIQUE,
  merchant_order_reference text NOT NULL UNIQUE,
  checkout_url text,
  expires_at timestamptz,
  verified_at timestamptz,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT go_payment_intents_one_open_per_ride UNIQUE (ride_id, provider, idempotency_key)
);

CREATE INDEX IF NOT EXISTS go_payment_intents_passenger_created_idx
  ON public.go_payment_intents(passenger_id, created_at DESC);
CREATE INDEX IF NOT EXISTS go_payment_intents_ride_created_idx
  ON public.go_payment_intents(ride_id, created_at DESC);
CREATE INDEX IF NOT EXISTS go_payment_intents_status_expiry_idx
  ON public.go_payment_intents(status, expires_at);
CREATE UNIQUE INDEX IF NOT EXISTS go_payment_intents_one_open_per_ride_provider
  ON public.go_payment_intents(ride_id, provider)
  WHERE status IN ('created','pending','authorized');

CREATE TABLE IF NOT EXISTS public.go_payment_provider_transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_intent_id uuid NOT NULL REFERENCES public.go_payment_intents(id) ON DELETE RESTRICT,
  provider text NOT NULL CHECK (provider IN ('bog','tbc')),
  provider_payment_id text NOT NULL,
  provider_reference text,
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency_code text NOT NULL CHECK (currency_code ~ '^[A-Z]{3}$'),
  status text NOT NULL CHECK (status IN ('created','pending','authorized','succeeded','failed','cancelled','reversed','disputed')),
  verified_at timestamptz,
  sanitized_metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (provider, provider_payment_id)
);
CREATE INDEX IF NOT EXISTS go_payment_provider_transactions_intent_idx
  ON public.go_payment_provider_transactions(payment_intent_id, created_at DESC);

CREATE TABLE IF NOT EXISTS public.go_payment_webhook_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider text NOT NULL CHECK (provider IN ('bog','tbc')),
  provider_event_id text NOT NULL,
  payload_sha256 text NOT NULL,
  signature_verified boolean NOT NULL DEFAULT false,
  processing_status text NOT NULL DEFAULT 'received'
    CHECK (processing_status IN ('received','verified','processed','ignored','failed')),
  payment_intent_id uuid REFERENCES public.go_payment_intents(id) ON DELETE RESTRICT,
  received_at timestamptz NOT NULL DEFAULT now(),
  processed_at timestamptz,
  sanitized_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  processing_error_code text,
  UNIQUE (provider, provider_event_id)
);
CREATE INDEX IF NOT EXISTS go_payment_webhook_events_received_idx
  ON public.go_payment_webhook_events(received_at DESC);

CREATE TABLE IF NOT EXISTS public.go_payment_refunds (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_intent_id uuid NOT NULL REFERENCES public.go_payment_intents(id) ON DELETE RESTRICT,
  provider_transaction_id uuid REFERENCES public.go_payment_provider_transactions(id) ON DELETE RESTRICT,
  ride_id uuid NOT NULL REFERENCES public.go_rides(id) ON DELETE RESTRICT,
  passenger_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency_code text NOT NULL CHECK (currency_code ~ '^[A-Z]{3}$'),
  reason_code text NOT NULL,
  status text NOT NULL DEFAULT 'requested'
    CHECK (status IN ('requested','pending','succeeded','failed','cancelled')),
  provider_refund_id text,
  requested_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (payment_intent_id, provider_refund_id)
);
CREATE INDEX IF NOT EXISTS go_payment_refunds_passenger_created_idx
  ON public.go_payment_refunds(passenger_id, created_at DESC);

-- Double-entry ledger: every posted journal must contain equal debit and credit totals.
CREATE TABLE IF NOT EXISTS public.go_financial_journals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  source_type text NOT NULL,
  source_id uuid NOT NULL,
  currency_code text NOT NULL CHECK (currency_code ~ '^[A-Z]{3}$'),
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','posted','reversed')),
  description text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  posted_at timestamptz,
  UNIQUE (source_type, source_id)
);
CREATE TABLE IF NOT EXISTS public.go_financial_journal_lines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  journal_id uuid NOT NULL REFERENCES public.go_financial_journals(id) ON DELETE RESTRICT,
  account_code text NOT NULL CHECK (account_code ~ '^[a-z][a-z0-9_.-]{1,79}$'),
  direction text NOT NULL CHECK (direction IN ('debit','credit')),
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency_code text NOT NULL CHECK (currency_code ~ '^[A-Z]{3}$'),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS go_financial_journal_lines_journal_idx
  ON public.go_financial_journal_lines(journal_id);
CREATE INDEX IF NOT EXISTS go_financial_journals_source_idx
  ON public.go_financial_journals(source_type, source_id);

CREATE OR REPLACE FUNCTION public.go_assert_financial_journal_balanced(p_journal_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_debits bigint;
  v_credits bigint;
  v_count integer;
  v_currency_count integer;
BEGIN
  SELECT count(*),
         count(DISTINCT currency_code),
         coalesce(sum(amount_minor) FILTER (WHERE direction='debit'),0),
         coalesce(sum(amount_minor) FILTER (WHERE direction='credit'),0)
    INTO v_count, v_currency_count, v_debits, v_credits
  FROM public.go_financial_journal_lines
  WHERE journal_id=p_journal_id;
  IF v_count < 2 OR v_currency_count <> 1 OR v_debits <> v_credits THEN
    RAISE EXCEPTION 'Financial journal must have at least two lines and balance in one currency';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.go_financial_journals j
    JOIN public.go_financial_journal_lines l ON l.journal_id=j.id
    WHERE j.id=p_journal_id AND j.currency_code<>l.currency_code
  ) THEN
    RAISE EXCEPTION 'Financial journal line currency mismatch';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.go_guard_financial_journal_line()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_journal_id uuid;
  v_status text;
BEGIN
  IF TG_OP='UPDATE' THEN
    RAISE EXCEPTION 'Financial journal lines cannot be updated';
  END IF;
  IF TG_OP='DELETE' THEN
    v_journal_id := OLD.journal_id;
  ELSE
    v_journal_id := NEW.journal_id;
  END IF;
  SELECT status INTO v_status FROM public.go_financial_journals WHERE id=v_journal_id FOR UPDATE;
  IF v_status IS DISTINCT FROM 'draft' THEN
    RAISE EXCEPTION 'Posted financial journal lines are immutable';
  END IF;
  IF TG_OP='DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$;

DROP TRIGGER IF EXISTS trg_go_guard_financial_journal_line ON public.go_financial_journal_lines;
CREATE TRIGGER trg_go_guard_financial_journal_line
BEFORE INSERT OR UPDATE OR DELETE ON public.go_financial_journal_lines
FOR EACH ROW EXECUTE FUNCTION public.go_guard_financial_journal_line();

CREATE OR REPLACE FUNCTION public.go_guard_financial_journal_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $
BEGIN
  IF NEW.status <> 'draft' THEN
    RAISE EXCEPTION 'Financial journals must be created as draft and posted only after balance validation';
  END IF;
  RETURN NEW;
END;
$;

DROP TRIGGER IF EXISTS trg_go_guard_financial_journal_insert ON public.go_financial_journals;
CREATE TRIGGER trg_go_guard_financial_journal_insert
BEFORE INSERT ON public.go_financial_journals
FOR EACH ROW EXECUTE FUNCTION public.go_guard_financial_journal_insert();

CREATE OR REPLACE FUNCTION public.go_guard_financial_journal_status()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF OLD.status='posted' AND NEW IS DISTINCT FROM OLD THEN
    RAISE EXCEPTION 'Posted financial journals are immutable';
  END IF;
  IF OLD.status='draft' AND NEW.status='posted' THEN
    PERFORM public.go_assert_financial_journal_balanced(NEW.id);
    NEW.posted_at := now();
  ELSIF NEW.status NOT IN ('draft','posted','reversed') THEN
    RAISE EXCEPTION 'Invalid financial journal status';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_go_guard_financial_journal_status ON public.go_financial_journals;
CREATE TRIGGER trg_go_guard_financial_journal_status
BEFORE UPDATE ON public.go_financial_journals
FOR EACH ROW EXECUTE FUNCTION public.go_guard_financial_journal_status();

CREATE TABLE IF NOT EXISTS public.go_bank_transfer_reconciliations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bank_code text NOT NULL CHECK (bank_code IN ('bog','tbc')),
  account_alias text NOT NULL,
  statement_transaction_id text NOT NULL,
  payment_reference text NOT NULL,
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency_code text NOT NULL CHECK (currency_code ~ '^[A-Z]{3}$'),
  payer_reference_hash text,
  status text NOT NULL DEFAULT 'unmatched'
    CHECK (status IN ('unmatched','matched','review_required','rejected','refunded')),
  matched_payment_intent_id uuid REFERENCES public.go_payment_intents(id) ON DELETE RESTRICT,
  imported_at timestamptz NOT NULL DEFAULT now(),
  reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  UNIQUE (bank_code, statement_transaction_id)
);
CREATE INDEX IF NOT EXISTS go_bank_transfer_reconciliations_status_idx
  ON public.go_bank_transfer_reconciliations(status, imported_at DESC);

-- Client access is read-only and limited to the passenger's own payment records.
ALTER TABLE public.go_payment_intents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.go_payment_provider_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.go_payment_webhook_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.go_payment_refunds ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.go_financial_journals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.go_financial_journal_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.go_bank_transfer_reconciliations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS go_payment_intents_read_owner_or_admin ON public.go_payment_intents;
CREATE POLICY go_payment_intents_read_owner_or_admin ON public.go_payment_intents
FOR SELECT TO authenticated
USING (passenger_id=(SELECT auth.uid()) OR (SELECT public.is_master_admin()));

DROP POLICY IF EXISTS go_payment_provider_transactions_read_owner_or_admin ON public.go_payment_provider_transactions;
CREATE POLICY go_payment_provider_transactions_read_owner_or_admin ON public.go_payment_provider_transactions
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.go_payment_intents i
    WHERE i.id=payment_intent_id
      AND (i.passenger_id=(SELECT auth.uid()) OR (SELECT public.is_master_admin()))
  )
);

DROP POLICY IF EXISTS go_payment_refunds_read_owner_or_admin ON public.go_payment_refunds;
CREATE POLICY go_payment_refunds_read_owner_or_admin ON public.go_payment_refunds
FOR SELECT TO authenticated
USING (passenger_id=(SELECT auth.uid()) OR (SELECT public.is_master_admin()));

DROP POLICY IF EXISTS go_payment_webhook_events_admin_read ON public.go_payment_webhook_events;
CREATE POLICY go_payment_webhook_events_admin_read ON public.go_payment_webhook_events
FOR SELECT TO authenticated
USING ((SELECT public.is_master_admin()));

DROP POLICY IF EXISTS go_financial_journals_admin_read ON public.go_financial_journals;
CREATE POLICY go_financial_journals_admin_read ON public.go_financial_journals
FOR SELECT TO authenticated
USING ((SELECT public.is_master_admin()));

DROP POLICY IF EXISTS go_financial_journal_lines_admin_read ON public.go_financial_journal_lines;
CREATE POLICY go_financial_journal_lines_admin_read ON public.go_financial_journal_lines
FOR SELECT TO authenticated
USING ((SELECT public.is_master_admin()));

DROP POLICY IF EXISTS go_bank_transfer_reconciliations_admin_read ON public.go_bank_transfer_reconciliations;
CREATE POLICY go_bank_transfer_reconciliations_admin_read ON public.go_bank_transfer_reconciliations
FOR SELECT TO authenticated
USING ((SELECT public.is_master_admin()));

GRANT SELECT ON public.go_payment_intents, public.go_payment_provider_transactions,
  public.go_payment_refunds, public.go_payment_webhook_events,
  public.go_financial_journals, public.go_financial_journal_lines,
  public.go_bank_transfer_reconciliations TO authenticated;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.go_payment_intents,
  public.go_payment_provider_transactions, public.go_payment_webhook_events,
  public.go_payment_refunds, public.go_financial_journals,
  public.go_financial_journal_lines, public.go_bank_transfer_reconciliations
  FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.go_assert_financial_journal_balanced(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.go_guard_financial_journal_line() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.go_guard_financial_journal_insert() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.go_guard_financial_journal_status() FROM PUBLIC, anon, authenticated;
