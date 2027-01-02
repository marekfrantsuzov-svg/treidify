import "server-only";
import { es256Jwt, p8Key } from "../mobile/es256";
import { APP_BUNDLE_ID } from "../appstore/products";

/**
 * Sign in with Apple server calls. The client secret is an ES256 JWT made from the Sign in with Apple key
 * (APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY), valid for at most 6 months. Apple requires apps that offer
 * Sign in with Apple to revoke the user's tokens when the account is deleted; revokeAppleAuthorization does that.
 */
export function appleKeyConfigured(env = process.env) {
  return Boolean(env.APPLE_TEAM_ID && env.APPLE_KEY_ID && env.APPLE_PRIVATE_KEY);
}

export function appleClientSecret(clientId: string, env = process.env, now = Date.now()) {
  if (!appleKeyConfigured(env)) throw new Error("Sign in with Apple key is not configured.");
  const iat = Math.floor(now / 1000);
  return es256Jwt({ kid: env.APPLE_KEY_ID }, { iss: env.APPLE_TEAM_ID, iat, exp: iat + 60 * 60 * 24 * 150, aud: "https://appleid.apple.com", sub: clientId }, p8Key(env.APPLE_PRIVATE_KEY!));
}

/**
 * Exchanges a fresh authorization code from the app (the user re-confirms with Apple before deleting the account) for
 * a refresh token, then revokes it. Returns false when it could not be done; deletion goes ahead either way and the
 * user can also remove Treidify in Settings › Apple ID › Sign in with Apple.
 */
export async function revokeAppleAuthorization(authorizationCode: string): Promise<boolean> {
  if (!appleKeyConfigured()) return false;
  const clientId = APP_BUNDLE_ID();
  const secret = appleClientSecret(clientId);
  const form = (o: Record<string, string>) => new URLSearchParams(o).toString();
  try {
    const tok = await fetch("https://appleid.apple.com/auth/token", {
      method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: form({ client_id: clientId, client_secret: secret, code: authorizationCode, grant_type: "authorization_code" }), signal: AbortSignal.timeout(10_000),
    });
    const j = (await tok.json().catch(() => ({}))) as { refresh_token?: string; access_token?: string };
    const token = j.refresh_token ?? j.access_token;
    if (!tok.ok || !token) return false;
    const rev = await fetch("https://appleid.apple.com/auth/revoke", {
      method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: form({ client_id: clientId, client_secret: secret, token, token_type_hint: j.refresh_token ? "refresh_token" : "access_token" }), signal: AbortSignal.timeout(10_000),
    });
    return rev.ok;
  } catch { return false; }
}
