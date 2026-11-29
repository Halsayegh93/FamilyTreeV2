// مستلم admin-reply-email (تشديد ٢٠٢٦-١١-٢٩): يطابق تماماً (بلا حالة أحرف، بعد القصّ) بريداً
// مخزّناً لرسالة تواصل بعينها — سطر «وسيلة التواصل:» في details (كما تكتبه التطبيقات)
// أو بريد ملف العضو صاحب الرسالة. لا مطابقة جزئية.
export function normalizeEmail(value: unknown): string {
  return typeof value === "string" ? value.trim().toLowerCase() : "";
}
export function contactLineValues(details: unknown): string[] {
  if (typeof details !== "string") return [];
  const out: string[] = [];
  for (const raw of details.split(/\r?\n/)) {
    const t = raw.trim();
    for (const prefix of ["وسيلة التواصل:", "preferred contact:"]) {
      if (t.toLowerCase().startsWith(prefix)) {
        const v = t.slice(prefix.length).trim();
        if (v) out.push(v);
      }
    }
  }
  return out;
}
export function recipientMatches(to: string, details: unknown, profileEmail: unknown): boolean {
  const want = normalizeEmail(to);
  if (!want) return false;
  if (contactLineValues(details).some((v) => normalizeEmail(v) === want)) return true;
  return normalizeEmail(profileEmail) === want;
}
