import { X509Certificate, createPublicKey, verify as cryptoVerify } from "node:crypto";

/**
 * Verifies App Store signed data (JWS with an x5c chain): StoreKit 2 transactions, renewal info and App Store Server
 * Notifications V2. Follows Apple's own server library: the chain must be leaf → Apple WWDR intermediate → Apple Root
 * CA - G3, the root must be byte-identical to the pinned certificate, every certificate must be within its validity
 * window, the leaf and intermediate must carry Apple's marker extensions, and the ES256 signature must verify with the
 * leaf key. Anything else is rejected, so a client can never grant itself access with a forged transaction.
 */

/** Apple Root CA - G3, from https://www.apple.com/certificateauthority/ (SHA-256 63:34:3A:BF:…:91:79). */
export const APPLE_ROOT_CA_G3_PEM = `-----BEGIN CERTIFICATE-----
MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwS
QXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9u
IEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcN
MTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBS
b290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9y
aXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49
AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtf
TjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517
IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySr
MA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gA
MGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4
at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM
6BgD56KyKA==
-----END CERTIFICATE-----`;

export const APPLE_ROOT_FINGERPRINT_256 = "63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79";

// DER encodings of the marker OIDs Apple's library checks.
const LEAF_OID = Buffer.from("060a2a864886f76364060b01", "hex"); // 1.2.840.113635.100.6.11.1 (App Store receipt signing)
const WWDR_OID = Buffer.from("060a2a864886f76364060201", "hex"); // 1.2.840.113635.100.6.2.1 (Apple WWDR intermediate)

export class SignedDataError extends Error {}

export interface VerifyOptions {
  /** Trusted roots as PEM. Defaults to Apple Root CA - G3. Tests pass their own. */
  roots?: string[];
  now?: Date;
  /** Skip the marker-extension checks (tests with self-made chains only). */
  skipAppleOids?: boolean;
}

const part = (s: string) => Buffer.from(s, "base64url");

export function verifySignedData<T = Record<string, unknown>>(jws: string, opts: VerifyOptions = {}): T {
  if (typeof jws !== "string" || jws.length > 64_000) throw new SignedDataError("Malformed signed data.");
  const pieces = jws.split(".");
  if (pieces.length !== 3) throw new SignedDataError("Malformed signed data.");
  const [h, p, s] = pieces as [string, string, string];
  let header: { alg?: string; x5c?: string[] };
  try { header = JSON.parse(part(h).toString("utf8")); } catch { throw new SignedDataError("Malformed header."); }
  if (header.alg !== "ES256") throw new SignedDataError("Unexpected algorithm.");
  if (!Array.isArray(header.x5c) || header.x5c.length !== 3) throw new SignedDataError("Unexpected certificate chain.");

  let chain: X509Certificate[];
  try { chain = header.x5c.map((c) => new X509Certificate(Buffer.from(c, "base64"))); } catch { throw new SignedDataError("Unreadable certificate chain."); }
  const [leaf, intermediate, root] = chain as [X509Certificate, X509Certificate, X509Certificate];

  const roots = (opts.roots ?? [APPLE_ROOT_CA_G3_PEM]).map((r) => new X509Certificate(r));
  if (!roots.some((r) => r.raw.equals(root.raw))) throw new SignedDataError("Untrusted root certificate.");
  const now = (opts.now ?? new Date()).getTime();
  for (const c of chain) if (Date.parse(c.validFrom) > now || Date.parse(c.validTo) < now) throw new SignedDataError("Certificate outside its validity period.");
  if (!intermediate.checkIssued(root) || !intermediate.verify(root.publicKey)) throw new SignedDataError("Intermediate not issued by the root.");
  if (!leaf.checkIssued(intermediate) || !leaf.verify(intermediate.publicKey)) throw new SignedDataError("Leaf not issued by the intermediate.");
  if (!opts.skipAppleOids && (!leaf.raw.includes(LEAF_OID) || !intermediate.raw.includes(WWDR_OID))) throw new SignedDataError("Missing Apple certificate markers.");

  const ok = cryptoVerify("sha256", Buffer.from(`${h}.${p}`), { key: createPublicKey(leaf.publicKey.export({ type: "spki", format: "pem" })), dsaEncoding: "ieee-p1363" }, part(s));
  if (!ok) throw new SignedDataError("Signature does not verify.");
  try { return JSON.parse(part(p).toString("utf8")) as T; } catch { throw new SignedDataError("Malformed payload."); }
}

/** Reads a JWS payload WITHOUT verifying it. Only for logging/diagnostics, never for decisions. */
export function peekPayload(jws: string): Record<string, unknown> | null {
  try { return JSON.parse(part(jws.split(".")[1] ?? "").toString("utf8")); } catch { return null; }
}
