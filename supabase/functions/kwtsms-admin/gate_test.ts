// فحص بوابة kwtsms-admin بعد الترحيل 20261130210000 — fetch مزيّف، بلا شبكة ولا KWT حقيقي.
// deno test supabase/functions/kwtsms-admin/gate_test.ts
import { createHandler, normalizePhone } from "./handler.ts";

const URL_ = "https://abcdefgh.supabase.co";
const JWT = "aaa.bbb.ccc";
const config = () => ({
  username: "u", password: "p", sender: "KWT-SMS", test: true, hashKey: "k".repeat(32),
  supabaseURL: URL_, serviceKey: "service", anonKey: "anon",
});

type World = { role: string; status?: string; allows?: boolean | "error" };
function world(w: World) {
  const calls: { url: string; body?: string; auth?: string; apikey?: string }[] = [];
  const send = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    const headers = new Headers(init?.headers);
    calls.push({ url, body: init?.body as string | undefined, auth: headers.get("authorization") ?? "", apikey: headers.get("apikey") ?? "" });
    if (url.endsWith("/auth/v1/user")) return Response.json({ id: "11111111-1111-1111-1111-111111111111" });
    if (url.includes("/rest/v1/profiles")) {
      return Response.json([{ id: "11111111-1111-1111-1111-111111111111", role: w.role, status: w.status ?? "active", phone_number: "+96550000001" }]);
    }
    if (url.endsWith("/rest/v1/rpc/staff_allows")) {
      if (w.allows === "error") return new Response("x", { status: 500 });
      return Response.json(w.allows === true);
    }
    if (url.includes("kwtsms.com/API/balance/")) return Response.json({ result: "OK", available: "120", purchased: "500" });
    if (url.includes("kwtsms.com/API/senderid/")) return Response.json({ result: "OK", senderid: ["KWT-SMS"] });
    if (url.includes("/rest/v1/rpc/")) return Response.json(true);
    if (url.includes("/rest/v1/app_settings")) return Response.json([{ sms_sender: null }]);
    return new Response("not mocked " + url, { status: 599 });
  }) as typeof fetch;
  return { send, calls };
}
async function call(w: World, action: string, extra: Record<string, unknown> = {}) {
  const { send, calls } = world(w);
  const res = await createHandler(config, send)(new Request("https://x/", {
    method: "POST",
    headers: { Authorization: `Bearer ${JWT}` },
    body: JSON.stringify({ action, ...extra }),
  }));
  return { status: res.status, body: await res.json(), calls };
}
function expect(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

Deno.test("owner: balance works without asking staff_allows (as before)", async () => {
  const r = await call({ role: "owner" }, "balance");
  expect(r.status === 200 && r.body.ok === true, JSON.stringify(r.body));
  expect(!r.calls.some((c) => c.url.endsWith("/rpc/staff_allows")), "owner must not call staff_allows");
});
Deno.test("admin without team.sms: balance 403 forbidden", async () => {
  const r = await call({ role: "admin", allows: false }, "balance");
  expect(r.status === 403 && r.body.error.code === "forbidden", JSON.stringify(r.body));
});
Deno.test("admin with team.sms: balance 200; asks with the user's JWT + anon key, p_level read", async () => {
  const r = await call({ role: "admin", allows: true }, "balance");
  expect(r.status === 200, JSON.stringify(r.body));
  const q = r.calls.find((c) => c.url.endsWith("/rpc/staff_allows"))!;
  expect(q.auth === `Bearer ${JWT}` && q.apikey === "anon", "must use user JWT + anon key, got " + q.auth + " / " + q.apikey);
  expect(JSON.parse(q.body!).p_key === "team.sms" && JSON.parse(q.body!).p_level === "read", q.body!);
});
Deno.test("admin with team.sms: set_sender stays owner_only (no staff_allows call)", async () => {
  const r = await call({ role: "admin", allows: true }, "set_sender", { sender: "KWT-SMS" });
  expect(r.status === 403 && r.body.error.code === "owner_only", JSON.stringify(r.body));
  expect(!r.calls.some((c) => c.url.endsWith("/rpc/staff_allows")), "set_sender must not consult staff_allows");
});
Deno.test("admin with team.sms: unlock asks p_level edit", async () => {
  const r = await call({ role: "admin", allows: true }, "unlock", { phone: "+96550000000" });
  const q = r.calls.find((c) => c.url.endsWith("/rpc/staff_allows"));
  expect(!!q && JSON.parse(q!.body!).p_level === "edit", JSON.stringify(r.body));
});
Deno.test("admin with team.sms: test_send stays owner_only (no staff_allows call)", async () => {
  const r = await call({ role: "admin", allows: true }, "test_send");
  expect(r.status === 403 && r.body.error.code === "owner_only", JSON.stringify(r.body));
  expect(!r.calls.some((c) => c.url.endsWith("/rpc/staff_allows")), "test_send must not consult staff_allows");
});
Deno.test("member: 403 before any permission question", async () => {
  const r = await call({ role: "member", allows: true }, "balance");
  expect(r.status === 403 && r.body.error.code === "forbidden", JSON.stringify(r.body));
  expect(!r.calls.some((c) => c.url.endsWith("/rpc/staff_allows")), "member must not reach staff_allows");
});
Deno.test("frozen admin: 403", async () => {
  const r = await call({ role: "admin", status: "frozen", allows: true }, "balance");
  expect(r.status === 403, JSON.stringify(r.body));
});
Deno.test("staff_allows unavailable: 503, closed", async () => {
  const r = await call({ role: "supervisor", allows: "error" }, "unlock", { phone: "96550000001" });
  expect(r.status === 503 && r.body.error.code === "storage_unavailable", JSON.stringify(r.body));
});
Deno.test("missing anon key: 503 not_configured", async () => {
  const { send } = world({ role: "owner" });
  const res = await createHandler(() => ({ ...config(), anonKey: "" }), send)(new Request("https://x/", {
    method: "POST", headers: { Authorization: `Bearer ${JWT}` }, body: JSON.stringify({ action: "balance" }),
  }));
  expect(res.status === 503, String(res.status));
});

Deno.test("admin phone validation shares Kuwait and Saudi mobile destinations", () => {
  expect(normalizePhone("+966500000000")==="966500000000","Saudi mobile accepted");
  expect(normalizePhone("00966500000000")==="966500000000","international prefix accepted");
  expect(normalizePhone("+96550000000")==="96550000000","Kuwait preserved");
  for(const phone of ["+9660500000000","+966100000000","+971500000000","966500000000junk"])expect(normalizePhone(phone)===null,"invalid or unsupported number rejected");
});
