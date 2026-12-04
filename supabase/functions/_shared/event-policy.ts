// من يرسل أي حدث بريدي عبر event-notify (تشديد ٢٠٢٦-١١-٢٩):
// contact_reply = نص حرّ يصل بريد العضو → المالك والمدير فقط.
// status_changed يبقى للمراقب (يفعّل المعلّقين من التطبيق) لكن نصّه كله من السيرفر (لا نص حرّ).
export function canSendEvent(type: string, role: string | null, status: string | null): boolean {
  if (type === "join_request") return status === "pending";
  if (status !== "active") return false;
  const roles: Record<string,string[]> = {
    role_changed: ["owner"], status_changed: ["owner","admin","monitor"],
    contact_reply: ["owner","admin"],
  };
  return (roles[type] ?? []).includes(role ?? "");
}
export function withVerifiedRecipient<T extends object>(body: T, target: { full_name: string; email: string | null; phone_number: string | null }) {
  return { ...body, member_name: target.full_name, member_email: target.email, member_phone: target.phone_number };
}
// الحالة السابقة من المتصل: قيمة معروفة فقط، وإلا لا تُعرض (لا نص حرّ في البريد).
export const KNOWN_STATUSES = ["pending", "active", "frozen"];
export function trustedOldStatus(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const v = value.trim().toLowerCase();
  return KNOWN_STATUSES.includes(v) ? v : null;
}
