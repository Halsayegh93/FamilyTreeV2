/** Supported OTP destinations: Kuwait mobile and Saudi mobile, in international format.
 * Do not infer a country from a local number or silently accept unsupported routes.
 */
export function normalizeSMSPhone(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const phone = value.replace(/^\+|^00/, "");
  return /^(965[4569][0-9]{7}|9665[0-9]{8})$/.test(phone) ? phone : null;
}
