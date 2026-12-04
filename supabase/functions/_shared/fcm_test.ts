// deno test supabase/functions/_shared/fcm_test.ts
import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { buildFcmMessage, fcmTapData } from "./fcm.ts";

Deno.test("tap data: request keys pass, non-strings and empties dropped", () => {
  assertEquals(
    fcmTapData({ request_id: "abc", request_type: "join_request", notification_id: "n1", kind: "x", title: "t" }),
    { request_id: "abc", request_type: "join_request", notification_id: "n1" },
  );
  assertEquals(fcmTapData({ request_id: null, request_type: "", notification_id: 5 }), {});
  assertEquals(fcmTapData({}), {});
});

Deno.test("message without tap data or image is unchanged from before", () => {
  assertEquals(buildFcmMessage("tok", "T", "B", "news"), {
    message: {
      token: "tok",
      notification: { title: "T", body: "B" },
      data: { kind: "news" },
      android: { priority: "HIGH", notification: { channel_id: "family_tree_default", sound: "default" } },
    },
  });
});

Deno.test("message carries request keys, kind and image in data (all strings)", () => {
  const m = buildFcmMessage("tok", "T", "B", "admin", "https://img", { request_id: "r1", request_type: "tree_edit" });
  assertEquals(m.message.data, { request_id: "r1", request_type: "tree_edit", kind: "admin", image_url: "https://img" });
  assertEquals(m.message.notification, { title: "T", body: "B", image: "https://img" });
  for (const v of Object.values(m.message.data)) assertEquals(typeof v, "string");
});

Deno.test("kind in record cannot be overridden by tap data", () => {
  const m = buildFcmMessage("tok", "T", "B", "real", null, fcmTapData({ kind: "fake", request_id: "r" }));
  assertEquals(m.message.data.kind, "real");
});
