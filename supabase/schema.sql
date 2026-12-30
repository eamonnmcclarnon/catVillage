-- 고양이마을 / Cat Village: tables for the inventory and room layouts.
-- Run this once in the Supabase SQL editor. The game's sign-in works as soon as these tables exist.
-- The columns match what the game already saves in the browser and in cat-village-save.json.

create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 40),
  created_at  timestamptz not null default now()
);

create table public.rooms (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null references public.profiles (id) on delete cascade,
  name        text not null,
  cols        smallint not null default 10 check (cols between 1 and 64),
  rows        smallint not null default 10 check (rows between 1 and 64),
  created_at  timestamptz not null default now(),
  unique (id, owner_id)
);

-- One row per piece of furniture. room_id null = in the inventory.
create table public.items (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null references public.profiles (id) on delete cascade,
  type        text not null,                              -- key in the game's catalog, e.g. 'sofa'
  room_id     uuid,
  x           smallint check (x >= 0),                    -- tile of the item's top corner on screen
  y           smallint check (y >= 0),
  rot         smallint not null default 0 check (rot between 0 and 3),   -- quarter turns
  state       jsonb not null default '{}'::jsonb,         -- extras, e.g. {"on": false} for a lamp
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  -- furniture can only stand in a room that belongs to the same player;
  -- deleting a room sends its furniture back to the inventory
  foreign key (room_id, owner_id) references public.rooms (id, owner_id) on delete set null (room_id),
  check (room_id is null or (x is not null and y is not null))
);
create index items_owner_idx on public.items (owner_id);
create index items_room_idx  on public.items (room_id);
create index rooms_owner_idx on public.rooms (owner_id);

-- Supabase no longer exposes new tables to the browser by itself, so access is granted here,
-- and row level security limits each signed-in player to their own rows.
grant select, insert, update, delete on public.profiles, public.rooms, public.items to authenticated;
alter table public.profiles enable row level security;
alter table public.rooms    enable row level security;
alter table public.items    enable row level security;

create policy "own profile" on public.profiles for all to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
create policy "own rooms" on public.rooms for all to authenticated
  using ((select auth.uid()) = owner_id) with check ((select auth.uid()) = owner_id);
create policy "own items" on public.items for all to authenticated
  using ((select auth.uid()) = owner_id) with check ((select auth.uid()) = owner_id);

-- Before adding a shop, trading or visitors: "own items" lets a player create any item for themselves.
-- At that point, remove insert and delete from the browser and hand out furniture from a server function.
