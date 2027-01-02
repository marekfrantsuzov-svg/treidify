/**
 * Pure mapping from verified App Store data to a subscription row. Kept free of database code so it is unit tested.
 */
export interface TransactionPayload {
  transactionId: string;
  originalTransactionId: string;
  bundleId: string;
  productId: string;
  purchaseDate?: number;
  expiresDate?: number;
  revocationDate?: number;
  type?: string;
  environment?: string;
  appAccountToken?: string;
  offerType?: number;
  offerDiscountType?: string;
  inAppOwnershipType?: string;
}

export interface RenewalPayload {
  originalTransactionId?: string;
  autoRenewStatus?: number;
  gracePeriodExpiresDate?: number;
  isInBillingRetryPeriod?: boolean;
  expirationIntent?: number;
}

export type SubscriptionStatus = "active" | "grace" | "billing_retry" | "expired" | "revoked" | "refunded";

export interface DerivedState {
  status: SubscriptionStatus;
  /** When access ends: the paid-through date, or the grace-period end while Apple retries billing. */
  expiresAt: Date | null;
  autoRenew: boolean;
  inTrial: boolean;
}

/**
 * Apple status codes from App Store Server Notifications / Get All Subscription Statuses:
 * 1 active, 2 expired, 3 billing retry, 4 billing grace period, 5 revoked.
 */
export function deriveState(t: TransactionPayload, r: RenewalPayload | null, notifStatus: number | null, now = new Date()): DerivedState {
  const exp = t.expiresDate ? new Date(t.expiresDate) : null;
  const grace = r?.gracePeriodExpiresDate ? new Date(r.gracePeriodExpiresDate) : null;
  const autoRenew = r?.autoRenewStatus === undefined ? true : r.autoRenewStatus === 1;
  const inTrial = t.offerType === 1 && t.offerDiscountType === "FREE_TRIAL";
  if (t.revocationDate) return { status: "revoked", expiresAt: new Date(t.revocationDate), autoRenew: false, inTrial: false };
  if (notifStatus === 5) return { status: "revoked", expiresAt: exp, autoRenew: false, inTrial: false };
  if ((notifStatus === 4 || (grace && grace > now)) && grace && grace > now) return { status: "grace", expiresAt: grace, autoRenew, inTrial };
  if (exp && exp > now) return { status: "active", expiresAt: exp, autoRenew, inTrial };
  if (notifStatus === 3 || r?.isInBillingRetryPeriod) return { status: "billing_retry", expiresAt: exp, autoRenew, inTrial: false };
  return { status: "expired", expiresAt: exp, autoRenew, inTrial: false };
}
