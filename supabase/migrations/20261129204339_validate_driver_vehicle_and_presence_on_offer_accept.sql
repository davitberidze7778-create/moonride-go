CREATE OR REPLACE FUNCTION public.go_respond_driver_offer(p_offer_id uuid, p_accept boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_uid uuid:=auth.uid(); v_offer public.go_driver_offers%ROWTYPE; v_ride public.go_rides%ROWTYPE; v_vehicle_id uuid;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_offer FROM public.go_driver_offers WHERE id=p_offer_id AND driver_user_id=v_uid;
 IF NOT FOUND THEN RAISE EXCEPTION 'Offer not found' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_ride FROM public.go_rides WHERE id=v_offer.ride_id FOR UPDATE;
 SELECT * INTO v_offer FROM public.go_driver_offers WHERE id=p_offer_id AND driver_user_id=v_uid FOR UPDATE;
 IF v_offer.status<>'sent' OR v_offer.expires_at<=now() THEN
  UPDATE public.go_driver_offers SET status='expired',responded_at=now() WHERE id=p_offer_id AND status='sent';
  RETURN jsonb_build_object('accepted',false,'reason','Offer expired');
 END IF;
 IF NOT p_accept THEN
  UPDATE public.go_driver_offers SET status='rejected',responded_at=now() WHERE id=p_offer_id;
  INSERT INTO public.go_ride_events(ride_id,actor_user_id,actor_role,event_type,note) VALUES(v_ride.id,v_uid,'driver','driver.offer_rejected','Driver declined the offer');
  RETURN jsonb_build_object('accepted',false,'status','rejected');
 END IF;
 IF v_ride.driver_user_id IS NOT NULL OR v_ride.status NOT IN ('requested','dispatching') THEN
  UPDATE public.go_driver_offers SET status='cancelled',responded_at=now() WHERE id=p_offer_id;
  RETURN jsonb_build_object('accepted',false,'reason','Another driver already accepted this ride');
 END IF;
 IF NOT EXISTS(
  SELECT 1
  FROM public.driver_profiles dp
  JOIN public.profiles pr ON pr.id=dp.user_id
  WHERE dp.user_id=v_uid
    AND dp.approval_status='approved'
    AND dp.work_city_id=v_ride.city_id
    AND pr.role='driver'
    AND pr.account_status='active'
 ) THEN
  RAISE EXCEPTION 'Active approved driver for this ride city required' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS(
  SELECT 1 FROM public.driver_live_locations ll
  WHERE ll.driver_user_id=v_uid
    AND ll.is_online=true
    AND ll.location IS NOT NULL
    AND ll.updated_at>=now()-interval '90 seconds'
 ) THEN
  RAISE EXCEPTION 'Driver must be online with a fresh GPS location';
 END IF;
 SELECT vv.id INTO v_vehicle_id
 FROM public.vehicles vv
 WHERE vv.owner_user_id=v_uid
   AND vv.approval_status='approved'
   AND vv.category_code=v_ride.category_code
   AND (v_offer.vehicle_id IS NULL OR vv.id=v_offer.vehicle_id)
 ORDER BY vv.updated_at DESC
 LIMIT 1;
 IF v_vehicle_id IS NULL THEN
  RAISE EXCEPTION 'An approved vehicle matching this ride category is required';
 END IF;
 UPDATE public.go_driver_offers
 SET status='accepted',vehicle_id=v_vehicle_id,responded_at=now()
 WHERE id=p_offer_id;
 UPDATE public.go_driver_offers
 SET status='cancelled',responded_at=now()
 WHERE ride_id=v_ride.id AND id<>p_offer_id AND status='sent';
 UPDATE public.go_rides
 SET driver_user_id=v_uid,vehicle_id=v_vehicle_id,status='accepted',
     accepted_at=now(),updated_at=now()
 WHERE id=v_ride.id;
 INSERT INTO public.go_ride_events(ride_id,actor_user_id,actor_role,event_type,old_status,new_status,note)
 VALUES(v_ride.id,v_uid,'driver','driver.accepted',v_ride.status,'accepted','Driver accepted the ride');
 RETURN jsonb_build_object('accepted',true,'ride_id',v_ride.id,'status','accepted');
END $function$
