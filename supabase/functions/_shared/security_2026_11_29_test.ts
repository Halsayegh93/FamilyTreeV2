// deno test supabase/functions/_shared/security_2026_11_29_test.ts
import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { adminDeleteCallerRefusal, adminDeleteRequestRefusal } from "./account-delete-policy.ts";
import { capHistory, AI_MAX_TOTAL_CHARS, AI_MAX_TURNS } from "./ai-limits.ts";
import { canSendEvent, trustedOldStatus } from "./event-policy.ts";
import { contactLineValues, recipientMatches } from "./reply-recipient.ts";

const A = "11111111-1111-1111-1111-111111111111", B = "22222222-2222-2222-2222-222222222222";

Deno.test("delete-account admin mode: only active owner/admin", () => {
  assertEquals(adminDeleteCallerRefusal({ role: "owner", status: "active" }), null);
  assertEquals(adminDeleteCallerRefusal({ role: "admin", status: "active" }), null);
  assertEquals(adminDeleteCallerRefusal({ role: "admin", status: "frozen" }), "not_allowed");
  assertEquals(adminDeleteCallerRefusal({ role: "owner", status: "pending" }), "not_allowed");
  assertEquals(adminDeleteCallerRefusal({ role: "monitor", status: "active" }), "not_allowed");
  assertEquals(adminDeleteCallerRefusal({ role: null, status: null }), "not_allowed");
});

Deno.test("delete-account admin mode: request must be about the requester", () => {
  assertEquals(adminDeleteRequestRefusal({ requester_id: A, member_id: A }), null);
  assertEquals(adminDeleteRequestRefusal({ requester_id: A.toUpperCase(), member_id: A }), null);
  assertEquals(adminDeleteRequestRefusal({ requester_id: A, member_id: B }), "not_self_request");
  assertEquals(adminDeleteRequestRefusal({ requester_id: null, member_id: A }), "not_self_request");
});

Deno.test("event policy: free-text reply owner/admin only; status_changed keeps monitor", () => {
  assert(canSendEvent("contact_reply", "owner", "active"));
  assert(canSendEvent("contact_reply", "admin", "active"));
  assert(!canSendEvent("contact_reply", "monitor", "active"));
  assert(!canSendEvent("contact_reply", "admin", "frozen"));
  assert(canSendEvent("status_changed", "monitor", "active"));
  assert(!canSendEvent("status_changed", "supervisor", "active"));
  assert(canSendEvent("role_changed", "owner", "active"));
  assert(!canSendEvent("role_changed", "admin", "active"));
  assert(canSendEvent("join_request", "pending", "pending"));
  assert(!canSendEvent("join_request", "member", "active"));
});

Deno.test("event policy: old status is a known value or null", () => {
  assertEquals(trustedOldStatus("Active"), "active");
  assertEquals(trustedOldStatus(" frozen "), "frozen");
  assertEquals(trustedOldStatus("<b>اضغط هنا</b>"), null);
  assertEquals(trustedOldStatus(5), null);
});

Deno.test("ai history: last 20 turns, each ≤ 2000, total ≤ 16000, starts with user", () => {
  const many = Array.from({ length: 30 }, (_, i) => ({ role: i % 2 ? "assistant" : "user", content: "x".repeat(5000) }));
  const out = capHistory(many, "y".repeat(2000));
  assert(out.length <= AI_MAX_TURNS);
  assert(out.every((t) => t.content.length <= 2000));
  assert(out.reduce((n, t) => n + t.content.length, 0) + 2000 <= AI_MAX_TOTAL_CHARS);
  assertEquals(out[0].role, "user");
  assertEquals(out[out.length - 1].role, "assistant");
  // the newest turns are the ones kept
  assertEquals(out.length, 6);
});

Deno.test("ai history: junk dropped, non-array is empty", () => {
  assertEquals(capHistory("nope", "hi"), []);
  assertEquals(capHistory([{ role: "system", content: "x" }, { role: "user", content: 3 }, null], "hi"), []);
  assertEquals(capHistory([{ role: "user", content: "a" }, { role: "assistant", content: "b" }], "hi"),
    [{ role: "user", content: "a" }, { role: "assistant", content: "b" }]);
});

Deno.test("reply recipient: exact contact-line or profile email, no substring", () => {
  const details = "التصنيف: استفسار\nالرسالة: مرحبا a@b.co\nوسيلة التواصل: Name@Example.com ";
  assertEquals(contactLineValues(details), ["Name@Example.com"]);
  assert(recipientMatches(" name@example.COM", details, null));
  assert(!recipientMatches("ame@example.com", details, null));
  assert(!recipientMatches("a@b.co", details, null)); // mentioned in the message body, not the contact line
  assert(recipientMatches("p@q.io", "no contact", "P@Q.io "));
  assert(!recipientMatches("", details, ""));
  assert(recipientMatches("x@y.com", "Preferred contact: x@y.com", null));
});
