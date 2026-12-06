import {PGlite} from '@electric-sql/pglite';
import fs from 'fs';
const db=new PGlite();
await db.exec(`create schema auth; create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.sub',true),'')::uuid $$;
create role authenticated nologin; create role anon nologin;`);
await db.exec(fs.readFileSync('/downloads/Kids-care/supabase/schema.sql','utf8').replace(/create extension[^;]*;/,''));
await db.exec(`grant usage on schema public to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public to authenticated; grant usage on schema auth to authenticated; grant select on auth.users to authenticated;`);
const U=n=>`00000000-0000-0000-0000-0000000000${n}`;
// users: 1 dadA, 2 momA(add all), 3 uncleA(view sib1 only), 4 childA1 dev, 5 childA2 dev, 6 dadB, 7 outsider guardian (unlinked, member of A with no child), 8 childB1 dev
for(const n of [1,2,3,4,5,6,7,8,9]) await db.exec(`insert into auth.users values('${U('0'+n)}')`);
const F=(a)=>`10000000-0000-0000-0000-00000000000${a}`, C=(a)=>`20000000-0000-0000-0000-00000000000${a}`;
await db.exec(`
insert into families(id,name,owner_id) values('${F(1)}','A','${U('01')}'),('${F(2)}','B','${U('06')}');
insert into family_members(id,family_id,user_id,role) values
 ('30000000-0000-0000-0000-000000000001','${F(1)}','${U('01')}','owner'),
 ('30000000-0000-0000-0000-000000000002','${F(1)}','${U('02')}','guardian'),
 ('30000000-0000-0000-0000-000000000003','${F(1)}','${U('03')}','guardian'),
 ('30000000-0000-0000-0000-000000000007','${F(1)}','${U('07')}','guardian'),
 ('30000000-0000-0000-0000-000000000006','${F(2)}','${U('06')}','owner');
insert into children(id,family_id,name) values('${C(1)}','${F(1)}','A1'),('${C(2)}','${F(1)}','A2'),('${C(3)}','${F(2)}','B1');
insert into guardian_children values('30000000-0000-0000-0000-000000000002','${C(1)}','add'),('30000000-0000-0000-0000-000000000002','${C(2)}','add'),('30000000-0000-0000-0000-000000000003','${C(1)}','view');
insert into child_links values('${U('04')}','${C(1)}'),('${U('05')}','${C(2)}'),('${U('08')}','${C(3)}');
insert into tasks(child_id,title,kind) values('${C(1)}','a1task','study'),('${C(2)}','a2task','study'),('${C(3)}','b1task','study');
insert into point_ledger(child_id,delta) values('${C(1)}',10),('${C(2)}',10),('${C(3)}',10);
insert into prayer_log(child_id,day,prayer) values('${C(1)}',current_date,'fajr'),('${C(2)}',current_date,'fajr'),('${C(3)}',current_date,'fajr');`);
let pass=0,fail=0;
async function as(u,sql){ await db.exec(`set role authenticated; select set_config('request.jwt.sub','${u?U(u):''}',false);`); try{ const r=await db.query(sql); return {ok:true,rows:r.rows,n:r.affectedRows??r.rows.length}; }catch(e){return {ok:false,err:e.message}} finally{ await db.exec('reset role'); } }
const ck=(name,cond)=>{ console.log((cond?'PASS ':'FAIL ')+name); cond?pass++:fail++; };
const titles=async(u,t='tasks',col='title')=>(await as(u,`select ${col} from ${t} order by 1`)).rows.map(r=>Object.values(r)[0]);
// reads
ck('dadA sees A1,A2 tasks only', JSON.stringify(await titles('01'))==='["a1task","a2task"]');
ck('dadB sees only B1 task', JSON.stringify(await titles('06'))==='["b1task"]');
ck('uncle (view A1) sees only A1 task', JSON.stringify(await titles('03'))==='["a1task"]');
ck('unlinked guardian sees no tasks', (await titles('07')).length===0);
ck('unlinked guardian sees no points', (await as('07','select * from point_ledger')).rows.length===0);
ck('unlinked guardian sees no prayer logs', (await as('07','select * from prayer_log')).rows.length===0);
ck('unlinked guardian sees no children', (await as('07','select * from children')).rows.length===0);
ck('outsider (no user) sees nothing', (await as(null,'select * from tasks')).rows.length===0);
ck('childA1 sees only own task', JSON.stringify(await titles('04'))==='["a1task"]');
ck('childB1 cannot see family A points', (await as('08',`select * from point_ledger where child_id='${C(1)}'`)).rows.length===0);
ck('dadB sees no family A points/prayer', (await as('06',`select * from point_ledger where child_id in ('${C(1)}','${C(2)}')`)).rows.length===0 && (await as('06',`select * from prayer_log where child_id in ('${C(1)}','${C(2)}')`)).rows.length===0);
ck('dadB cannot see family A members or guardian links', (await as('06',`select * from family_members where family_id='${F(1)}'`)).rows.length===0 && (await as('06','select * from guardian_children')).rows.length===0);
ck('guardian sees only own member row', (await as('02','select * from family_members')).rows.length===1);
ck('guardian cannot read invites', (await as('02','select * from invites')).rows.length===0);
// writes
const wr=async(u,sql)=>{const r=await as(u,sql); return r.ok&&r.n>0;};
ck('dadB cannot insert task for A1', !(await wr('06',`insert into tasks(child_id,title,kind) values('${C(1)}','x','study')`)));
ck('dadB cannot update A1 tasks', !(await wr('06',`update tasks set title='hack' where child_id='${C(1)}'`)));
ck('dadB cannot delete A1 tasks', !(await wr('06',`delete from tasks where child_id='${C(1)}'`)));
ck('unlinked guardian cannot insert task', !(await wr('07',`insert into tasks(child_id,title,kind) values('${C(1)}','x','study')`)));
ck('unlinked guardian cannot insert points', !(await wr('07',`insert into point_ledger(child_id,delta) values('${C(1)}',999)`)));
ck('unlinked guardian cannot log prayer', !(await wr('07',`insert into prayer_log values('${C(1)}',current_date+1,'asr')`)));
ck('view-only uncle cannot insert task', !(await wr('03',`insert into tasks(child_id,title,kind) values('${C(1)}','x','study')`)));
ck('view-only uncle cannot update task', !(await wr('03',`update tasks set title='hack' where child_id='${C(1)}'`)));
ck('view-only uncle cannot delete task', !(await wr('03',`delete from tasks where child_id='${C(1)}'`)));
ck('view-only uncle cannot add points', !(await wr('03',`insert into point_ledger(child_id,delta) values('${C(1)}',50)`)));
ck('uncle (A1 only) cannot touch sibling A2', !(await wr('03',`update tasks set title='hack' where child_id='${C(2)}'`)) && (await as('03',`select * from tasks where child_id='${C(2)}'`)).rows.length===0);
ck('momA (add) can insert task for A1', await wr('02',`insert into tasks(child_id,title,kind) values('${C(1)}','momtask','study')`));
ck('momA (add) cannot delete task', !(await wr('02',`delete from tasks where title='momtask'`)));
ck('momA (add) cannot add points', !(await wr('02',`insert into point_ledger(child_id,delta) values('${C(1)}',50)`)));
ck('momA cannot create guardian link (grant herself access)', !(await as('02',`insert into guardian_children values('30000000-0000-0000-0000-000000000002','${C(3)}','full')`)).ok);
ck('childA1 cannot insert approved task', !(await wr('04',`insert into tasks(child_id,title,kind,origin,approved) values('${C(1)}','self','study','child',true)`)));
ck('childA1 can propose unapproved task', await wr('04',`insert into tasks(child_id,title,kind,origin,approved) values('${C(1)}','suggest','study','child',false)`));
ck('childA1 cannot propose for sibling A2', !(await as('04',`insert into tasks(child_id,title,kind,origin,approved) values('${C(2)}','s','study','child',false)`)).ok);
ck('childA1 cannot add points to self', !(await wr('04',`insert into point_ledger(child_id,delta) values('${C(1)}',999)`)));
ck('childA1 can log own prayer', await wr('04',`insert into prayer_log values('${C(1)}',current_date+1,'dhuhr')`));
ck('childA1 cannot log sibling prayer', !(await wr('04',`insert into prayer_log values('${C(2)}',current_date+1,'dhuhr')`)));
ck('childA1 cannot edit guardians/children', !(await wr('04',`update children set name='x' where id='${C(1)}'`)));
ck('childB1 cannot write family A', !(await wr('08',`update tasks set title='hack' where child_id='${C(1)}'`)));
ck('dadA can write own child task + points', await wr('01',`insert into point_ledger(child_id,delta) values('${C(1)}',5)`));
// known gap probe: child updating own task fields (e.g. approving own proposal / editing points)
const sneaky=await wr('04',`update tasks set approved=true, points=9999 where title='suggest'`);
console.log((sneaky?'GAP  ':'PASS ')+'childA1 can self-approve proposal / raise points via update (column-level check)'); 
ck('child cannot edit points/title of a task', !(await wr('04',`update tasks set points=9999, title='hack' where title='a1task'`)));
ck('child cannot self-approve own suggestion', !(await wr('04',`update tasks set approved=true where title='suggest'`)));
ck('child can mark task done', await wr('04',`update tasks set status='done' where title='a1task'`));
ck('child cannot mark done a sibling task', !(await wr('04',`update tasks set status='done' where title='a2task'`)));
ck('child sees own pending suggestion', (await as('04',`select 1 from tasks where title='suggest'`)).rows.length>0);
ck('momA can still approve suggestion', await wr('02',`update tasks set approved=true where title='suggest'`));
// revocation: delete uncle link, next request must fail; and member removal
await db.exec(`delete from guardian_children where member_id='30000000-0000-0000-0000-000000000003'`);
ck('revocation: uncle loses A1 on next request', (await titles('03')).length===0);
await db.exec(`delete from guardian_children where member_id='30000000-0000-0000-0000-000000000002' and child_id='${C(2)}'`);
ck('revocation: momA loses A2 but keeps A1', (await as('02',`select distinct child_id from tasks`)).rows.map(r=>r.child_id).join()===C(1));
await db.exec(`delete from child_links where user_id='${U('04')}'`);
ck('revocation: unlinked child device sees nothing', (await titles('04')).length===0);
console.log({pass,fail});
// ---- v2 checks: invites and points ----
{
const inv=await as('01',`select create_child_invite('${C(1)}') as c`); const code=inv.rows?.[0]?.c;
ck('owner can create child code', !!code && code.length===6);
ck('dadB cannot create code for A1', !(await as('06',`select create_child_invite('${C(1)}')`)).ok);
ck('uncle cannot create code for A1', !(await as('03',`select create_child_invite('${C(1)}')`)).ok);
await db.exec(`insert into auth.users values('${U('10')}'),('${U('11')}')`);
ck('bad code rejected', !(await as('10',`select redeem_child_code('000000x')`)).ok);
ck('parent account cannot redeem', !(await as('06',`select redeem_child_code('${code}')`)).ok);
ck('new device redeems code', (await as('10',`select redeem_child_code('${code}')`)).ok);
ck('code is single use', !(await as('11',`select redeem_child_code('${code}')`)).ok);
ck('redeemed device sees only A1 tasks', (await as('10','select distinct child_id from tasks')).rows.length===1);
const f=await as('11',`select create_family('Z') as f`); ck('create_family works and new owner sees own family only', f.ok && (await as('11','select * from families')).rows.length===1);
ck('new family owner sees nothing of A', (await as('11','select * from children')).rows.length===0);
await as('01',`insert into tasks(child_id,title,kind,points) values('${C(1)}','fresh','study',10)`);
const before=(await as('01',`select fuel from children where id='${C(1)}'`)).rows[0].fuel;
await as('10',`update tasks set status='done' where child_id='${C(1)}' and title='fresh'`);
const after=(await as('01',`select fuel from children where id='${C(1)}'`)).rows[0].fuel;
ck('done task awards points once', after===before+10);
await as('10',`update tasks set status='todo' where title='fresh'`); await as('10',`update tasks set status='done' where title='fresh'`);
const after2=(await as('01',`select fuel from children where id='${C(1)}'`)).rows[0].fuel;
ck('child cannot mint points by toggling', after2===after);
ck('child cannot write ledger directly', !(await wr('10',`insert into point_ledger(child_id,delta) values('${C(1)}',999)`)));
ck('child cannot set own fuel', !(await wr('10',`update children set fuel=9999`)));
}
console.log(`\n${pass} pass, ${fail} fail`);
