-- MOONRIDE GO ride ratings — draft migration
-- Apply only after review in a staging Supabase project.
begin;

create table if not exists public.go_ride_ratings (
  id uuid primary key default gen_random_uuid(),
  ride_id uuid not null references public.go_rides(id) on delete restrict,
  author_user_id uuid not null references auth.users(id) on delete restrict,
  author_role text not null check (author_role in ('passenger','driver')),
  rated_user_id uuid not null references auth.users(id) on delete restrict,
  rating smallint not null check (rating between 1 and 5),
  comment text check (comment is null or char_length(comment) <= 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint go_ride_ratings_unique_author unique (ride_id, author_user_id),
  constraint go_ride_ratings_no_self check (author_user_id <> rated_user_id)
);

create index if not exists go_ride_ratings_rated_user_created_idx
  on public.go_ride_ratings (rated_user_id, created_at desc);
create index if not exists go_ride_ratings_ride_idx
  on public.go_ride_ratings (ride_id);

alter table public.go_ride_ratings enable row level security;
revoke all on public.go_ride_ratings from anon, authenticated;
grant select on public.go_ride_ratings to authenticated;

drop policy if exists go_ride_ratings_participant_read on public.go_ride_ratings;
create policy go_ride_ratings_participant_read
on public.go_ride_ratings for select to authenticated
using (
  author_user_id = auth.uid()
  or rated_user_id = auth.uid()
  or public.is_master_admin()
);

create or replace function public.go_submit_ride_rating(
  p_ride_id uuid,
  p_rating integer,
  p_comment text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  v_actor uuid := auth.uid();
  v_role text;
  v_ride public.go_rides%rowtype;
  v_target uuid;
  v_rating_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_ride_id is null or p_rating is null or p_rating < 1 or p_rating > 5 then
    raise exception 'Ride and rating 1..5 are required' using errcode = '22023';
  end if;
  if p_comment is not null and char_length(p_comment) > 1000 then
    raise exception 'Comment is too long' using errcode = '22023';
  end if;

  select role into v_role from public.profiles where id = v_actor;
  if v_role is null or v_role not in ('passenger','driver') then
    raise exception 'Only passenger or driver can rate a ride' using errcode = '42501';
  end if;

  select * into v_ride from public.go_rides where id = p_ride_id for share;
  if not found then
    raise exception 'Ride not found' using errcode = 'P0002';
  end if;
  if v_ride.status <> 'completed' or v_ride.completed_at is null then
    raise exception 'Only completed rides can be rated' using errcode = '42501';
  end if;

  if v_role = 'passenger' and v_ride.passenger_id = v_actor then
    v_target := v_ride.driver_user_id;
  elsif v_role = 'driver' and v_ride.driver_user_id = v_actor then
    v_target := v_ride.passenger_id;
  else
    raise exception 'Ride does not belong to this account' using errcode = '42501';
  end if;
  if v_target is null or v_target = v_actor then
    raise exception 'No eligible participant to rate' using errcode = '42501';
  end if;

  insert into public.go_ride_ratings
    (ride_id, author_user_id, author_role, rated_user_id, rating, comment)
  values
    (p_ride_id, v_actor, v_role, v_target, p_rating,
     nullif(btrim(p_comment), ''))
  returning id into v_rating_id;

  return v_rating_id;
exception
  when unique_violation then
    raise exception 'This ride has already been rated by this account'
      using errcode = '23505';
end;
$$;

revoke all on function public.go_submit_ride_rating(uuid,integer,text) from public, anon;
grant execute on function public.go_submit_ride_rating(uuid,integer,text) to authenticated;

commit;
