alter table public.staff_go_quotes
  drop constraint if exists staff_go_quotes_route_provider_check;

alter table public.staff_go_quotes
  add constraint staff_go_quotes_route_provider_check
  check (route_provider = any (array['tomtom'::text, 'mapbox'::text, 'admin_override'::text]));

do $migration$
declare
  v_definition text;
begin
  v_definition := pg_get_functiondef(
    'public.go_staff_go_create_quote(uuid,jsonb,jsonb,text)'::regprocedure
  );

  if position('p_route_provider not in (''tomtom'',''admin_override'')' in v_definition) = 0 then
    raise exception 'Expected legacy route-provider guard was not found; aborting migration safely.';
  end if;

  v_definition := replace(
    v_definition,
    'DEFAULT ''tomtom''::text',
    'DEFAULT ''mapbox''::text'
  );
  v_definition := replace(
    v_definition,
    'p_route_provider not in (''tomtom'',''admin_override'')',
    'p_route_provider not in (''tomtom'',''mapbox'',''admin_override'')'
  );

  if position('DEFAULT ''mapbox''::text' in v_definition) = 0
     or position('p_route_provider not in (''tomtom'',''mapbox'',''admin_override'')' in v_definition) = 0 then
    raise exception 'Mapbox transitional route-provider guard replacement failed; aborting migration safely.';
  end if;

  execute v_definition;
end;
$migration$;
