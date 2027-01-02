import { createPrivateKey, sign, type KeyObject } from "node:crypto";

const b64url = (b: Buffer | string) => Buffer.from(b).toString("base64url");

/** Reads a .p8 private key from an env value: raw PEM, PEM with literal \n, or the base64 of the PEM. */
export function p8Key(value: string): KeyObject {
  let pem = value.trim().replace(/\\n/g, "\n");
  if (!pem.includes("BEGIN")) pem = Buffer.from(pem, "base64").toString("utf8");
  return createPrivateKey(pem);
}

/**
 * A compact ES256 JWT, signed with an Apple .p8 key. Used for the Sign in with Apple client secret, APNs provider
 * tokens and the App Store Server API. Nothing here is logged.
 */
export function es256Jwt(header: Record<string, unknown>, claims: Record<string, unknown>, key: KeyObject): string {
  const input = `${b64url(JSON.stringify({ alg: "ES256", ...header }))}.${b64url(JSON.stringify(claims))}`;
  const sig = sign("sha256", Buffer.from(input), { key, dsaEncoding: "ieee-p1363" });
  return `${input}.${b64url(sig)}`;
}
