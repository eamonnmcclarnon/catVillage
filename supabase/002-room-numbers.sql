-- 고양이마을 / Cat Village: number the rooms 1, 2, 3... in the order they are created.
-- Run this once in the Supabase SQL editor, after schema.sql. Running it again does no harm.
-- Numbers are given out by the database, never change, and are not reused if a room is deleted.
begin;

alter table public.rooms add column if not exists number integer unique;

-- The last number given out. It sits in a schema that the browser can't reach.
create schema if not exists private;
create table if not exists private.room_counter (
  only_row  boolean primary key default true check (only_row),
  last      integer not null
);
insert into private.room_counter (last) values (0) on conflict do nothing;

-- Players can't choose or change a number: whatever the browser sends is ignored.
create or replace function private.protect_room_number() returns trigger
language plpgsql set search_path = '' as $$
begin
  if current_user in ('anon', 'authenticated') then
    if tg_op = 'INSERT' then new.number := null; else new.number := old.number; end if;
  end if;
  return new;
end $$;

-- Runs only when a room is really added. Two players joining at once wait for each other here,
-- so they can't get the same number, and a failed sign-up doesn't leave a gap.
create or replace function private.give_room_number() returns trigger
language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  if new.number is null then
    update private.room_counter set last = last + 1 returning last into n;
    update public.rooms set number = n where id = new.id;
  end if;
  return null;
end $$;

drop trigger if exists protect_room_number on public.rooms;
create trigger protect_room_number before insert or update on public.rooms
  for each row execute function private.protect_room_number();
drop trigger if exists give_room_number on public.rooms;
create trigger give_room_number after insert on public.rooms
  for each row execute function private.give_room_number();

-- Number the rooms that already exist, oldest first.
with todo as (
  select id, (select last from private.room_counter) + row_number() over (order by created_at, id) as n
  from public.rooms where number is null
)
update public.rooms r set number = todo.n from todo where r.id = todo.id;
update private.room_counter set last = greatest(last, (select coalesce(max(number), 0) from public.rooms));

-- Every room was called "Room 1" until now. The name is free for players to choose later.
update public.rooms set name = 'My room' where name = 'Room 1';

commit;
