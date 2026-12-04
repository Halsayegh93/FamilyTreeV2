import { deliveryGuard } from "../_shared/delivery-guard.ts";
import { canSendEvent, trustedOldStatus, withVerifiedRecipient } from "../_shared/event-policy.ts";
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { handleCors, validatePost, json } from "../_shared/cors.ts";
import { authenticateRequest, createServiceClient, parseBody } from "../_shared/auth.ts";
import {
  BRAND,
  dataRow,
  dataTable,
  escapeHtml,
  note,
  paragraph,
  quoteBox,
  renderEmail,
} from "../_shared/email.ts";

type EventType = "join_request" | "role_changed" | "status_changed" | "contact_reply";

interface BasePayload {
  type: EventType;
  member_id?: string;
  member_phone?: string;
  member_email?: string;
}

interface JoinRequestPayload extends BasePayload {
  type: "join_request";
  member_name: string;
  member_phone?: string;
}

interface RoleChangedPayload extends BasePayload {
  type: "role_changed";
  member_name: string;
  member_email?: string;
  old_role: string;
  new_role: string;
}

interface StatusChangedPayload extends BasePayload {
  type: "status_changed";
  member_name: string;
  member_email?: string;
  old_status: string;
  new_status: string;
}

interface ContactReplyPayload extends BasePayload {
  type: "contact_reply";
  member_name: string;
  member_email: string;
  reply_text: string;
  original_message?: string;
}

type EventPayload = JoinRequestPayload | RoleChangedPayload | StatusChangedPayload | ContactReplyPayload;

const ROLE_AR: Record<string, string> = {
  owner: "مدير",
  admin: "مدير",
  monitor: "مراقب",
  supervisor: "مشرف",
  member: "عضو",
  pending: "معلق",
};

const STATUS_AR: Record<string, string> = {
  pending: "معلق",
  active: "نشط",
  frozen: "مجمّد",
};

function roleArabic(r: string): string {
  return ROLE_AR[r.toLowerCase()] ?? r;
}

function statusArabic(s: string): string {
  return STATUS_AR[s.toLowerCase()] ?? s;
}

interface EmailContent {
  subject: string;
  html: string;
  text: string;
}

function buildJoinRequestEmail(p: JoinRequestPayload): EmailContent {
  const subject = `طلب انضمام جديد — ${p.member_name}`;
  const phoneRow = p.member_phone ? dataRow("رقم الهاتف", `<span dir="ltr" style="unicode-bidi:isolate">${escapeHtml(p.member_phone)}</span>`) : "";
  const html = renderEmail({
    title: "طلب انضمام جديد",
    badge: "طلب جديد",
    emoji: "📨",
    accentColor: BRAND.blue,
    preheader: `طلب انضمام من ${p.member_name} — بانتظار المراجعة`,
    body: `
      ${paragraph("تم استلام طلب انضمام جديد لشجرة العائلة. الرجاء مراجعته من لوحة الإدارة.")}
      ${dataTable(`
        ${dataRow("الاسم", escapeHtml(p.member_name), { bold: true })}
        ${phoneRow}
      `)}
    `,
  });
  const text = [
    "طلب انضمام جديد لشجرة العائلة",
    "",
    `الاسم: ${p.member_name}`,
    p.member_phone ? `الهاتف: ${p.member_phone}` : "",
    "",
    "الرجاء مراجعته من لوحة الإدارة.",
  ].filter(Boolean).join("\n");
  return { subject, html, text };
}

function buildRoleChangedEmailForMember(p: RoleChangedPayload): EmailContent {
  const newRole = roleArabic(p.new_role);
  const subject = `تحديث صلاحيتك: ${newRole}`;
  const html = renderEmail({
    title: "تم تحديث صلاحيتك",
    badge: "تحديث صلاحية",
    emoji: "🛡️",
    accentColor: BRAND.emerald,
    preheader: `صلاحيتك الجديدة: ${newRole}`,
    body: `
      ${paragraph(`مرحباً <strong style="color:${BRAND.ink}">${escapeHtml(p.member_name)}</strong>،`)}
      ${paragraph("تم تحديث صلاحيتك في تطبيق شجرة عائلة المحمدعلي.")}
      ${dataTable(`
        ${dataRow("الصلاحية السابقة", escapeHtml(roleArabic(p.old_role)))}
        ${dataRow("الصلاحية الجديدة", escapeHtml(newRole), { accent: BRAND.emerald })}
      `)}
      ${note('إذا كان عندك أي استفسار، تواصل مع الإدارة من شاشة "التواصل" في التطبيق.')}
    `,
  });
  const text = [
    `مرحباً ${p.member_name}،`,
    "",
    "تم تحديث صلاحيتك في تطبيق شجرة عائلة المحمدعلي.",
    "",
    `الصلاحية السابقة: ${roleArabic(p.old_role)}`,
    `الصلاحية الجديدة: ${newRole}`,
  ].join("\n");
  return { subject, html, text };
}

function buildRoleChangedEmailForAdmin(p: RoleChangedPayload): EmailContent {
  const subject = `[سجل] تغيير صلاحية — ${p.member_name}`;
  const html = renderEmail({
    title: "تسجيل تغيير صلاحية",
    badge: "سجل إداري",
    emoji: "🗂️",
    accentColor: BRAND.indigo,
    preheader: `تغيير صلاحية ${p.member_name}`,
    body: `
      ${dataTable(`
        ${dataRow("العضو", escapeHtml(p.member_name), { bold: true })}
        ${dataRow("من", escapeHtml(roleArabic(p.old_role)))}
        ${dataRow("إلى", escapeHtml(roleArabic(p.new_role)), { accent: BRAND.indigo })}
      `)}
      ${note("إشعار تلقائي للأرشيف.")}
    `,
  });
  const text = `[سجل] تغيير صلاحية\n\nالعضو: ${p.member_name}\nمن: ${roleArabic(p.old_role)}\nإلى: ${roleArabic(p.new_role)}`;
  return { subject, html, text };
}

function buildStatusChangedEmailForMember(p: StatusChangedPayload): EmailContent {
  const newStatus = statusArabic(p.new_status);
  const isFrozen = p.new_status.toLowerCase() === "frozen";
  const subject = isFrozen ? "تجميد حسابك" : `تحديث حالة حسابك: ${newStatus}`;
  const accent = isFrozen ? BRAND.warn : BRAND.gold;
  const html = renderEmail({
    title: isFrozen ? "تم تجميد حسابك" : "تم تحديث حالة حسابك",
    badge: isFrozen ? "تنبيه" : "تحديث حالة",
    emoji: isFrozen ? "⏸️" : "✅",
    accentColor: accent,
    preheader: `حالة حسابك الجديدة: ${newStatus}`,
    body: `
      ${paragraph(`مرحباً <strong style="color:${BRAND.ink}">${escapeHtml(p.member_name)}</strong>،`)}
      ${paragraph(isFrozen
        ? "تم تجميد حسابك في تطبيق شجرة عائلة المحمدعلي."
        : "تم تحديث حالة حسابك في تطبيق شجرة عائلة المحمدعلي.")}
      ${dataTable(`
        ${dataRow("الحالة السابقة", escapeHtml(statusArabic(p.old_status)))}
        ${dataRow("الحالة الجديدة", escapeHtml(newStatus), { accent })}
      `)}
      ${note(isFrozen
        ? 'إذا تعتقد أن هذا خطأ، تواصل مع الإدارة عبر إيميل الرد أو من شاشة "التواصل" قبل التجميد.'
        : 'إذا كان عندك أي استفسار، تواصل مع الإدارة من شاشة "التواصل" في التطبيق.')}
    `,
  });
  const text = [
    `مرحباً ${p.member_name}،`,
    "",
    isFrozen
      ? "تم تجميد حسابك في تطبيق شجرة عائلة المحمدعلي."
      : "تم تحديث حالة حسابك في تطبيق شجرة عائلة المحمدعلي.",
    "",
    `الحالة السابقة: ${statusArabic(p.old_status)}`,
    `الحالة الجديدة: ${newStatus}`,
  ].join("\n");
  return { subject, html, text };
}

function buildContactReplyEmail(p: ContactReplyPayload): EmailContent {
  const subject = "رد من الإدارة على رسالتك";
  const originalSection = p.original_message
    ? quoteBox(p.original_message, { label: "رسالتك الأصلية", accent: BRAND.muted, subtle: true })
    : "";
  const html = renderEmail({
    title: "رد من الإدارة",
    badge: "رد على رسالتك",
    emoji: "💬",
    accentColor: BRAND.blue,
    preheader: "تلقّينا رسالتك وهذا ردّنا",
    body: `
      ${paragraph(`مرحباً <strong style="color:${BRAND.ink}">${escapeHtml(p.member_name)}</strong>،`)}
      ${paragraph("تلقّينا رسالتك في تطبيق شجرة عائلة المحمدعلي وهذا ردّنا:")}
      ${quoteBox(p.reply_text, { accent: BRAND.blue })}
      ${originalSection}
      ${note('لو احتجت متابعة، تقدر ترسل رسالة جديدة من شاشة "التواصل" في التطبيق.')}
    `,
  });
  const text = [
    `مرحباً ${p.member_name}،`,
    "",
    "تلقّينا رسالتك في تطبيق شجرة عائلة المحمدعلي وهذا ردّنا:",
    "",
    "─────────────",
    p.reply_text,
    "─────────────",
    p.original_message ? `\nرسالتك الأصلية:\n${p.original_message}` : "",
    "",
    "لو احتجت متابعة، تقدر ترسل رسالة جديدة من شاشة \"التواصل\" في التطبيق.",
  ].filter(Boolean).join("\n");
  return { subject, html, text };
}

function buildStatusChangedEmailForAdmin(p: StatusChangedPayload): EmailContent {
  const subject = `[سجل] تغيير حالة — ${p.member_name}`;
  const html = renderEmail({
    title: "تسجيل تغيير حالة",
    badge: "سجل إداري",
    emoji: "🗂️",
    accentColor: BRAND.indigo,
    preheader: `تغيير حالة ${p.member_name}`,
    body: `
      ${dataTable(`
        ${dataRow("العضو", escapeHtml(p.member_name), { bold: true })}
        ${dataRow("من", escapeHtml(statusArabic(p.old_status)))}
        ${dataRow("إلى", escapeHtml(statusArabic(p.new_status)), { accent: BRAND.indigo })}
      `)}
      ${note("إشعار تلقائي للأرشيف.")}
    `,
  });
  const text = `[سجل] تغيير حالة\n\nالعضو: ${p.member_name}\nمن: ${statusArabic(p.old_status)}\nإلى: ${statusArabic(p.new_status)}`;
  return { subject, html, text };
}

async function sendEmail(args: {
  resendApiKey: string;
  from: string;
  to: string[];
  subject: string;
  html: string;
  text: string;
}): Promise<{ ok: boolean; status: number; body: string }> {
  const response = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${args.resendApiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      from: args.from,
      to: args.to,
      subject: args.subject,
      html: args.html,
      text: args.text,
    }),
  });
  const raw = await response.text();
  return { ok: response.ok, status: response.status, body: raw };
}

serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  const notPost = validatePost(req);
  if (notPost) return notPost;

  try {
    // التحقق من JWT — أي مستخدم مسجّل دخول
    const auth = await authenticateRequest(req, undefined, { allowInactive: true });
    if (auth instanceof Response) return auth;

    const resendApiKey = (Deno.env.get("RESEND_API_KEY") ?? "").trim();
    const emailFrom = (Deno.env.get("CONTACT_EMAIL_FROM") ?? "").trim();
    const emailTo = (Deno.env.get("CONTACT_EMAIL_TO") ?? "").trim();

    if (!resendApiKey || !emailFrom || !emailTo) {
      console.error("Missing env: RESEND_API_KEY / CONTACT_EMAIL_FROM / CONTACT_EMAIL_TO");
      return json(500, { ok: false, message: "Email service not configured" });
    }

    const body = await parseBody<EventPayload>(req);
    if (body instanceof Response) return body;
    if (!body || typeof body !== "object") return json(400, { ok: false, message: "Invalid event" });
    if (!canSendEvent(body.type, auth.role, auth.status)) {
      return json(403, { ok: false, message: "Event not authorized" });
    }
    const memberId = body.type === "join_request" ? auth.profileId : body.member_id;
    if (typeof memberId !== "string" || !/^[0-9a-f-]{36}$/i.test(memberId)) {
      return json(400, { ok: false, message: "member_id required" });
    }
    const client = createServiceClient();
    const { data: target, error: targetError } = await client.from("profiles")
      .select("id,full_name,email,phone_number,role,status").eq("id", memberId).maybeSingle();
    if (targetError) return json(503, { ok: false, message: "Unable to verify recipient" });
    if (!target) return json(404, { ok: false, message: "Member not found" });
    if ((body.type === "role_changed" && body.new_role !== target.role) ||
        (body.type === "status_changed" && body.new_status !== target.status)) {
      return json(409, { ok: false, message: "Event does not match current member state" });
    }
    // طلبات تجريبية (20261129180000): لا بريد عن سجل تجربة
    const { data: isTest } = await client.rpc("is_test_record", { p_id: target.id });
    if (isTest === true) return json(200, { ok: true, skipped: "test_record" });
    // Names, destination and phone come only from the trusted profile.
    const payload = withVerifiedRecipient(body, target) as EventPayload;
    // status_changed (يرسله المراقب أيضاً): لا نص حرّ من المتصل في البريد — الحالة الجديدة = حالة الملف،
    // والسابقة قيمة معروفة فقط وإلا «—».
    if (payload.type === "status_changed") {
      payload.new_status = target.status;
      payload.old_status = trustedOldStatus(body.type === "status_changed" ? body.old_status : null) ?? "—";
    }
    if (payload.type === "role_changed") payload.new_role = target.role;
    if (payload.type === "contact_reply" && (typeof payload.reply_text !== "string" || payload.reply_text.length > 10000 ||
        (payload.original_message != null && (typeof payload.original_message !== "string" || payload.original_message.length > 10000)))) {
      return json(400, { ok: false, message: "Invalid reply" });
    }

    if (!payload?.type) {
      return json(400, { ok: false, message: "type is required" });
    }

    const limited = await deliveryGuard("event-notify", auth.profileId, [payload.type, target.id, target.role, target.status, payload.type === "contact_reply" ? payload.reply_text : ""], 30);
    if (limited) return limited;

    const adminRecipients = emailTo.split(",").map((v) => v.trim()).filter(Boolean);
    const results: Array<{ target: string; ok: boolean; status: number }> = [];

    if (payload.type === "join_request") {
      const content = buildJoinRequestEmail(payload as JoinRequestPayload);
      const r = await sendEmail({
        resendApiKey, from: emailFrom, to: adminRecipients,
        subject: content.subject, html: content.html, text: content.text,
      });
      results.push({ target: "admin", ok: r.ok, status: r.status });
      if (!r.ok) console.error(`Resend (admin) failed: ${r.status} — ${r.body}`);
    } else if (payload.type === "role_changed") {
      const p = payload as RoleChangedPayload;

      // إيميل للعضو (إذا عنده إيميل)
      if (p.member_email && p.member_email.trim()) {
        const content = buildRoleChangedEmailForMember(p);
        const r = await sendEmail({
          resendApiKey, from: emailFrom, to: [p.member_email.trim()],
          subject: content.subject, html: content.html, text: content.text,
        });
        results.push({ target: "member", ok: r.ok, status: r.status });
        if (!r.ok) console.error(`Resend (member) failed: ${r.status} — ${r.body}`);
      }

      // إيميل للإدارة (سجل)
      const adminContent = buildRoleChangedEmailForAdmin(p);
      const r = await sendEmail({
        resendApiKey, from: emailFrom, to: adminRecipients,
        subject: adminContent.subject, html: adminContent.html, text: adminContent.text,
      });
      results.push({ target: "admin", ok: r.ok, status: r.status });
      if (!r.ok) console.error(`Resend (admin) failed: ${r.status} — ${r.body}`);
    } else if (payload.type === "status_changed") {
      const p = payload as StatusChangedPayload;

      if (p.member_email && p.member_email.trim()) {
        const content = buildStatusChangedEmailForMember(p);
        const r = await sendEmail({
          resendApiKey, from: emailFrom, to: [p.member_email.trim()],
          subject: content.subject, html: content.html, text: content.text,
        });
        results.push({ target: "member", ok: r.ok, status: r.status });
        if (!r.ok) console.error(`Resend (member) failed: ${r.status} — ${r.body}`);
      }

      const adminContent = buildStatusChangedEmailForAdmin(p);
      const r = await sendEmail({
        resendApiKey, from: emailFrom, to: adminRecipients,
        subject: adminContent.subject, html: adminContent.html, text: adminContent.text,
      });
      results.push({ target: "admin", ok: r.ok, status: r.status });
      if (!r.ok) console.error(`Resend (admin) failed: ${r.status} — ${r.body}`);
    } else if (payload.type === "contact_reply") {
      const p = payload as ContactReplyPayload;
      if (!p.member_email || !p.member_email.trim()) {
        return json(400, { ok: false, message: "member_email is required for contact_reply" });
      }
      if (!p.reply_text || !p.reply_text.trim()) {
        return json(400, { ok: false, message: "reply_text is required" });
      }
      const content = buildContactReplyEmail(p);
      const r = await sendEmail({
        resendApiKey, from: emailFrom, to: [p.member_email.trim()],
        subject: content.subject, html: content.html, text: content.text,
      });
      results.push({ target: "member", ok: r.ok, status: r.status });
      if (!r.ok) console.error(`Resend (member) failed: ${r.status} — ${r.body}`);
    } else {
      return json(400, { ok: false, message: `Unknown type: ${(payload as { type: string }).type}` });
    }

    const allOk = results.every((r) => r.ok);
    return json(allOk ? 200 : 502, {
      ok: allOk,
      results,
      message: allOk ? "Notifications sent" : "Some notifications failed",
    });
  } catch (err) {
    console.error(`Unhandled error: ${(err as Error).message}`);
    return json(500, { ok: false, message: "An unexpected error occurred" });
  }
});
