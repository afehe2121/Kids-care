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
  if exists(select 1 from family_members where user_id=auth.uid()) then raise exception 'هذا حساب ولي أمر، افتح الكود من موبايل الطفل أو سجل خروج'; end if;
  select * into i from invites where code=c and kind='child' for update;
  if not found then raise exception 'الكود غير صحيح'; end if;
  if i.used then
    -- same device retrying with its own used code: fine
    if exists(select 1 from child_links where user_id=auth.uid() and child_id=i.child_id) then return i.child_id; end if;
    raise exception 'الكود مستخدم قبل كده، اطلب من بابا كود جديد';
  end if;
  if i.expires_at < now() or not i.approved then raise exception 'الكود انتهى، اطلب كود جديد'; end if;
  -- a new code re-links the child to this device (old device loses access)
  delete from child_links where child_id=i.child_id or user_id=auth.uid();
  insert into child_links(user_id,child_id) values(auth.uid(),i.child_id);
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

-- ===== v2.1: city for prayer times, focus sessions =====
alter table children add column if not exists city text not null default 'jeddah';
create table if not exists focus_log (id uuid primary key default gen_random_uuid(), child_id uuid not null references children(id) on delete cascade, minutes int not null check (minutes between 1 and 90), created_at timestamptz default now());
alter table focus_log enable row level security;
create policy fl_sel on focus_log for select using (child_access(child_id) is not null);
-- child completes a focus session: 1 point per 5 minutes, max 3 sessions per day, awarded by the server
create or replace function complete_focus(m int) returns int language plpgsql security definer set search_path=public as $$
declare cid uuid; pts int; n int;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child device'; end if;
  select count(*) into n from focus_log where child_id=cid and created_at::date=current_date;
  if n>=3 then return 0; end if;
  m := least(greatest(m,1),90); pts := m/5;
  insert into focus_log(child_id,minutes) values(cid,m);
  if pts>0 then
    insert into point_ledger(child_id,delta,reason) values(cid,pts,'focus '||m||' min');
    update children set fuel=fuel+pts where id=cid;
  end if;
  return pts;
end $$;
revoke all on function complete_focus(int) from public, anon;
grant execute on function complete_focus(int) to authenticated;
grant select,insert,update,delete on all tables in schema public to authenticated;

-- ===== v2.2: recurring tasks =====
alter table children add column if not exists tz text not null default 'Asia/Riyadh';
create table if not exists task_templates (
  id uuid primary key default gen_random_uuid(),
  child_id uuid not null references children(id) on delete cascade,
  title text not null, kind text not null default 'other' check (kind in ('study','homework','prayer','sport','chore','other')),
  minutes int, points int not null default 2 check (points between 0 and 50),
  unit text not null check (unit in ('day','hour','minute')),
  every_n int not null default 1 check (every_n between 1 and 365),
  times_per_day int not null default 1 check (times_per_day between 1 and 24),
  window_start time not null default '08:00', window_end time not null default '20:00',
  starts_on date not null default current_date, ends_on date,
  active boolean not null default true, created_by uuid references auth.users(id), created_at timestamptz default now());
alter table task_templates enable row level security;
create policy tt_sel on task_templates for select using (child_access(child_id) is not null);
create policy tt_ins on task_templates for insert with check (child_access(child_id) in ('full','add'));
create policy tt_upd on task_templates for update using (child_access(child_id) in ('full','add')) with check (child_access(child_id) in ('full','add'));
create policy tt_del on task_templates for delete using (child_access(child_id)='full');
alter table tasks add column if not exists template_id uuid references task_templates(id) on delete cascade;
do $$ begin
  if not exists (select 1 from pg_constraint where conname='tasks_tpl_slot') then
    alter table tasks add constraint tasks_tpl_slot unique (template_id, starts_at);
  end if; end $$;

-- creates the day's occurrences (idempotent). Callable by anyone with access to the child.
create or replace function materialize_tasks(cid uuid, d date default null) returns int language plpgsql security definer set search_path=public as $$
declare t task_templates%rowtype; tz text; day date; n int := 0; k int; i int; ts time; step interval; total int; got int;
begin
  if child_access(cid) is null then raise exception 'not allowed'; end if;
  select children.tz into tz from children where id=cid;
  day := coalesce(d, (now() at time zone tz)::date);
  for t in select * from task_templates where child_id=cid and active and starts_on<=day and (ends_on is null or ends_on>=day) loop
    if t.unit='day' then
      if (day - t.starts_on) % t.every_n <> 0 then continue; end if;
      for i in 0..t.times_per_day-1 loop
        if t.times_per_day=1 then ts := t.window_start;
        else ts := t.window_start + ((t.window_end - t.window_start) * i / (t.times_per_day-1)); end if;
        insert into tasks(child_id,title,kind,starts_at,minutes,points,status,origin,approved,template_id,created_by)
        values(cid,t.title,t.kind,((day + ts)::timestamp at time zone tz),t.minutes,t.points,'todo','parent',true,t.id,t.created_by)
        on conflict (template_id,starts_at) do nothing;
        get diagnostics got = row_count; n := n + got;
      end loop;
    else
      step := case t.unit when 'hour' then make_interval(hours => t.every_n) else make_interval(mins => greatest(t.every_n,5)) end;
      ts := t.window_start; total := 0;
      while ts <= t.window_end and total < 60 loop
        insert into tasks(child_id,title,kind,starts_at,minutes,points,status,origin,approved,template_id,created_by)
        values(cid,t.title,t.kind,((day + ts)::timestamp at time zone tz),t.minutes,t.points,'todo','parent',true,t.id,t.created_by)
        on conflict (template_id,starts_at) do nothing;
        get diagnostics got = row_count; n := n + got; total := total + 1;
        if (ts + step) < ts then exit; end if; -- passed midnight
        ts := ts + step;
      end loop;
    end if;
  end loop;
  return n;
end $$;
revoke all on function materialize_tasks(uuid,date) from public, anon;
grant execute on function materialize_tasks(uuid,date) to authenticated;

-- daily cap: task points per child per day max 100 (stops "every 5 minutes" from minting points)
create or replace function tasks_award() returns trigger language plpgsql security definer set search_path=public as $$
declare n int; earned int;
begin
  if old.status<>'done' and new.status='done' and new.approved then
    select coalesce(sum(delta),0) into earned from point_ledger where child_id=new.child_id and task_id is not null and created_at::date=current_date;
    if earned + new.points > 100 then return new; end if;
    insert into point_ledger(child_id,delta,reason,task_id) values(new.child_id,new.points,'task: '||new.title,new.id) on conflict (task_id) do nothing;
    get diagnostics n = row_count;
    if n>0 then update children set fuel=fuel+new.points where id=new.child_id; end if;
  end if;
  return new;
end $$;
grant select,insert,update,delete on all tables in schema public to authenticated;

-- ===== v2.3: coding lab progress =====
create table if not exists code_progress (child_id uuid not null references children(id) on delete cascade, level_id text not null, blocks int, done_at timestamptz default now(), primary key(child_id, level_id));
alter table code_progress enable row level security;
create policy cp_sel on code_progress for select using (child_access(child_id) is not null);
-- child finishes a coding level: points once per level (server caps the amount)
create or replace function complete_code_level(l text, pts int, nblocks int) returns int language plpgsql security definer set search_path=public as $$
declare cid uuid; p int;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child device'; end if;
  p := least(greatest(pts,0),15);
  insert into code_progress(child_id,level_id,blocks) values(cid,l,nblocks) on conflict do nothing;
  if not found then return 0; end if;
  insert into point_ledger(child_id,delta,reason) values(cid,p,'coding '||l);
  update children set fuel=fuel+p where id=cid;
  return p;
end $$;
revoke all on function complete_code_level(text,int,int) from public, anon;
grant execute on function complete_code_level(text,int,int) to authenticated;
grant select,insert,update,delete on all tables in schema public to authenticated;

-- v2.4 parent-approved videos with a daily time limit
alter table children add column if not exists video_minutes int not null default 0;
create table if not exists approved_videos (id uuid primary key default gen_random_uuid(), child_id uuid not null references children(id) on delete cascade, yt_id text not null check (yt_id ~ '^[A-Za-z0-9_-]{11}$'), title text not null, created_at timestamptz default now(), unique(child_id, yt_id));
alter table approved_videos enable row level security;
drop policy if exists av_sel on approved_videos; drop policy if exists av_ins on approved_videos; drop policy if exists av_del on approved_videos;
create policy av_sel on approved_videos for select using (child_access(child_id) is not null);
create policy av_ins on approved_videos for insert with check (child_access(child_id) in ('full','add'));
create policy av_del on approved_videos for delete using (child_access(child_id) in ('full','add'));
create table if not exists watch_log (child_id uuid not null references children(id) on delete cascade, day date not null, seconds int not null default 0, primary key(child_id, day));
alter table watch_log enable row level security;
drop policy if exists wl_sel on watch_log;
create policy wl_sel on watch_log for select using (child_access(child_id) is not null);
-- the child device reports watched seconds; returns seconds used today (day sent by device, within 1 day of server date)
create or replace function add_watch(d date, s int) returns int language plpgsql security definer set search_path=public as $$
declare cid uuid; t int;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child device'; end if;
  if abs(d - current_date) > 1 then raise exception 'bad day'; end if;
  insert into watch_log(child_id,day,seconds) values(cid,d,least(greatest(s,0),120))
   on conflict (child_id,day) do update set seconds=watch_log.seconds+least(greatest(s,0),120) returning seconds into t;
  return t;
end $$;
revoke all on function add_watch(date,int) from public, anon;
grant execute on function add_watch(date,int) to authenticated;
grant select,insert,update,delete on all tables in schema public to authenticated;

-- v2.5 tasks linked to in-app activities are completed automatically
alter table tasks add column if not exists activity text check (activity in ('exercise','learn','code','focus','video'));
alter table task_templates add column if not exists activity text check (activity in ('exercise','learn','code','focus','video'));
create or replace function materialize_tasks(cid uuid, d date default null) returns int language plpgsql security definer set search_path=public as $$
declare t task_templates%rowtype; tz text; day date; n int := 0; k int; i int; ts time; step interval; total int; got int;
begin
  if child_access(cid) is null then raise exception 'not allowed'; end if;
  select children.tz into tz from children where id=cid;
  day := coalesce(d, (now() at time zone tz)::date);
  for t in select * from task_templates where child_id=cid and active and starts_on<=day and (ends_on is null or ends_on>=day) loop
    if t.unit='day' then
      if (day - t.starts_on) % t.every_n <> 0 then continue; end if;
      for i in 0..t.times_per_day-1 loop
        if t.times_per_day=1 then ts := t.window_start;
        else ts := t.window_start + ((t.window_end - t.window_start) * i / (t.times_per_day-1)); end if;
        insert into tasks(activity,child_id,title,kind,starts_at,minutes,points,status,origin,approved,template_id,created_by)
        values(t.activity,cid,t.title,t.kind,((day + ts)::timestamp at time zone tz),t.minutes,t.points,'todo','parent',true,t.id,t.created_by)
        on conflict (template_id,starts_at) do nothing;
        get diagnostics got = row_count; n := n + got;
      end loop;
    else
      step := case t.unit when 'hour' then make_interval(hours => t.every_n) else make_interval(mins => greatest(t.every_n,5)) end;
      ts := t.window_start; total := 0;
      while ts <= t.window_end and total < 60 loop
        insert into tasks(activity,child_id,title,kind,starts_at,minutes,points,status,origin,approved,template_id,created_by)
        values(t.activity,cid,t.title,t.kind,((day + ts)::timestamp at time zone tz),t.minutes,t.points,'todo','parent',true,t.id,t.created_by)
        on conflict (template_id,starts_at) do nothing;
        get diagnostics got = row_count; n := n + got; total := total + 1;
        if (ts + step) < ts then exit; end if; -- passed midnight
        ts := ts + step;
      end loop;
    end if;
  end loop;
  return n;
end $$;
create or replace function complete_activity(a text) returns int language plpgsql security definer set search_path=public as $$
declare cid uuid; tid uuid; n int := 0;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child device'; end if;
  select id into tid from tasks where child_id=cid and activity=a and status='todo' and approved
    and (starts_at is null or (starts_at at time zone (select tz from children where id=cid))::date = (now() at time zone (select tz from children where id=cid))::date)
    order by starts_at nulls first limit 1;
  if tid is null then return 0; end if;
  update tasks set status='done' where id=tid;
  return 1;
end $$;
revoke all on function complete_activity(text) from public, anon;
grant execute on function complete_activity(text) to authenticated;
grant select,insert,update,delete on all tables in schema public to authenticated;

-- v2.6 child can switch own theme
create or replace function set_my_theme(t text) returns void language plpgsql security definer set search_path=public as $$
declare cid uuid;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child device'; end if;
  if t not in ('space','cars','animals','cartoon') then raise exception 'bad theme'; end if;
  update children set theme=t where id=cid;
end $$;
revoke all on function set_my_theme(text) from public, anon;
grant execute on function set_my_theme(text) to authenticated;

-- ===== v2.8: avatar, guardians, device reset =====
alter table children add column if not exists avatar text not null default '🧒';
create or replace function create_guardian_invite(cids uuid[], acc text, rel text) returns text language plpgsql security definer set search_path=public as $$
declare c text; f uuid; x uuid;
begin
  if acc not in ('view','add','full') then raise exception 'bad access'; end if;
  if cids is null or array_length(cids,1) is null then raise exception 'اختر طفل'; end if;
  f := child_family(cids[1]);
  if f is null or not is_owner(f) then raise exception 'not allowed'; end if;
  foreach x in array cids loop if child_family(x) is distinct from f then raise exception 'not allowed'; end if; end loop;
  loop c := lpad((floor(random()*1000000))::int::text,6,'0'); exit when not exists(select 1 from invites where code=c); end loop;
  insert into invites(code,family_id,kind,relation,access,child_ids,approved) values(c,f,'guardian',rel,acc,cids,true);
  return c;
end $$;
create or replace function redeem_guardian_code(c text) returns void language plpgsql security definer set search_path=public as $$
declare i invites%rowtype; m uuid; x uuid; u auth.users%rowtype;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select * into u from auth.users where id=auth.uid();
  if coalesce(u.is_anonymous,false) then raise exception 'سجل بحساب إيميل الأول'; end if;
  if exists(select 1 from child_links where user_id=auth.uid()) then raise exception 'هذا حساب طفل'; end if;
  select * into i from invites where code=c and kind='guardian' for update;
  if not found then raise exception 'الكود غير صحيح'; end if;
  if i.used or i.expires_at < now() then raise exception 'الكود انتهى، اطلب كود جديد'; end if;
  insert into family_members(family_id,user_id,role,relation) values(i.family_id,auth.uid(),'guardian',i.relation)
    on conflict (family_id,user_id) do update set relation=excluded.relation returning id into m;
  foreach x in array i.child_ids loop
    insert into guardian_children(member_id,child_id,access) values(m,x,i.access) on conflict (member_id,child_id) do update set access=excluded.access;
  end loop;
  update invites set used=true where code=c;
end $$;
create or replace function reset_child_device(cid uuid) returns void language plpgsql security definer set search_path=public as $$
begin
  if not is_owner(child_family(cid)) then raise exception 'not allowed'; end if;
  delete from child_links where child_id=cid;
end $$;
revoke all on function create_guardian_invite(uuid[],text,text), redeem_guardian_code(text), reset_child_device(uuid) from public, anon;
grant execute on function create_guardian_invite(uuid[],text,text), redeem_guardian_code(text), reset_child_device(uuid) to authenticated;

-- ===== v2.9: pairing, exit approval, parent PIN =====
alter table families add column if not exists pin_hash text;
alter table families add column if not exists pin_fail int not null default 0;
alter table families add column if not exists pin_lock_until timestamptz;
create table if not exists pairing_requests (id uuid primary key default gen_random_uuid(), family_id uuid not null references families(id) on delete cascade, kind text not null check (kind in ('pair','exit')), child_id uuid references children(id) on delete cascade, code text not null, used boolean not null default false, created_at timestamptz not null default now());
alter table pairing_requests enable row level security;
drop policy if exists pr_sel on pairing_requests;
create policy pr_sel on pairing_requests for select using (exists(select 1 from family_members m where m.family_id=pairing_requests.family_id and m.user_id=auth.uid()));
create or replace function my_family() returns uuid language sql stable security definer set search_path=public as $$ select family_id from family_members where user_id=auth.uid() order by role limit 1 $$;
create or replace function start_pairing() returns void language plpgsql security definer set search_path=public as $$
declare f uuid := my_family();
begin
  if f is null then raise exception 'not allowed'; end if;
  delete from pairing_requests where family_id=f and kind='pair';
  insert into pairing_requests(family_id,kind,code) values(f,'pair',lpad((floor(random()*1000000))::int::text,6,'0'));
end $$;
create or replace function confirm_pairing(c text, cid uuid) returns text language plpgsql security definer set search_path=public as $$
declare f uuid := my_family(); r pairing_requests%rowtype;
begin
  if f is null or not is_owner(f) or child_family(cid) is distinct from f then raise exception 'not allowed'; end if;
  select * into r from pairing_requests where family_id=f and kind='pair' and code=c and not used and created_at > now()-interval '10 minutes' for update;
  if not found then raise exception 'الكود غلط أو انتهى'; end if;
  update pairing_requests set used=true where id=r.id;
  return create_child_invite(cid);
end $$;
create or replace function child_request_exit() returns void language plpgsql security definer set search_path=public as $$
declare cid uuid; f uuid;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child'; end if;
  f := child_family(cid);
  delete from pairing_requests where child_id=cid and kind='exit';
  insert into pairing_requests(family_id,kind,child_id,code) values(f,'exit',cid,lpad((floor(random()*1000000))::int::text,6,'0'));
end $$;
create or replace function child_confirm_exit(c text) returns boolean language plpgsql security definer set search_path=public as $$
declare cid uuid; r pairing_requests%rowtype;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child'; end if;
  select * into r from pairing_requests where child_id=cid and kind='exit' and code=c and not used and created_at > now()-interval '10 minutes' for update;
  if not found then return false; end if;
  update pairing_requests set used=true where id=r.id;
  delete from child_links where user_id=auth.uid();
  return true;
end $$;
create or replace function set_parent_pin(p text) returns void language plpgsql security definer set search_path=public, extensions as $$
declare f uuid := my_family();
begin
  if f is null or not is_owner(f) then raise exception 'not allowed'; end if;
  if p !~ '^[0-9]{4,8}$' then raise exception 'الرقم السري من ٤ إلى ٨ أرقام'; end if;
  update families set pin_hash=crypt(p, gen_salt('bf')), pin_fail=0, pin_lock_until=null where id=f;
end $$;
create or replace function child_exit_with_pin(p text) returns text language plpgsql security definer set search_path=public, extensions as $$
declare cid uuid; fa families%rowtype;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child'; end if;
  select * into fa from families where id=child_family(cid) for update;
  if fa.pin_hash is null then return 'nopin'; end if;
  if fa.pin_lock_until is not null and fa.pin_lock_until > now() then return 'locked'; end if;
  if crypt(p, fa.pin_hash) = fa.pin_hash then
    update families set pin_fail=0, pin_lock_until=null where id=fa.id;
    delete from child_links where user_id=auth.uid();
    return 'ok';
  end if;
  update families set pin_lock_until=case when pin_fail+1>=5 then now()+interval '10 minutes' else null end, pin_fail=case when pin_fail+1>=5 then 0 else pin_fail+1 end where id=fa.id;
  return 'wrong';
end $$;
revoke all on function my_family(), start_pairing(), confirm_pairing(text,uuid), child_request_exit(), child_confirm_exit(text), set_parent_pin(text), child_exit_with_pin(text) from public, anon;
grant execute on function my_family(), start_pairing(), confirm_pairing(text,uuid), child_request_exit(), child_confirm_exit(text), set_parent_pin(text), child_exit_with_pin(text) to authenticated;

-- ===== v3.0: child goal, give reward =====
create table if not exists child_goal (child_id uuid primary key references children(id) on delete cascade, reward_id uuid references rewards(id) on delete set null);
alter table child_goal enable row level security;
drop policy if exists cg_sel on child_goal;
create policy cg_sel on child_goal for select using (child_access(child_id) is not null);
create or replace function set_my_goal(rid uuid) returns void language plpgsql security definer set search_path=public as $$
declare cid uuid;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child'; end if;
  if rid is not null and not exists(select 1 from rewards where id=rid and family_id=child_family(cid)) then raise exception 'not allowed'; end if;
  insert into child_goal(child_id,reward_id) values(cid,rid) on conflict (child_id) do update set reward_id=excluded.reward_id;
end $$;
create or replace function give_reward(cid uuid, rid uuid) returns int language plpgsql security definer set search_path=public as $$
declare r rewards%rowtype; f int;
begin
  if not is_owner(child_family(cid)) then raise exception 'not allowed'; end if;
  select * into r from rewards where id=rid and family_id=child_family(cid);
  if not found then raise exception 'الجائزة مش موجودة'; end if;
  select fuel into f from children where id=cid for update;
  if f < r.cost then raise exception 'النقاط مش كفاية'; end if;
  update children set fuel=fuel-r.cost where id=cid;
  insert into point_ledger(child_id,delta,reason) values(cid,-r.cost,'جائزة: '||r.title);
  update child_goal set reward_id=null where child_id=cid and reward_id=rid;
  return f-r.cost;
end $$;
revoke all on function set_my_goal(uuid), give_reward(uuid,uuid) from public, anon;
grant execute on function set_my_goal(uuid), give_reward(uuid,uuid) to authenticated;

-- ===== v3.1: security hardening =====
-- security hardening (OWASP A01/A06)
revoke execute on function child_access(uuid), child_family(uuid), is_owner(uuid), my_family() from public, anon;
grant execute on function child_access(uuid), child_family(uuid), is_owner(uuid), my_family() to authenticated;
alter table pairing_requests add column if not exists fails int not null default 0;
create or replace function child_confirm_exit(c text) returns boolean language plpgsql security definer set search_path=public as $$
declare cid uuid; r pairing_requests%rowtype;
begin
  select child_id into cid from child_links where user_id=auth.uid();
  if cid is null then raise exception 'not a child'; end if;
  select * into r from pairing_requests where child_id=cid and kind='exit' and not used and created_at > now()-interval '10 minutes' order by created_at desc limit 1 for update;
  if not found then return false; end if;
  if r.code <> c then
    update pairing_requests set fails=fails+1, used=(fails+1>=5) where id=r.id;
    return false;
  end if;
  update pairing_requests set used=true where id=r.id;
  delete from child_links where user_id=auth.uid();
  return true;
end $$;
-- longer one-time invite codes (8 digits) for child and guardian invites
create or replace function create_child_invite(cid uuid) returns text language plpgsql security definer set search_path=public as $$
declare c text; f uuid;
begin
  f := child_family(cid);
  if f is null or not is_owner(f) then raise exception 'not allowed'; end if;
  delete from invites where child_id=cid and kind='child' and used=false;
  loop
    c := lpad((floor(random()*100000000))::int::text,8,'0');
    exit when not exists(select 1 from invites where code=c);
  end loop;
  insert into invites(code,family_id,kind,child_id,approved,expires_at) values(c,f,'child',cid,true,now()+interval '2 hours');
  return c;
end $$;
create or replace function create_guardian_invite(cids uuid[], acc text, rel text) returns text language plpgsql security definer set search_path=public as $$
declare c text; f uuid; x uuid;
begin
  if acc not in ('view','add','full') then raise exception 'bad access'; end if;
  if cids is null or array_length(cids,1) is null then raise exception 'اختر طفل'; end if;
  f := child_family(cids[1]);
  if f is null or not is_owner(f) then raise exception 'not allowed'; end if;
  foreach x in array cids loop if child_family(x) is distinct from f then raise exception 'not allowed'; end if; end loop;
  loop c := lpad((floor(random()*100000000))::int::text,8,'0'); exit when not exists(select 1 from invites where code=c); end loop;
  insert into invites(code,family_id,kind,relation,access,child_ids,approved,expires_at) values(c,f,'guardian',rel,acc,cids,true,now()+interval '2 hours');
  return c;
end $$;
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
