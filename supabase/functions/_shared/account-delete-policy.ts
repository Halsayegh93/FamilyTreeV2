// وضع الإدارة في delete-account ({request_id}) — تشديد ٢٠٢٦-١١-٢٩.
// المنفّذ: مالك أو مدير بحساب مفعّل. الطلب: قدّمه العضو عن نفسه (requester_id = member_id).
export type DeleteCaller = { role: string | null; status: string | null };
export type DeleteRequestRow = { requester_id: string | null; member_id: string | null };
export function adminDeleteCallerRefusal(caller: DeleteCaller): string | null {
  if (caller.role !== "owner" && caller.role !== "admin") return "not_allowed";
  if (caller.status !== "active") return "not_allowed";
  return null;
}
export function adminDeleteRequestRefusal(row: DeleteRequestRow): string | null {
  if (!row.member_id || !row.requester_id) return "not_self_request";
  return row.requester_id.toLowerCase() === row.member_id.toLowerCase() ? null : "not_self_request";
}
