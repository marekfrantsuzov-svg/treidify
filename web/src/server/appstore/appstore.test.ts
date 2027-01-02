import { X509Certificate, createPrivateKey, sign } from "node:crypto";
import { describe, expect, it } from "vitest";
import { TEST_INTERMEDIATE, TEST_LEAF, TEST_LEAF_KEY, TEST_ROOT } from "@/test/fixtures/appstore-test-chain";
import { appStoreProducts, productById } from "./products";
import { deriveState } from "./status";
import { APPLE_ROOT_CA_G3_PEM, APPLE_ROOT_FINGERPRINT_256, SignedDataError, verifySignedData } from "./verify";

const der = (pem: string) => new X509Certificate(pem).raw.toString("base64");
const b64 = (o: unknown) => Buffer.from(JSON.stringify(o)).toString("base64url");

function jws(payload: unknown, chain = [TEST_LEAF, TEST_INTERMEDIATE, TEST_ROOT], key = TEST_LEAF_KEY, alg = "ES256") {
  const input = `${b64({ alg, x5c: chain.map(der) })}.${b64(payload)}`;
  const sig = sign("sha256", Buffer.from(input), { key: createPrivateKey(key), dsaEncoding: "ieee-p1363" }).toString("base64url");
  return `${input}.${sig}`;
}

const roots = [TEST_ROOT];

describe("App Store signed data", () => {
  it("pins the real Apple Root CA - G3", () => {
    expect(new X509Certificate(APPLE_ROOT_CA_G3_PEM).fingerprint256).toBe(APPLE_ROOT_FINGERPRINT_256);
    expect(new X509Certificate(APPLE_ROOT_CA_G3_PEM).subject).toContain("Apple Root CA - G3");
  });

  it("accepts a correctly chained and signed payload", () => {
    expect(verifySignedData(jws({ productId: "x", n: 1 }), { roots })).toEqual({ productId: "x", n: 1 });
  });

  it("rejects the test chain when only Apple's root is trusted (production default)", () => {
    expect(() => verifySignedData(jws({ a: 1 }))).toThrow(/Untrusted root/);
  });

  it("rejects a tampered payload", () => {
    const [h, , s] = jws({ plan: "essential" }).split(".");
    expect(() => verifySignedData(`${h}.${b64({ plan: "premium" })}.${s}`, { roots })).toThrow(/Signature/);
  });

  it("rejects a broken chain, wrong algorithm and malformed input", () => {
    expect(() => verifySignedData(jws({ a: 1 }, [TEST_LEAF, TEST_ROOT, TEST_ROOT]), { roots })).toThrow(SignedDataError);
    expect(() => verifySignedData(jws({ a: 1 }, undefined, undefined, "HS256"), { roots })).toThrow(/algorithm/);
    expect(() => verifySignedData("a.b", { roots })).toThrow(/Malformed/);
    expect(() => verifySignedData(jws({ a: 1 }, [TEST_LEAF, TEST_INTERMEDIATE]), { roots })).toThrow(/chain/);
  });

  it("rejects certificates outside their validity window", () => {
    expect(() => verifySignedData(jws({ a: 1 }), { roots, now: new Date("2000-01-01") })).toThrow(/validity/);
  });
});

describe("App Store products", () => {
  it("maps the four default product ids to plans", () => {
    expect(appStoreProducts({}).map((p) => p.id)).toEqual(["com.treidify.app.essential.monthly", "com.treidify.app.essential.annual", "com.treidify.app.premium.monthly", "com.treidify.app.premium.annual"]);
    expect(productById("com.treidify.app.premium.annual", {})).toMatchObject({ plan: "premium", interval: "annual" });
    expect(productById("nope", {})).toBeNull();
  });
  it("can launch with monthly plans only", () => {
    expect(appStoreProducts({ APPLE_IAP_DISABLE_ANNUAL: "1" }).every((p) => p.interval === "monthly")).toBe(true);
  });
});

describe("subscription state", () => {
  const now = new Date("2027-01-10T00:00:00Z");
  const base = { transactionId: "2", originalTransactionId: "1", bundleId: "com.treidify.app", productId: "p" };
  it("active until the paid-through date, with trial flag", () => {
    const s = deriveState({ ...base, expiresDate: Date.parse("2027-01-12"), offerType: 1, offerDiscountType: "FREE_TRIAL" }, { autoRenewStatus: 1 }, null, now);
    expect(s).toMatchObject({ status: "active", inTrial: true, autoRenew: true });
  });
  it("expired after the paid-through date; cancelled auto-renew is reported", () => {
    expect(deriveState({ ...base, expiresDate: Date.parse("2027-01-09") }, { autoRenewStatus: 0 }, null, now)).toMatchObject({ status: "expired", autoRenew: false });
  });
  it("billing grace period keeps access until the grace end", () => {
    const s = deriveState({ ...base, expiresDate: Date.parse("2027-01-09") }, { gracePeriodExpiresDate: Date.parse("2027-01-20") }, 4, now);
    expect(s.status).toBe("grace");
    expect(s.expiresAt?.toISOString()).toBe("2027-01-20T00:00:00.000Z");
  });
  it("billing retry without grace has no access; revocation wins over everything", () => {
    expect(deriveState({ ...base, expiresDate: Date.parse("2027-01-09") }, null, 3, now).status).toBe("billing_retry");
    expect(deriveState({ ...base, expiresDate: Date.parse("2027-02-09"), revocationDate: Date.parse("2027-01-05") }, null, 1, now).status).toBe("revoked");
  });
});
