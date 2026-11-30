-- MOONRIDE GO: Safety SOS + Support Center
-- DRAFT ONLY: review this file and apply through Supabase SQL Editor after approval.
-- No production database was changed by adding this draft.

begin;

create table if not exists public.go_sos_alerts (
  id uuid primary key default gen_random_uuid(),
  reporter_user_id uuid not null references public.profiles(id) on delete restrict,
  reporter_role text not null check (reporter_role in ('passenger','driver')),
  ride_id uuid references public.go_rides(id) on delete set null,
  latitude double precision,
  longitude double precision,
  note text,
  status text not null default 'open'
    check (status in ('open','acknowledged','resolved')),
  acknowledged_by uuid references public.profiles(id) on delete set null,
  acknowledged_at timestamptz,
  resolved_by uuid references public.profiles(id) on delete set null,
  resolved_at timestamptz,
  resolution_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint go_sos_alerts_coordinates_pair check (
    (latitude is null and longitude is null) or
    (latitude between -90 and 90 and longitude between -180 and 180)
  ),
  constraint go_sos_alerts_note_length check (note is null or char_length(note) <= 1000),
  constraint go_sos_alerts_resolution_length check (resolution_note is null or char_length(resolution_note) <= 1000)
);

create index if not exists go_sos_alerts_created_idx
  on public.go_sos_alerts (created_at desc);
create index if not exists go_sos_alerts_status_created_idx
  on public.go_sos_alerts (status, created_at desc);
create index if not exists go_sos_alerts_reporter_created_idx
  on public.go_sos_alerts (reporter_user_id, created_at desc);
create index if not exists go_sos_alerts_ride_idx
  on public.go_sos_alerts (ride_id) where ride_id is not null;

create table if not exists public.go_support_tickets (
  id uuid primary key default gen_random_uuid(),
  opened_by uuid not null references public.profiles(id) on delete restrict,
  opened_by_role text not null check (opened_by_role in ('passenger','driver')),
  ride_id uuid references public.go_rides(id) on delete set null,
  category text not null check (category in ('ride','payment','account','driver','safety','other')),
  subject text not null check (char_length(btrim(subject)) between 3 and 160),
  status text not null default 'open'
    check (status in ('open','waiting_for_support','waiting_for_user','resolved','closed')),
  priority text not null default 'normal'
    check (priority in ('normal','urgent')),
  assigned_to uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_message_at timestamptz not null default now(),
  closed_at timestamptz,
);

create index if not exists go_support_tickets_opened_by_idx
  on public.go_support_tickets (opened_by, last_message_at desc);
create index if not exists go_support_tickets_status_idx
  on public.go_support_tickets (status, priority, last_message_at desc);

create table if not exists public.go_support_messages (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.go_support_tickets(id) on delete cascade,
  sender_user_id uuid not null references public.profiles(id) on delete restrict,
  sender_role text not null check (sender_role in ('passenger','driver','master_admin')),
  body text not null check (char_length(btrim(body)) between 1 and 5000),
  created_at timestamptz not null default now()
);

create index if not exists go_support_messages_ticket_created_idx
  on public.go_support_messages (ticket_id, created_at);

alter table public.go_sos_alerts enable row level security;
alter table public.go_support_tickets enable row level security;
alter table public.go_support_messages enable row level security;

drop policy if exists go_sos_alerts_read_own_or_master on public.go_sos_alerts;
create policy go_sos_alerts_read_own_or_master
  on public.go_sos_alerts for select to authenticated
  using (reporter_user_id = (select auth.uid()) or public.is_master_admin());

drop policy if exists go_support_tickets_read_own_or_master on public.go_support_tickets;
create policy go_support_tickets_read_own_or_master
  on public.go_support_tickets for select to authenticated
  using (opened_by = (select auth.uid()) or public.is_master_admin());

drop policy if exists go_support_messages_read_ticket_participant on public.go_support_messages;
create policy go_support_messages_read_ticket_participant
  on public.go_support_messages for select to authenticated
  using (
    exists (
      select 1
      from public.go_support_tickets t
      where t.id = ticket_id
        and (t.opened_by = (select auth.uid()) or public.is_master_admin())
    )
  );

revoke all on public.go_sos_alerts from anon, authenticated;
revoke all on public.go_support_tickets from anon, authenticated;
revoke all on public.go_support_messages from anon, authenticated;
grant select on public.go_sos_alerts, public.go_support_tickets, public.go_support_messages to authenticated;

create or replace function public.go_create_sos_alert(
  p_ride_id uuid default null,
  p_latitude double precision default null,
  p_longitude double precision default null,
  p_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_role text;
  v_status text;
  v_alert_id uuid;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select p.role into v_role
  from public.profiles p
  where p.id = v_uid and p.account_status = 'active';

  if v_role is null or v_role not in ('passenger','driver') then
    raise exception 'Active passenger or driver account required' using errcode = '42501';
  end if;

  if not public.go_is_feature_enabled('safety.sos') then
    raise exception 'SOS is currently disabled by MASTER ADMIN';
  end if;

  if (p_latitude is null) <> (p_longitude is null)
     or (p_latitude is not null and (p_latitude < -90 or p_latitude > 90))
     or (p_longitude is not null and (p_longitude < -180 or p_longitude > 180)) then
    raise exception 'Invalid GPS coordinates';
  end if;

  if p_ride_id is not null then
    select r.status into v_status
    from public.go_rides r
    where r.id = p_ride_id
      and (r.passenger_id = v_uid or r.driver_user_id = v_uid)
    for update;

    if not found then
      raise exception 'Ride is not associated with this account' using errcode = '42501';
    end if;

    if v_status not in ('requested','dispatching','accepted','driver_arriving','arrived','in_progress') then
      raise exception 'SOS ride reference must be an active ride';
    end if;
  end if;

  if char_length(coalesce(p_note,'')) > 1000 then
    raise exception 'SOS note is too long';
  end if;

  insert into public.go_sos_alerts (
    reporter_user_id, reporter_role, ride_id, latitude, longitude, note
  ) values (
    v_uid, v_role, p_ride_id, p_latitude, p_longitude,
    nullif(btrim(coalesce(p_note,'')), '')
  )
  returning id into v_alert_id;

  return v_alert_id;
end;
$function$;

create or replace function public.go_create_support_ticket(
  p_category text,
  p_subject text,
  p_message text,
  p_ride_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_role text;
  v_ticket_id uuid;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select p.role into v_role
  from public.profiles p
  where p.id = v_uid and p.account_status = 'active';

  if v_role is null or v_role not in ('passenger','driver') then
    raise exception 'Active passenger or driver account required' using errcode = '42501';
  end if;

  if p_category is null or p_category not in ('ride','payment','account','driver','safety','other')
     or char_length(btrim(coalesce(p_subject,''))) not between 3 and 160
     or char_length(btrim(coalesce(p_message,''))) not between 1 and 5000 then
    raise exception 'Ticket category, subject or message is invalid';
  end if;

  if p_ride_id is not null and not exists (
    select 1 from public.go_rides r
    where r.id = p_ride_id and (r.passenger_id = v_uid or r.driver_user_id = v_uid)
  ) then
    raise exception 'Ride is not associated with this account' using errcode = '42501';
  end if;

  insert into public.go_support_tickets (
    opened_by, opened_by_role, ride_id, category, subject, priority
  ) values (
    v_uid, v_role, p_ride_id, p_category, btrim(p_subject),
    case when p_category = 'safety' then 'urgent' else 'normal' end
  ) returning id into v_ticket_id;

  insert into public.go_support_messages (ticket_id, sender_user_id, sender_role, body)
  values (v_ticket_id, v_uid, v_role, btrim(p_message));

  return v_ticket_id;
end;
$function$;

create or replace function public.go_add_support_message(
  p_ticket_id uuid,
  p_message text,
  p_resolve boolean default false
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_role text;
  v_owner uuid;
  v_status text;
  v_message_id uuid;
  v_next_status text;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select p.role into v_role
  from public.profiles p
  where p.id = v_uid and p.account_status = 'active';

  if v_role is null or v_role not in ('passenger','driver','master_admin') then
    raise exception 'Active account required' using errcode = '42501';
  end if;

  if char_length(btrim(coalesce(p_message,''))) not between 1 and 5000 then
    raise exception 'Message must contain between 1 and 5000 characters';
  end if;

  select t.opened_by, t.status into v_owner, v_status
  from public.go_support_tickets t
  where t.id = p_ticket_id
  for update;

  if not found then
    raise exception 'Support ticket not found';
  end if;

  if v_role <> 'master_admin' and v_owner <> v_uid then
    raise exception 'Support ticket belongs to another account' using errcode = '42501';
  end if;

  if v_status = 'closed' then
    raise exception 'This support ticket is closed';
  end if;

  if v_role = 'master_admin' then
    v_next_status := case when p_resolve then 'resolved' else 'waiting_for_user' end;
  else
    v_next_status := 'waiting_for_support';
  end if;

  insert into public.go_support_messages (ticket_id, sender_user_id, sender_role, body)
  values (p_ticket_id, v_uid, v_role, btrim(p_message))
  returning id into v_message_id;

  update public.go_support_tickets
  set status = v_next_status,
      updated_at = now(),
      last_message_at = now(),
      closed_at = case when v_next_status = 'resolved' then now() else null end
  where id = p_ticket_id;

  return v_message_id;
end;
$function$;

create or replace function public.go_admin_set_sos_status(
  p_alert_id uuid,
  p_status text,
  p_resolution_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_old_status text;
begin
  if v_uid is null or not public.is_master_admin() then
    raise exception 'MASTER ADMIN required' using errcode = '42501';
  end if;

  if p_status not in ('acknowledged','resolved') then
    raise exception 'Invalid SOS status';
  end if;
  if char_length(coalesce(p_resolution_note,'')) > 1000 then
    raise exception 'Resolution note is too long';
  end if;

  select status into v_old_status
  from public.go_sos_alerts
  where id = p_alert_id
  for update;
  if not found then
    raise exception 'SOS alert not found';
  end if;

  update public.go_sos_alerts
  set status = p_status,
      acknowledged_by = case when p_status = 'acknowledged' then v_uid else acknowledged_by end,
      acknowledged_at = case when p_status = 'acknowledged' then coalesce(acknowledged_at, now()) else acknowledged_at end,
      resolved_by = case when p_status = 'resolved' then v_uid else resolved_by end,
      resolved_at = case when p_status = 'resolved' then now() else resolved_at end,
      resolution_note = case when p_status = 'resolved' then nullif(btrim(coalesce(p_resolution_note,'')), '') else resolution_note end,
      updated_at = now()
  where id = p_alert_id;

  return jsonb_build_object('alert_id',p_alert_id,'old_status',v_old_status,'new_status',p_status);
end;
$function$;

revoke all on function public.go_create_sos_alert(uuid,double precision,double precision,text) from public, anon;
revoke all on function public.go_create_support_ticket(text,text,text,uuid) from public, anon;
revoke all on function public.go_add_support_message(uuid,text,boolean) from public, anon;
revoke all on function public.go_admin_set_sos_status(uuid,text,text) from public, anon;
grant execute on function public.go_create_sos_alert(uuid,double precision,double precision,text) to authenticated;
grant execute on function public.go_create_support_ticket(text,text,text,uuid) to authenticated;
grant execute on function public.go_add_support_message(uuid,text,boolean) to authenticated;
grant execute on function public.go_admin_set_sos_status(uuid,text,text) to authenticated;

-- Realtime publication is optional in the draft and guarded against duplicate entries.
do $publication$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'go_sos_alerts'
    ) then
      execute 'alter publication supabase_realtime add table public.go_sos_alerts';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'go_support_tickets'
    ) then
      execute 'alter publication supabase_realtime add table public.go_support_tickets';
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'go_support_messages'
    ) then
      execute 'alter publication supabase_realtime add table public.go_support_messages';
    end if;
  end if;
end
$publication$;

commit;
