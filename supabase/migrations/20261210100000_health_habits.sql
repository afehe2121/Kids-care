begin;
create table if not exists public.health_habits (
  child_id uuid not null references public.children(id) on delete cascade,
  day date not null,
  water smallint not null default 0 check (water between 0 and 20),
  produce boolean not null default false,
  screen_limit boolean not null default false,
  moved boolean not null default false,
  primary key (child_id, day)
);
alter table public.health_habits enable row level security;
revoke all on public.health_habits from public, anon, authenticated;
grant select, insert, update on public.health_habits to authenticated;
drop policy if exists health_read on public.health_habits;
create policy health_read on public.health_habits for select to authenticated
  using ((select public.child_access(child_id)) is not null);
drop policy if exists health_add on public.health_habits;
create policy health_add on public.health_habits for insert to authenticated
  with check ((select public.child_access(child_id)) = 'self');
drop policy if exists health_edit on public.health_habits;
create policy health_edit on public.health_habits for update to authenticated
  using ((select public.child_access(child_id)) = 'self')
  with check ((select public.child_access(child_id)) = 'self');
commit;
