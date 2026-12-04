// تجربة REST لتسجيل البنت «من العائلة» (مواصفة daughter-onboarding النسخة ٣، §٦-٥) — بجلسات حقيقية عبر PostgREST.
// السبب: PostgREST يشغّل الدوال stable في معاملة قراءة فقط، وexecute_sql لا يمرّ بذلك — فدالة تُدرج وهي stable تنجح في
// تجربة SQL وتفشل في التطبيق. هنا كل نداء طلب HTTP مستقل بمعاملته، فالعدّ في private.signup_lookups يثبت أنها تكتب.
//
// **بانتظار المالك — لا تُشغَّل بلا موافقته:** تكتب على السيرفر الحي مؤقتاً (حسابات دخول تجريبية، ملفات وعقد «تجربة —»،
// طلب انضمام وطلب «بيانات الأسرة»)، وكلها مسجّلة في private.test_records وتُحذف في finally. المالك يصله إشعاران تجريبيان
// (طلب الانضمام و«بيانات الأسرة»)؛ لا رسائل SMS (الحسابات بكلمة مرور و phone_confirm). الأرقام من النطاق الوهمي المحجوز في
// أمريكا الشمالية (+1 رمز منطقة 555-0100…0199) — لا أرقام كويتية؛ لا قيد على السيرفر يرفض غير +965 (فحص ٢٠٢٦-١٢-٠٢:
// profiles.phone_number = ^\+[1-9][0-9]{7,14}$، normalize_kuwait_phone يُبقي +1…، ولا خطّاف دخول).
// daughter_family_enabled مطفأ افتراضياً: القسم ٣ يحتاجه مفعّلاً — مرّر FAMILY_FLAG_ON_DURING_TEST=yes ليُشغَّل أثناء التجربة
// ويُعاد كما كان في finally (يسري على الجميع تلك الدقائق)، وإلا يُتخطّى القسم ويُعدّ فشلاً. في آخر التنظيف يُفحص أنه لم
// يُنشأ صفّ مسودة لغير حسابات التجربة منذ بدايتها (بنت حقيقية قُبلت أثناء التجربة): يُطبع بوضوح ولا يُحذف — القرار للمالك.
// الشرط: الترحيلات 20261202100000 و20261202110000 مطبَّقة (و20261202120000/130000 لا تؤثر).
//
// التشغيل (من هذا المجلد):
//   npm install
//   RUN_LIVE_REST_TEST=yes [FAMILY_FLAG_ON_DURING_TEST=yes] SUPABASE_URL=… SUPABASE_ANON_KEY=… SUPABASE_SERVICE_ROLE_KEY=… \
//   SUPABASE_DB_URL=… node signup_lookup_rest.test.mjs
// المفاتيح من البيئة فقط — لا تُكتب في الملف ولا تُرفع. SUPABASE_DB_URL (اتصال Postgres) لازم لأن المخطط private غير
// معروض في REST: قراءة signup_lookups، وتعليم سجلات التجربة، وربط البنت بهوية حساب الإدارة التجريبي، والتنظيف.
// الناتج: سطر ✓/✗ لكل فحص ثم «TEST_RESULT: pass=… fail=…» و«CLEANUP: …»؛ رمز الخروج ١ عند أي فشل.
// إن انقطع التشغيل قبل التنظيف: select private.purge_test_records(true); يحذف كل سجلات التجربة (ثم احذف حسابات الدخول
// التي تبدأ بـ rest-signup- أو أرقامها المطبوعة أعلى الناتج من لوحة Supabase).

import { createClient } from '@supabase/supabase-js';
import pg from 'pg';
import { randomBytes, randomInt, randomUUID } from 'node:crypto';

const NEED = ['SUPABASE_URL', 'SUPABASE_ANON_KEY', 'SUPABASE_SERVICE_ROLE_KEY', 'SUPABASE_DB_URL'];
const missing = NEED.filter((k) => !process.env[k]);
if (missing.length) {
  console.error('ناقص في البيئة: ' + missing.join(', '));
  process.exit(2);
}
if (process.env.RUN_LIVE_REST_TEST !== 'yes') {
  console.error('هذه التجربة تكتب على السيرفر الحي مؤقتاً — شغّلها بموافقة المالك مع RUN_LIVE_REST_TEST=yes');
  process.exit(2);
}

const URL = process.env.SUPABASE_URL;
const ANON = process.env.SUPABASE_ANON_KEY;
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY;

// أشخاص حقيقيون للقراءة فقط (كما في tests/signup_lookup_hardening.rollback_test.sql)
const EYAD = '6ea5f129-03c1-4171-8430-87d708f6cd9c';
const EYAD_FULL = 'اياد عبدالحميد حسن موسى محمدعلي حسن المحمدعلي';
// حساب الإدارة التجريبي (20261129200000_test_admin_account) — مدير مفعّل ويرى سجلات التجربة
const TEST_ADMIN = '2e4ae135-7250-4e07-a62b-8059985a9337';
const LIMIT_MSG = 'وصلتِ إلى حدّ محاولات البحث. أرسلي اسم الأب للإدارة، أو حاولي لاحقاً.';

const results = [];
function check(tag, got, expect) {
  const g = typeof got === 'string' ? got : JSON.stringify(got);
  const e = typeof expect === 'string' ? expect : JSON.stringify(expect);
  const ok = g === e;
  results.push({ tag, ok, got: g, expect: e });
  console.log(`${tag} ${ok ? '✓' : `✗ (got ${g} — expected ${e})`}`);
  return ok;
}

const admin = createClient(URL, SERVICE, { auth: { persistSession: false, autoRefreshToken: false } });
const db = new pg.Client({ connectionString: process.env.SUPABASE_DB_URL, ssl: { rejectUnauthorized: false } });

// كل ما يُنشأ — للتنظيف (flag: قيمة daughter_family_enabled قبل تشغيله مؤقتاً)
const made = { auth: [], ids: [], flag: undefined, startedAt: null };

async function q(sql, args = []) {
  return (await db.query(sql, args)).rows;
}

async function markTest(id, kind) {
  await q(`insert into private.test_records (id, kind, label, expires_at)
           values ($1, $2, 'REST signup_lookup ' || to_char(now(), 'YYYY-MM-DD HH24:MI'), now() + interval '2 hours')
           on conflict (id) do nothing`, [id, kind]);
  if (!made.ids.includes(id)) made.ids.push(id);
}

// أرقام وهمية محجوزة (NANP): ‎+1 ‹رمز منطقة› 555-0100…0199 — لا تُسند لأحد
const NPA = ['202', '212', '213', '305', '312', '415', '617', '702', '713', '808'];
async function freePhone() {
  for (let i = 0; i < 40; i++) {
    const e164 = '1' + NPA[randomInt(0, NPA.length)] + '55501' + String(randomInt(0, 100)).padStart(2, '0');
    const [r] = await q(`select exists (select 1 from auth.users u where u.phone = $1)
                                or public.find_profile_id_by_auth_phone($1, gen_random_uuid()) is not null
                                or exists (select 1 from public.profiles p where p.phone_number = '+' || $1) as taken`,
                        [e164]);
    if (!r.taken) return e164;
  }
  throw new Error('لم يُوجد رقم تجربة حرّ');
}

function password() {
  return randomBytes(18).toString('base64url') + 'aA1!';
}

async function makeUser(attrs, kind) {
  const { data, error } = await admin.auth.admin.createUser(attrs);
  if (error) throw new Error('createUser: ' + error.message);
  made.auth.push(data.user.id);
  await markTest(data.user.id, kind);   // الملف المبدئي (handle_new_user_by_phone) بمعرّف الحساب نفسه
  return data.user.id;
}

async function session(creds) {
  const c = createClient(URL, ANON, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await c.auth.signInWithPassword(creds);
  if (error) throw new Error('signInWithPassword: ' + error.message);
  return { c, claims: JSON.parse(Buffer.from(data.session.access_token.split('.')[1], 'base64url').toString()) };
}

async function call(c, fn, args = {}) {
  const { data, error, status } = await c.rpc(fn, args);
  if (error) console.log('RPC_DIAGNOSTIC', fn, JSON.stringify({ status, code: error.code, hint: error.hint, message: error.message }));
  return { status, data, code: error?.code ?? null, hint: error?.hint ?? null, message: error?.message ?? null };
}

const lookups = async (uid) =>
  (await q('select count(*)::int as n from private.signup_lookups where auth_id = $1', [uid]))[0].n;

const readOnlyHits = [];   // أي 25006 (معاملة قراءة فقط) = الدالة ليست volatile
function note(r) {
  if (r.code === '25006') readOnlyHits.push(r.message);
  return r;
}

async function main() {
  await db.connect();
  made.startedAt = (await q('select now() as t'))[0].t;

  // ═══ ٠) الشرط ═══
  const [pre] = await q(`select
      (select string_agg(p.proname || ':' || p.provolatile::text, ',' order by p.proname) from pg_proc p
        where p.oid in (to_regprocedure('public.signup_father_lookup(text,text)'), to_regprocedure('public.search_members_by_name(text)'),
                        to_regprocedure('public.my_daughter_family()'), to_regprocedure('public.save_daughter_family_draft(jsonb,text)'),
                        to_regprocedure('public.submit_daughter_family()'))) as fns,
      (select full_name from public.profiles where id = $1) as eyad,
      (select role || '/' || status from public.profiles where id = $2) as test_admin`, [EYAD, TEST_ADMIN]);
  if (!check('P1 migrations applied, functions volatile', pre.fns,
             'my_daughter_family:v,save_daughter_family_draft:v,search_members_by_name:v,signup_father_lookup:v,submit_daughter_family:v')) {
    throw new Error('الترحيلات 20261202100000/110000 غير مطبَّقة — لا تجربة');
  }
  check('P2 expected tree man unchanged', pre.eyad, EYAD_FULL);
  check('P3 test admin is an active admin', pre.test_admin, 'admin/active');

  // ═══ ١) المسجّلة المعلّقة بالجوال ═══
  const regPhone = await freePhone();
  const regPass = password();
  console.log('registrant phone: ' + regPhone);
  const reg = await makeUser({ phone: regPhone, password: regPass, phone_confirm: true }, 'join_profile');
  const [regRow] = await q('select role, status from public.profiles where id = $1', [reg]);
  check('A1 stub profile member/pending', regRow ? `${regRow.role}/${regRow.status}` : null, 'member/pending');
  const { c: rc, claims: rClaims } = await session({ phone: '+' + regPhone, password: regPass });
  check('A2 JWT carries the phone', rClaims.phone === regPhone, true);

  let r = note(await call(rc, 'signup_father_lookup', { p_mode: 'auto', p_query: 'فاطمة اياد عبدالحميد حسن' }));
  check('L1 auto → 200 ok, eyad only, keys id/full_name',
        { status: r.status, body: r.data }, { status: 200, body: { status: 'ok', results: [{ id: EYAD, full_name: EYAD_FULL }] } });
  check('L1b one row in signup_lookups (not a read-only transaction)', await lookups(reg), 1);

  r = note(await call(rc, 'signup_father_lookup', { p_mode: 'search', p_query: 'اياد عبد الحميد حسن' }));
  check('L2 search «عبد الحميد» = عبدالحميد', r.data?.results?.[0]?.id ?? r.hint, EYAD);
  check('L2b two rows', await lookups(reg), 2);

  r = note(await call(rc, 'search_members_by_name', { p_query: 'اياد عبدالحميد حسن موسى' }));
  check('L3 search_members_by_name → him, score 3', { status: r.status, body: r.data },
        { status: 200, body: [{ member_id: EYAD, full_name: EYAD_FULL, match_score: 3 }] });
  check('L3b three rows', await lookups(reg), 3);

  r = note(await call(rc, 'signup_father_lookup', { p_mode: 'auto', p_query: 'مريم ا ب ت' }));
  check('L4 short query → short_query, not counted', { s: r.data?.status, n: await lookups(reg) }, { s: 'short_query', n: 3 });

  for (let i = 0; i < 7; i++) {
    note(await call(rc, 'signup_father_lookup', { p_mode: 'search', p_query: 'اياد عبدالحميد حسن' }));
  }
  check('L5 ten counted calls', await lookups(reg), 10);
  r = note(await call(rc, 'signup_father_lookup', { p_mode: 'search', p_query: 'اياد عبدالحميد حسن' }));
  check('L6 11th → HTTP 400 + rate_limited + message', { status: r.status, hint: r.hint, message: r.message },
        { status: 400, hint: 'rate_limited', message: LIMIT_MSG });
  r = note(await call(rc, 'search_members_by_name', { p_query: 'اياد عبدالحميد حسن' }));
  check('L7 search_members_by_name after the limit → rate_limited', r.hint, 'rate_limited');
  check('L8 refused calls not counted', await lookups(reg), 10);

  // ═══ ٢) حساب بريد وجلسة بلا دخول ═══
  const mail = `rest-signup-${randomBytes(5).toString('hex')}@example.com`;
  const mailPass = password();
  const mailId = await makeUser({ email: mail, password: mailPass, email_confirm: true }, 'join_profile');
  const { c: mc } = await session({ email: mail, password: mailPass });
  r = note(await call(mc, 'signup_father_lookup', { p_mode: 'search', p_query: 'اياد عبدالحميد حسن' }));
  check('E1 email account → 403 not_allowed', { status: r.status, hint: r.hint }, { status: 403, hint: 'not_allowed' });
  r = note(await call(mc, 'search_members_by_name', { p_query: 'اياد عبدالحميد حسن' }));
  check('E2 email account search_members_by_name → []', { status: r.status, body: r.data }, { status: 200, body: [] });
  check('E3 nothing counted for the email account', await lookups(mailId), 0);
  const anon = createClient(URL, ANON, { auth: { persistSession: false, autoRefreshToken: false } });
  r = await call(anon, 'signup_father_lookup', { p_mode: 'search', p_query: 'اياد عبدالحميد حسن' });
  check('E4 no session → refused', r.status >= 400 && r.data == null, true);

  // ═══ ٣) البنت: طلب الانضمام ← الربط ← «بيانات الأسرة» ═══
  const [fl] = await q(`select value from public.app_config where key = 'daughter_family_enabled'`);
  if (fl?.value !== true) {
    if (process.env.FAMILY_FLAG_ON_DURING_TEST !== 'yes') {
      check('S0 section ٣ ran (daughter_family_enabled is off — pass FAMILY_FLAG_ON_DURING_TEST=yes)', false, true);
      return;
    }
    made.flag = fl ? fl.value : null;
    await q(`update public.app_config set value = 'true'::jsonb where key = 'daughter_family_enabled'`);
    console.log('daughter_family_enabled: on for this test (restored in finally)');
  }
  const dPhone = await freePhone();
  const dPass = password();
  console.log('daughter phone: ' + dPhone);
  const d = await makeUser({ phone: dPhone, password: dPass, phone_confirm: true }, 'join_profile');
  const F = randomUUID();   // أب تجربة (رجل شجرة: له ابن)
  const S = randomUUID();   // ابنه
  const W = randomUUID();   // زوجته (عقدة في شجرة النساء)
  await db.query('begin');
  try {
    await q(`select set_config('family.test_seed', 'on', true)`);
    for (const [id, kind] of [[F, 'tree_man'], [S, 'tree_man'], [W, 'tree_woman']]) await markTest(id, kind);
    await q(`update public.profiles set gender = 'female', first_name = 'تجربة', full_name = 'تجربة بنت رست المحمدعلي',
                    birth_date = '2000-01-01' where id = $1`, [d]);
    await q(`insert into private.test_viewers (id, note) values ($1, 'REST signup_lookup — يُحذف في التنظيف') on conflict (id) do nothing`, [d]);
    await q(`insert into public.profiles (id, first_name, full_name, gender, status, role, sort_order)
             values ($1, 'تجربة', 'تجربة — أب رست المحمدعلي', 'male', 'active', 'member', 9990)`, [F]);
    await q('select private.ensure_men_mirror_node($1)', [F]);
    await q(`insert into public.profiles (id, first_name, full_name, father_id, gender, status, role, sort_order)
             values ($1, 'تجربة', 'تجربة — ابن رست المحمدعلي', $2, 'male', 'active', 'member', 9991)`, [S, F]);
    await q(`insert into public.women_members (id, first_name, full_name, gender, husband_id, is_married)
             values ($1, 'تجربة', 'تجربة زوجة رست العلي', 'female', $2, true)`, [W, F]);
    await db.query('commit');
  } catch (e) {
    await db.query('rollback');
    throw e;
  }
  const { c: dc } = await session({ phone: '+' + dPhone, password: dPass });

  // طلب الانضمام من جلستها: حقول الأب بحروف كبيرة واسم مزيّف ← الحارس يطبّعها والاسم من السيرفر
  const ins = await dc.from('admin_requests').insert({
    member_id: d, requester_id: d, request_type: 'link_request', status: 'pending',
    details: `طلب انضمام جديد|father_id:${F.toUpperCase()}|father_name:زيف|father_pick:auto|family_signup:1`,
  });
  check('J1 join request insert → 201', ins.status, 201);
  const [jr] = await q(`select id, details from public.admin_requests
                         where member_id = $1 and request_type = 'link_request' and status = 'pending'`, [d]);
  check('J2 father fields normalized by the guard',
        jr?.details, `طلب انضمام جديد|father_id:${F}|father_name:تجربة — أب رست المحمدعلي|father_pick:auto|family_signup:1`);

  // الربط بهوية حساب الإدارة التجريبي
  await db.query('begin');
  let linked;
  try {
    await q(`select set_config('request.jwt.claims', $1, true)`,
            [JSON.stringify({ sub: TEST_ADMIN, role: 'authenticated', app_metadata: { profile_id: TEST_ADMIN } })]);
    await db.query('set local role authenticated');
    [linked] = await q(`select public.link_woman_account($1::uuid, null::uuid, $2::uuid, 'تجربة')::text as id`, [jr.id, F]);
    await db.query('commit');
  } catch (e) {
    await db.query('rollback');
    throw e;
  }
  made.ids.push(d);   // عقدتها بمعرّف ملفها
  check('K1 link_woman_account (test admin) → her node', linked?.id, d);
  const [dr0] = await q('select status, women_node_id from public.daughter_family_drafts where profile_id = $1', [d]);
  check('K2 draft row created on link', dr0 ? `${dr0.status}/${dr0.women_node_id}` : null, `open/${d}`);
  const [nt] = await q(`select body from public.notifications where target_member_id = $1 and kind = 'join_approved'
                         order by created_at desc limit 1`, [d]);
  check('K3 notification names the father', nt?.body, 'تم اعتماد انضمامك وربطك بالشجرة مع: تجربة — أب رست المحمدعلي');

  r = note(await call(dc, 'my_daughter_family'));
  check('D1 my_daughter_family via REST', {
    status: r.status, s: r.data?.status, father: r.data?.father?.id,
    wife: (r.data?.father_wives ?? []).some((w) => w.id === W), steps: r.data?.steps,
  }, { status: 200, s: 'open', father: F, wife: true, steps: ['mother', 'marriage', 'children', 'review'] });

  const draft = {
    v: 1,
    mother: { source: 'father_wife', woman_id: W.toUpperCase() },
    marital: 'married',
    marriages: [{
      key: 'm1', source: 'outside', name: 'تجربة ناصر العلي', visible: true, children_visible: true,
      children_new: [{ key: 'c1', first_name: 'تجربة', gender: 'male', birth: '2020-01-01' }],
    }],
  };
  r = note(await call(dc, 'save_daughter_family_draft', { p_draft: draft, p_step: 'review' }));
  check('D2 save (upper-case id) → 200 timestamp', r.status === 200 && /^\d{4}-/.test(String(r.data)), true);
  const [dr1] = await q(`select draft -> 'mother' ->> 'woman_id' as w, step from public.daughter_family_drafts where profile_id = $1`, [d]);
  check('D3 id stored lower-case', dr1 ? `${dr1.w}/${dr1.step}` : null, `${W}/review`);

  // إرسالان متزامنان فعلاً (طلبا HTTP معاً) — يتسلسلان على صفّ المسودة
  const [s1, s2] = await Promise.all([call(dc, 'submit_daughter_family'), call(dc, 'submit_daughter_family')]);
  note(s1);
  note(s2);
  check('D4 two concurrent submits → both 200, same request',
        { a: s1.status, b: s2.status, same: !!s1.data?.request_id && s1.data?.request_id === s2.data?.request_id },
        { a: 200, b: 200, same: true });
  const [lr] = await q(`select count(*)::int as n, min(details) as details from public.admin_requests
                         where requester_id = $1 and request_type = 'lineage_request'`, [d]);
  const items = lr?.details ? JSON.parse(lr.details).items.map((i) => i.key).join(',') : null;
  check('D5 one lineage_request with items in order', { n: lr?.n, items }, { n: 1, items: 'mother,m1,m1.c1' });
  const [dr2] = await q('select status, edits from public.daughter_family_drafts where profile_id = $1', [d]);
  check('D6 draft submitted, second submit counted as an edit', dr2 ? `${dr2.status}/${dr2.edits}` : null, 'submitted/1');

  check('R1 no call ran in a read-only transaction (25006)', readOnlyHits.length, 0);
}

async function cleanup() {
  const ids = [...new Set(made.ids.concat(made.auth))];
  let report = 'nothing to clean';
  if (made.flag !== undefined) {
    await q(`update public.app_config set value = $1::jsonb where key = 'daughter_family_enabled'`,
            [JSON.stringify(made.flag ?? false)]);
    console.log('daughter_family_enabled restored to ' + JSON.stringify(made.flag ?? false));
  }
  if (ids.length) {
    await db.query('begin');
    try {
      await q(`select set_config('family.allow_unlink', 'on', true), set_config('family.merging', 'on', true),
                      set_config('family.test_seed', 'on', true), set_config('app.daughter_family_rpc', 'on', true)`);
      const reqs = (await q(`select id from public.admin_requests where member_id = any ($1::uuid[]) or requester_id = any ($1::uuid[])`,
                            [ids])).map((x) => x.id);
      await q(`delete from public.notifications n where n.target_member_id = any ($1::uuid[]) or n.subject_member_id = any ($1::uuid[])
                 or n.created_by = any ($1::uuid[]) or n.request_id = any ($2::uuid[])`, [ids, reqs]);
      await q(`delete from public.join_completion_asks a where a.member_id = any ($1::uuid[]) or a.request_id = any ($2::uuid[])`, [ids, reqs]);
      await q(`delete from public.admin_request_events e where e.request_id = any ($2::uuid[]) or e.subject_id = any ($1::uuid[])
                 or e.actor_id = any ($1::uuid[])`, [ids, reqs]);
      await q(`delete from public.daughter_family_drafts where profile_id = any ($1::uuid[])`, [ids]);
      await q(`delete from public.admin_requests where id = any ($1::uuid[])`, [reqs]);
      await q(`delete from private.signup_lookups where auth_id = any ($1::uuid[])`, [made.auth]);
      await q(`update public.women_members w set parent_id = null, mother_id = null, husband_id = null, linked_user_id = null
                where w.id = any ($1::uuid[])`, [ids]);
      await q(`update public.profiles p set father_id = null, mother_id = null, husband_id = null
                where p.id = any ($1::uuid[]) and (p.father_id is not null or p.mother_id is not null or p.husband_id is not null)`, [ids]);
      await q(`delete from private.women_added_by where node_id = any ($1::uuid[])`, [ids]);
      await q(`delete from public.women_members where id = any ($1::uuid[])`, [ids]);
      await q(`delete from public.profiles where id = any ($1::uuid[])`, [ids]);
      await q(`delete from public.family_link_history h where h.member_id = any ($1::uuid[]) or h.old_value = any ($1::uuid[])
                 or h.new_value = any ($1::uuid[])`, [ids]);
      await q(`delete from public.member_delete_log l where l.member_id = any ($1::uuid[])`, [ids]);
      await q(`delete from public.notifications n where n.target_member_id = any ($1::uuid[]) or n.subject_member_id = any ($1::uuid[])
                 or n.created_by = any ($1::uuid[]) or n.request_id = any ($2::uuid[])`, [ids, reqs]);
      await q(`delete from private.test_viewers where id = any ($1::uuid[])`, [ids]);
      await q(`delete from private.test_records where id = any ($1::uuid[]) or id = any ($2::uuid[])`, [ids, reqs]);
      await db.query('commit');
    } catch (e) {
      await db.query('rollback');
      throw e;
    }
    for (const id of made.auth) {
      const { error } = await admin.auth.admin.deleteUser(id);
      if (error) console.error('deleteUser ' + id + ': ' + error.message);
    }
    const [left] = await q(`select
        (select count(*) from public.profiles where id = any ($1::uuid[]))
      + (select count(*) from public.women_members where id = any ($1::uuid[]))
      + (select count(*) from public.admin_requests where member_id = any ($1::uuid[]) or requester_id = any ($1::uuid[]))
      + (select count(*) from public.daughter_family_drafts where profile_id = any ($1::uuid[]))
      + (select count(*) from private.signup_lookups where auth_id = any ($1::uuid[]))
      + (select count(*) from private.test_records where id = any ($1::uuid[]))
      + (select count(*) from private.test_viewers where id = any ($1::uuid[]))
      + (select count(*) from auth.users where id = any ($1::uuid[])) as n`, [ids]);
    report = Number(left.n) === 0 ? `clean (${ids.length} ids removed)` : `LEFTOVERS=${left.n} ids=${ids.join(',')}`;
  }
  // صفوف مسودة لغير حسابات التجربة أُنشئت منذ بدايتها (مثلاً بنت حقيقية قُبلت والمفتاح مفعّل مؤقتاً) — تُطبع ولا تُحذف
  if (made.startedAt) {
    const real = await q(`select d.profile_id, coalesce(p.full_name, '') as full_name, d.status, d.created_at
                            from public.daughter_family_drafts d left join public.profiles p on p.id = d.profile_id
                           where d.created_at >= $1 and not (d.profile_id = any ($2::uuid[]))
                           order by d.created_at`, [made.startedAt, ids]);
    if (real.length) {
      console.log('⚠️ REAL_DRAFTS_CREATED_DURING_TEST (not deleted — owner decides):');
      for (const r of real) console.log(`   ${r.profile_id} | ${r.full_name} | ${r.status} | ${new Date(r.created_at).toISOString()}`);
      report += ` · REAL_DRAFTS=${real.length} (not deleted)`;
    } else {
      report += ' · REAL_DRAFTS=0';
    }
  }
  return report;
}

let fatal = null;
try {
  await main();
} catch (e) {
  fatal = e;
  console.error('✗ stopped: ' + (e?.message ?? e));
} finally {
  let cleanReport;
  try {
    cleanReport = await cleanup();
  } catch (e) {
    cleanReport = 'FAILED: ' + (e?.message ?? e) + ' — run: select private.purge_test_records(true);';
  }
  await db.end().catch(() => {});
  const pass = results.filter((x) => x.ok).length;
  const fail = results.length - pass + (fatal ? 1 : 0);
  console.log(`TEST_RESULT: pass=${pass} fail=${fail}`);
  console.log(`CLEANUP: ${cleanReport}`);
  process.exitCode = fail || !cleanReport.startsWith('clean') ? 1 : 0;
}
