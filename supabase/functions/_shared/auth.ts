import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.4";
import { json } from "./cors.ts";
import { trustedProfileId, profileAllowed, type AuthOptions } from "./auth-policy.ts";

export function createServiceClient() {
  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !key) throw new Error("Missing Supabase env");
  return createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
}

export async function authenticateRequest(req: Request, allowedRoles?: string[], options: AuthOptions = {}) {
  const match = (req.headers.get("authorization") ?? "").match(/^Bearer\s+(\S+)$/i);
  if (!match) return json(401, { ok: false, message: "Missing authorization" });
  const client = createServiceClient();
  const { data: { user }, error } = await client.auth.getUser(match[1]);
  if (error || !user) return json(401, { ok: false, message: "Invalid token" });
  let profileId: string;
  try { profileId = trustedProfileId(user); }
  catch { return json(403, { ok: false, message: "Invalid profile binding" }); }
  const { data: profile, error: profileError } = await client.from("profiles")
    .select("id,role,status").eq("id", profileId).maybeSingle();
  if (profileError) return json(503, { ok: false, message: "Unable to verify account" });
  if (!profileAllowed(profile, allowedRoles, options)) return json(403, { ok: false, message: "Account not authorized" });
  return { user: { id: user.id }, profileId, role: profile?.role ?? null, status: profile?.status ?? null };
}

/**
 * صلاحية فريق الإدارة من السيرفر (`public.staff_allows`، الترحيل 20261130210000) بجلسة المستخدم نفسه (JWT الطلب)،
 * لا بمفتاح الخدمة — فالقرار قرار قاعدة البيانات (الدور + الصلاحية الفردية + القسم). null = تعذّر السؤال (أغلق).
 */
export async function staffAllows(req: Request, key: string, level: "read" | "edit"): Promise<boolean | null> {
  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const authorization = req.headers.get("authorization") ?? "";
  if (!url || !anonKey || !/^Bearer\s+\S+$/i.test(authorization)) return null;
  try {
    const client = createClient(url, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: authorization } },
    });
    const { data, error } = await client.rpc("staff_allows", { p_key: key, p_level: level });
    if (error) return null;
    return data === true;
  } catch {
    return null;
  }
}

export async function parseBody<T>(req: Request): Promise<T | Response> {
  try { return (await req.json()) as T; }
  catch { return json(400, { ok: false, message: "Invalid JSON body" }); }
}
