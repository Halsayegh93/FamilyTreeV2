import { BRAND, escapeHtml, paragraph, quoteBox, renderEmail } from "../_shared/email.ts";
import { deliveryGuard } from "../_shared/delivery-guard.ts";
import { recipientMatches } from "../_shared/reply-recipient.ts";
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { handleCors, validatePost, json } from "../_shared/cors.ts";
import { authenticateRequest, createServiceClient, parseBody } from "../_shared/auth.ts";

/** رد الإدارة بهوية العائلة: الرد أولاً، ثم الرسالة الأصلية. */
type ReplyPayload = {
  to?: string;
  reply?: string;
  member_name?: string;
  original_message?: string;
  category?: string;
  request_id?: string;
};

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const APP_NAME = BRAND.appName;

function simpleEmail(opts: { greeting: string; reply: string; original: string }): string {
  return renderEmail({
    title: "رد على رسالتك",
    badge: "من إدارة العائلة",
    preheader: "وصلك رد من إدارة تطبيق العائلة على رسالتك",
    body: paragraph(`<strong style="color:${BRAND.ink}">${escapeHtml(opts.greeting)}</strong>`) +
      quoteBox(opts.reply, { label: "رد الإدارة" }) +
      (opts.original ? quoteBox(opts.original, { label: "رسالتك الأصلية", subtle: true }) : "") +
      paragraph(`مع تحيات إدارة ${escapeHtml(APP_NAME)}`),
  });
}

serve(async (req) => {
  const cors = handleCors(req); if (cors) return cors;
  const notPost = validatePost(req); if (notPost) return notPost;
  try {
    // رسائل الأعضاء للمالك والمدير فقط (جدول الأدوار ٢٠٢٦-١١-٠٧)؛ authenticateRequest يشترط الحساب مفعّلاً.
    const auth = await authenticateRequest(req, ["owner", "admin"]);
    if (auth instanceof Response) return auth;

    const resendApiKey = (Deno.env.get("RESEND_API_KEY") ?? "").trim();
    const sendgridApiKey = (Deno.env.get("SENDGRID_API_KEY") ?? "").trim();
    const emailFrom = (Deno.env.get("CONTACT_EMAIL_FROM") ?? "").trim();
    const replyTo = (Deno.env.get("CONTACT_EMAIL_TO") ?? "").split(",")[0].trim();
    if (!emailFrom || (!resendApiKey && !sendgridApiKey)) {
      console.error("Missing email env vars");
      return json(500, { ok: false, message: "Email service not configured" });
    }

    const body = await parseBody<ReplyPayload>(req); if (body instanceof Response) return body;
    const to = (body.to ?? "").trim();
    const reply = (body.reply ?? "").trim();
    const memberName = (body.member_name ?? "").trim();
    const original = (body.original_message ?? "").trim();
    const category = (body.category ?? "").trim();
    const requestId = typeof body.request_id === "string" ? body.request_id.trim() : "";

    if (!EMAIL_RE.test(to)) return json(400, { ok: false, message: "invalid recipient email" });
    if (!reply) return json(400, { ok: false, message: "reply is required" });
    if (requestId && !UUID_RE.test(requestId)) return json(400, { ok: false, message: "invalid request_id" });

    if (reply.length > 10000 || original.length > 10000 || category.length > 100) return json(400, { ok: false, message: "Message too long" });

    // المستلم = بريد مخزّن لرسالة تواصل بعينها (تشديد ٢٠٢٦-١١-٢٩؛ كان بحثاً جزئياً في كل الرسائل):
    // سطر «وسيلة التواصل:» في details أو بريد ملف صاحب الرسالة، مطابقة تامة بلا حالة أحرف.
    // مع request_id (نسخ قادمة) تُفحص تلك الرسالة وحدها؛ بدونه (النسخ الحالية) أي رسالة تواصل.
    const client = createServiceClient();
    let query = client.from("admin_requests")
      .select("id,details,member_id,requester_id")
      .eq("request_type", "contact_message")
      .order("created_at", { ascending: false })
      .limit(500);
    if (requestId) query = query.eq("id", requestId);
    const { data: rows, error: lookupError } = await query;
    if (lookupError) {
      console.error(JSON.stringify({ event: "recipient_lookup_failed", code: lookupError.code }));
      return json(503, { ok: false, message: "Unable to verify recipient" });
    }
    let allowed = (rows ?? []).some((r) => recipientMatches(to, r.details, null));
    if (!allowed && rows?.length) {
      const ids = [...new Set(rows.flatMap((r) => [r.member_id, r.requester_id]).filter((v): v is string => !!v))];
      if (ids.length) {
        const { data: owners, error: ownerError } = await client.from("profiles").select("id,email").in("id", ids);
        if (ownerError) {
          console.error(JSON.stringify({ event: "recipient_profile_lookup_failed", code: ownerError.code }));
          return json(503, { ok: false, message: "Unable to verify recipient" });
        }
        allowed = (owners ?? []).some((p) => recipientMatches(to, null, p.email));
      }
    }
    if (!allowed) return json(403, { ok: false, message: "Recipient is not a contact-message sender" });
    const limited = await deliveryGuard("admin-reply-email", auth.profileId, [to,reply], 30);
    if (limited) return limited;
    const subject = category ? `رد على رسالتك — ${category}` : "رد على رسالتك";
    // تحية قريبة بدل «عزيزنا» — طلب المالك
    const greeting = memberName ? `حيّاك الله ${memberName}،` : "حيّاك الله،";
    const textBody = [greeting, "", reply, original ? `\n— رسالتك الأصلية —\n${original}` : "", `\nمع تحيات إدارة ${APP_NAME}`]
      .filter((v) => v !== "").join("\n");
    const htmlBody = simpleEmail({ greeting, reply, original });

    if (resendApiKey) {
      const response = await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: { Authorization: `Bearer ${resendApiKey}`, "Content-Type": "application/json" },
        body: JSON.stringify({ from: emailFrom, to: [to], reply_to: replyTo || undefined, subject, text: textBody, html: htmlBody }),
      });
      if (!response.ok) {
        console.error(JSON.stringify({event:"email_provider_failed", provider:"resend", status:response.status}));
        return json(502, { ok: false, message: "Email delivery failed" });
      }
      return json(200, { ok: true, message: "Reply sent" });
    }

    const fromEmail = emailFrom.includes("<") ? emailFrom.split("<")[1].replace(">", "").trim() : emailFrom;
    const sg = await fetch("https://api.sendgrid.com/v3/mail/send", {
      method: "POST",
      headers: { Authorization: `Bearer ${sendgridApiKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        personalizations: [{ to: [{ email: to }] }],
        from: { email: fromEmail },
        reply_to: replyTo ? { email: replyTo } : undefined,
        subject,
        content: [{ type: "text/plain", value: textBody }, { type: "text/html", value: htmlBody }],
      }),
    });
    if (!sg.ok) {
      console.error(`SendGrid failed: ${sg.status} — ${await sg.text()}`);
      return json(502, { ok: false, message: "Email delivery failed" });
    }
    return json(200, { ok: true, message: "Reply sent" });
  } catch (err) {
    console.error(`Unhandled error: ${(err as Error).message}`);
    return json(500, { ok: false, message: "An unexpected error occurred" });
  }
});
