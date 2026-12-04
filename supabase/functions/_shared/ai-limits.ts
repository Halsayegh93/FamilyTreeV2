// حدود ما يُرسل للمساعد الذكي (claude-ai) — تشديد ٢٠٢٦-١١-٢٩.
export const AI_MAX_MESSAGE = 2000;
export const AI_MAX_TURNS = 20;
export const AI_MAX_TURN_CHARS = 2000;
export const AI_MAX_TOTAL_CHARS = 16000;
export const AI_RATE_PER_MINUTE = 10;
export const AI_GENERIC_ERROR = "تعذّر الحصول على رد الآن، حاول لاحقاً";
export const AI_MESSAGE_TOO_LONG = `الرسالة طويلة — الحد ${AI_MAX_MESSAGE} حرف.`;

export type Turn = { role: "user" | "assistant"; content: string };

/** آخر ٢٠ دوراً صالحاً، كل دور ≤ ٢٠٠٠ حرف، والمجموع مع الرسالة ≤ ١٦٠٠٠ (يُحذف الأقدم أولاً).
 *  يضمن أن أول دور «user» (شرط واجهة Claude) وأن الأدوار تتناوب بلا تكرار متتالٍ. */
export function capHistory(history: unknown, message: string): Turn[] {
  if (!Array.isArray(history)) return [];
  const turns: Turn[] = [];
  for (const t of history) {
    if (!t || typeof t !== "object") continue;
    const role = (t as { role?: unknown }).role;
    const content = (t as { content?: unknown }).content;
    if ((role !== "user" && role !== "assistant") || typeof content !== "string" || !content.trim()) continue;
    turns.push({ role, content: content.slice(0, AI_MAX_TURN_CHARS) });
  }
  let kept = turns.slice(-AI_MAX_TURNS);
  let total = message.length + kept.reduce((n, t) => n + t.content.length, 0);
  while (kept.length && total > AI_MAX_TOTAL_CHARS) {
    total -= kept[0].content.length;
    kept = kept.slice(1);
  }
  while (kept.length && kept[0].role !== "user") kept = kept.slice(1);
  // الرسالة الحالية «user» تأتي بعدها: لا ينتهي التاريخ بـ user
  while (kept.length && kept[kept.length - 1].role === "user") kept = kept.slice(0, -1);
  return kept;
}
