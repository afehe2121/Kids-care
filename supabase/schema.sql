-- Kids Mission app: schema with strict family isolation (Supabase / Postgres)
create extension if not exists pgcrypto;

create table families (id uuid primary key default gen_random_uuid(), name text not null, owner_id uuid not null references auth.users(id), created_at timestamptz default now());
create table family_members (id uuid primary key default gen_random_uuid(), family_id uuid not null references families(id) on delete cascade, user_id uuid not null references auth.users(id) on delete cascade, role text not null check (role in ('owner','guardian')), relation text, unique(family_id,user_id));
create table children (id uuid primary key default gen_random_uuid(), family_id uuid not null references families(id) on delete cascade, name text not null, birth_year int, theme text not null default 'space' check (theme in ('space','cars','animals','cartoon')), fuel int not null default 0);
-- which guardian sees which child, and with what access
create table guardian_children (member_id uuid references family_members(id) on delete cascade, child_id uuid references children(id) on delete cascade, access text not null check (access in ('view','add','full')), primary key(member_id,child_id));
-- child device login linked to exactly one child
create table child_links (user_id uuid primary key references auth.users(id) on delete cascade, child_id uuid not null unique references children(id) on delete cascade);
create table invites (code text primary key, family_id uuid not null references families(id) on delete cascade, kind text not null check (kind in ('child','guardian')), child_id uuid references children(id) on delete cascade, relation text, access text check (access in ('view','add','full')), child_ids uuid[], expires_at timestamptz not null default now()+interval '24 hours', used boolean not null default false, approved boolean not null default false);
create table tasks (id uuid primary key default gen_random_uuid(), child_id uuid not null references children(id) on delete cascade, title text not null, kind text not null check (kind in ('study','homework','prayer','sport','chore','other')), starts_at timestamptz, minutes int, points int not null default 10, status text not null default 'todo' check (status in ('todo','done','missed')), origin text not null default 'parent' check (origin in ('parent','child','photo')), approved boolean not null default true, created_by uuid references auth.users(id), created_at timestamptz default now());
create table prayer_log (child_id uuid references children(id) on delete cascade, day date, prayer text check (prayer in ('fajr','dhuhr','asr','maghrib','isha')), done_at timestamptz default now(), primary key(child_id,day,prayer));
create table rewards (id uuid primary key default gen_random_uuid(), family_id uuid not null references families(id) on delete cascade, title text not null, cost int not null);
create table point_ledger (id uuid primary key default gen_random_uuid(), child_id uuid not null references children(id) on delete cascade, delta int not null, reason text, task_id uuid unique references tasks(id) on delete set null, created_at timestamptz default now());

-- helpers (security definer so policies cannot be bypassed by joins)
create or replace function is_owner(f uuid) returns boolean language sql stable security definer set search_path=public as $$ select exists(select 1 from family_members where family_id=f and user_id=auth.uid() and role='owner') $$;
create or replace function child_family(c uuid) returns uuid language sql stable security definer set search_path=public as $$ select family_id from children where id=c $$;
-- access level of current user to a child: 'full' | 'add' | 'view' | 'self' | null
create or replace function child_access(c uuid) returns text language sql stable security definer set search_path=public as $$
 select case
  when exists(select 1 from family_members m where m.family_id=child_family(c) and m.user_id=auth.uid() and m.role='owner') then 'full'
  when exists(select 1 from child_links l where l.user_id=auth.uid() and l.child_id=c) then 'self'
  else (select gc.access from guardian_children gc join family_members m on m.id=gc.member_id where gc.child_id=c and m.user_id=auth.uid() limit 1) end $$;

alter table families enable row level security; alter table family_members enable row level security; alter table children enable row level security;
alter table guardian_children enable row level security; alter table child_links enable row level security; alter table invites enable row level security;
alter table tasks enable row level security; alter table prayer_log enable row level security; alter table rewards enable row level security; alter table point_ledger enable row level security;

create policy fam_sel on families for select using (owner_id=auth.uid() or exists(select 1 from family_members m where m.family_id=id and m.user_id=auth.uid()));
create policy fam_ins on families for insert with check (owner_id=auth.uid());
create policy fam_upd on families for update using (owner_id=auth.uid());
create policy fam_del on families for delete using (owner_id=auth.uid());

-- members: a guardian sees only their own row; owner sees and manages all
create policy mem_sel on family_members for select using (user_id=auth.uid() or is_owner(family_id));
create policy mem_all on family_members for all using (is_owner(family_id)) with check (is_owner(family_id));

create policy ch_sel on children for select using (child_access(id) is not null);
create policy ch_all on children for all using (is_owner(family_id)) with check (is_owner(family_id));

create policy gc_sel on guardian_children for select using (is_owner(child_family(child_id)) or exists(select 1 from family_members m where m.id=member_id and m.user_id=auth.uid()));
create policy gc_all on guardian_children for all using (is_owner(child_family(child_id))) with check (is_owner(child_family(child_id)));

create policy cl_sel on child_links for select using (user_id=auth.uid() or is_owner(child_family(child_id)));
create policy inv_all on invites for all using (is_owner(family_id)) with check (is_owner(family_id));

-- tasks
create policy t_sel on tasks for select using (child_access(child_id) is not null);
create policy t_ins on tasks for insert with check (
  (child_access(child_id) in ('full','add') and approved)
  or (child_access(child_id)='self' and origin='child' and approved=false and status='todo'));
create policy t_upd on tasks for update using (child_access(child_id) in ('full','add','self')) with check (child_access(child_id) in ('full','add','self'));
create policy t_del on tasks for delete using (child_access(child_id) in ('full'));

create policy p_sel on prayer_log for select using (child_access(child_id) is not null);
create policy p_ins on prayer_log for insert with check (child_access(child_id) in ('self','full'));

create policy r_sel on rewards for select using (exists(select 1 from family_members m where m.family_id=rewards.family_id and m.user_id=auth.uid()) or exists(select 1 from child_links l join children c on c.id=l.child_id where l.user_id=auth.uid() and c.family_id=rewards.family_id));
create policy r_all on rewards for all using (is_owner(family_id)) with check (is_owner(family_id));

create policy pl_sel on point_ledger for select using (child_access(child_id) is not null);
create policy pl_ins on point_ledger for insert with check (child_access(child_id) in ('full'));

-- a child device may only change status (todo/done) on existing tasks, never title, points, approval or owner
create or replace function tasks_child_guard() returns trigger language plpgsql security definer set search_path=public as $$
begin
  if child_access(old.child_id)='self' then
    if new.status not in ('todo','done') or (to_jsonb(new)-'status') <> (to_jsonb(old)-'status') then
      raise exception 'children may only change task status';
    end if;
  end if;
  return new;
end $$;
create trigger tasks_child_guard before update on tasks for each row execute function tasks_child_guard();


-- ===== v2: bootstrap, invites, points =====
-- parent creates a family and becomes its owner (policies alone cannot bootstrap this)
create or replace function create_family(fname text) returns uuid language plpgsql security definer set search_path=public as $$
declare f uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select family_id into f from family_members where user_id=auth.uid() and role='owner' limit 1;
  if f is not null then return f; end if;
  insert into families(name,owner_id) values(fname,auth.uid()) returning id into f;
  insert into family_members(family_id,user_id,role) values(f,auth.uid(),'owner');
  return f;
end $$;

-- owner makes a one-time child code (6 digits, 24h)
create or replace function create_child_invite(cid uuid) returns text language plpgsql security definer set search_path=public as $$
declare c text; f uuid;
begin
  f := child_family(cid);
  if f is null or not is_owner(f) then raise exception 'not allowed'; end if;
  delete from invites where child_id=cid and kind='child' and used=false;
  loop
    c := lpad((floor(random()*1000000))::int::text,6,'0');
    exit when not exists(select 1 from invites where code=c);
  end loop;
  insert into invites(code,family_id,kind,child_id,approved) values(c,f,'child',cid,true);
  return c;
end $$;

-- child device redeems the code: links this login to exactly one child
create or replace function redeem_child_code(c text) returns uuid language plpgsql security definer set search_path=public as $$
declare i invites%rowtype;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select * into i from invites where code=c and kind='child' for update;
  if not found or i.used or not i.approved or i.expires_at < now() then raise exception 'invalid or expired code'; end if;
  if exists(select 1 from family_members where user_id=auth.uid()) then raise exception 'parent accounts cannot link as child'; end if;
  insert into child_links(user_id,child_id) values(auth.uid(),i.child_id)
    on conflict (user_id) do update set child_id=excluded.child_id;
  update invites set used=true where code=c;
  return i.child_id;
end $$;

-- points: a task moving to done awards points once (child cannot choose the amount)
create or replace function tasks_award() returns trigger language plpgsql security definer set search_path=public as $$
declare n int;
begin
  if old.status<>'done' and new.status='done' and new.approved then
    insert into point_ledger(child_id,delta,reason,task_id) values(new.child_id,new.points,'task: '||new.title,new.id) on conflict (task_id) do nothing;
    get diagnostics n = row_count;
    if n>0 then update children set fuel=fuel+new.points where id=new.child_id; end if;
  end if;
  return new;
end $$;
create trigger tasks_award after update on tasks for each row execute function tasks_award();

-- prayer logged by child or parent earns 5 points
create or replace function prayer_award() returns trigger language plpgsql security definer set search_path=public as $$
begin
  insert into point_ledger(child_id,delta,reason) values(new.child_id,5,'prayer '||new.prayer);
  update children set fuel=fuel+5 where id=new.child_id;
  return new;
end $$;
create trigger prayer_award after insert on prayer_log for each row execute function prayer_award();

revoke all on function create_family(text), create_child_invite(uuid), redeem_child_code(text) from public, anon;
grant execute on function create_family(text), create_child_invite(uuid), redeem_child_code(text) to authenticated;

-- Supabase Data API: explicit grants (RLS above does the real filtering). anon gets nothing.
grant usage on schema public to authenticated;
grant select,insert,update,delete on all tables in schema public to authenticated;
revoke all on all tables in schema public from anon;
