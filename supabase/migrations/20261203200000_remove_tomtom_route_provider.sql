alter table public.staff_go_quotes
  drop constraint if exists staff_go_quotes_route_provider_check;

alter table public.staff_go_quotes
  add constraint staff_go_quotes_route_provider_check
  check (route_provider = any (array['mapbox'::text, 'admin_override'::text]));

do $migration$
declare
  v_definition text;
begin
  if exists (
    select 1 from public.staff_go_quotes where route_provider = 'tomtom'
  ) then
    raise exception 'Legacy TomTom quote rows still exist; preserve historical records and defer this constraint cleanup.';
  end if;

  v_definition := pg_get_functiondef(
    'public.go_staff_go_create_quote(uuid,jsonb,jsonb,text)'::regprocedure
  );

  if position('p_route_provider not in (''tomtom'',''mapbox'',''admin_override'')' in v_definition) = 0 then
    raise exception 'Expected transitional route-provider guard was not found; aborting cleanup safely.';
  end if;

  v_definition := replace(
    v_definition,
    'p_route_provider not in (''tomtom'',''mapbox'',''admin_override'')',
    'p_route_provider not in (''mapbox'',''admin_override'')'
  );

  if position('p_route_provider not in (''mapbox'',''admin_override'')' in v_definition) = 0 then
    raise exception 'Final Mapbox-only route-provider guard replacement failed.';
  end if;

  execute v_definition;
end;
$migration$;
