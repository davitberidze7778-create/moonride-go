CREATE OR REPLACE FUNCTION public.go_update_ride_status(
  p_ride_id uuid,
  p_new_status text,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_ride public.go_rides%ROWTYPE;
  v_role text;
  v_refund_amount numeric(14,2) := 0;
  v_wallet_before numeric(14,2);
  v_wallet_after numeric(14,2);
  v_refund_applied boolean := false;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT role INTO v_role FROM public.profiles WHERE id = v_uid;
  SELECT * INTO v_ride FROM public.go_rides WHERE id = p_ride_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Ride not found'; END IF;

  IF v_ride.driver_user_id = v_uid THEN
    IF NOT (
      (v_ride.status = 'accepted' AND p_new_status = 'driver_arriving')
      OR (v_ride.status = 'driver_arriving' AND p_new_status = 'arrived')
      OR (v_ride.status = 'arrived' AND p_new_status = 'in_progress')
      OR (v_ride.status = 'in_progress' AND p_new_status = 'completed')
    ) THEN
      RAISE EXCEPTION 'Invalid driver ride-state transition';
    END IF;
  ELSIF v_ride.passenger_id = v_uid THEN
    IF p_new_status <> 'cancelled'
       OR v_ride.status NOT IN ('requested', 'dispatching', 'accepted', 'driver_arriving') THEN
      RAISE EXCEPTION 'Passenger cannot apply this ride-state transition';
    END IF;
  ELSIF coalesce(v_role, '') = 'master_admin' AND public.is_master_admin() THEN
    IF p_new_status <> 'cancelled' THEN
      RAISE EXCEPTION 'Admin can only cancel a ride through this action';
    END IF;
  ELSE
    RAISE EXCEPTION 'Not authorized for this ride' USING ERRCODE = '42501';
  END IF;

  UPDATE public.go_rides
  SET status = p_new_status,
      arrived_at = CASE WHEN p_new_status = 'arrived' THEN now() ELSE arrived_at END,
      started_at = CASE WHEN p_new_status = 'in_progress' THEN now() ELSE started_at END,
      completed_at = CASE WHEN p_new_status = 'completed' THEN now() ELSE completed_at END,
      cancelled_at = CASE WHEN p_new_status = 'cancelled' THEN now() ELSE cancelled_at END,
      cancelled_by = CASE WHEN p_new_status = 'cancelled' THEN v_uid ELSE cancelled_by END,
      cancellation_reason = CASE WHEN p_new_status = 'cancelled'
        THEN nullif(btrim(coalesce(p_note, '')), '') ELSE cancellation_reason END,
      updated_at = now()
  WHERE id = p_ride_id;

  IF p_new_status = 'cancelled'
     AND v_ride.payment_method = 'wallet'
     AND v_ride.payment_status = 'paid' THEN
    v_refund_amount := greatest(coalesce(v_ride.fare_amount, 0), 0);

    IF v_refund_amount > 0
       AND NOT EXISTS (
         SELECT 1 FROM public.go_wallet_transactions t
         WHERE t.transaction_type = 'ride_refund'
           AND t.source_id = p_ride_id
       ) THEN
      SELECT balance INTO v_wallet_before
      FROM public.go_wallet_accounts
      WHERE user_id = v_ride.passenger_id
        AND currency_code = v_ride.currency_code
      FOR UPDATE;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Wallet account is missing; cancellation refund cannot be completed';
      END IF;

      UPDATE public.go_wallet_accounts
      SET balance = balance + v_refund_amount, updated_at = now()
      WHERE user_id = v_ride.passenger_id
        AND currency_code = v_ride.currency_code
      RETURNING balance INTO v_wallet_after;

      INSERT INTO public.go_wallet_transactions(
        user_id, currency_code, direction, transaction_type, amount,
        balance_before, balance_after, ride_id, source_type, source_id,
        note, created_by
      )
      VALUES (
        v_ride.passenger_id, v_ride.currency_code, 'credit', 'ride_refund',
        v_refund_amount, v_wallet_before, v_wallet_after, p_ride_id,
        'ride', p_ride_id, 'Full wallet refund for cancelled MOONRIDE ride', v_uid
      );

      v_refund_applied := true;
    END IF;

    UPDATE public.go_rides
    SET payment_status = 'refunded', updated_at = now()
    WHERE id = p_ride_id;
  END IF;

  INSERT INTO public.go_ride_events(
    ride_id, actor_user_id, actor_role, event_type,
    old_status, new_status, note, metadata
  )
  VALUES (
    p_ride_id,
    v_uid,
    CASE
      WHEN v_role = 'master_admin' THEN 'master_admin'
      WHEN v_ride.driver_user_id = v_uid THEN 'driver'
      ELSE 'passenger'
    END,
    'ride.status_changed',
    v_ride.status,
    p_new_status,
    nullif(btrim(coalesce(p_note, '')), ''),
    jsonb_build_object(
      'wallet_refund_amount', v_refund_amount,
      'wallet_refund_applied', v_refund_applied
    )
  );

  IF p_new_status = 'cancelled' THEN
    UPDATE public.go_driver_offers
    SET status = 'cancelled', responded_at = now()
    WHERE ride_id = p_ride_id AND status = 'sent';
  END IF;

  RETURN jsonb_build_object(
    'ride_id', p_ride_id,
    'old_status', v_ride.status,
    'new_status', p_new_status,
    'wallet_refund_amount', v_refund_amount,
    'wallet_refund_applied', v_refund_applied
  );
END;
$function$;
