/**
 * Automatic filter for community posts and replies (App Store guideline 1.2: "a method for filtering objectionable
 * material from being posted"). Deliberately conservative: it blocks slurs, sexual content, threats, contact/scam
 * patterns and link spam, and asks people to rephrase. Everything else is handled by reports, blocking and the
 * moderation queue. Matching is on normalised text so simple obfuscation (l33t, spacing, repeats) is caught.
 */
const BLOCKED = [
  // slurs and hate (stems)
  "nigg", "fagg", "retard", "kike", "spic", "chink", "tranny",
  // sexual content
  "porn", "nude", "nudes", "onlyfans", "sexting", "blowjob", "xxx",
  // threats and self-harm encouragement
  "kill yourself", "kys", "i will kill", "shoot you", "rape",
  // scams common in trading communities
  "guaranteed profit", "double your money", "send me usdt", "wallet address", "dm me on telegram", "whatsapp me", "account manager wanted", "investment manager dm",
];

const LEET: Record<string, string> = { "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i" };

export function normalise(text: string) {
  return text.toLowerCase().normalize("NFKD").replace(/[\u0300-\u036f]/g, "")
    .replace(/[01345 7@$!]/g, (c) => (c === " " ? " " : LEET[c] ?? c))
    .replace(/(.)\1{2,}/g, "$1").replace(/[^a-z\s]/g, " ").replace(/\s+/g, " ").trim();
}

export type FilterResult = { ok: true } | { ok: false; reason: "language" | "links" | "contact"; message: string };

export function screenText(text: string): FilterResult {
  const links = (text.match(/https?:\/\/\S+|www\.\S+|\b[a-z0-9-]+\.(com|io|net|org|xyz|me|ly|gg)\b/gi) ?? []).length;
  if (links > 1) return { ok: false, reason: "links", message: "Posts can include at most one link." };
  // Phone numbers: international format, or digits next to "call/text/whatsapp". Prices like 2,410.50 – 2,415 pass.
  if (/(^|\s)\+\d{1,3}[\s-]?\d[\d\s-]{6,}\d/.test(text) || /\b(call|text|whatsapp|viber|signal)\b[^.\n]{0,20}\d{6,}/i.test(text) || /@[a-z0-9_]{4,}\b.*(telegram|whatsapp|signal)|t\.me\//i.test(text)) return { ok: false, reason: "contact", message: "Please don’t share phone numbers or private messaging handles in the community." };
  const n = ` ${normalise(text)} `, squashed = n.replace(/\s/g, "");
  for (const w of BLOCKED) {
    const nw = normalise(w);
    if (nw.includes(" ") ? n.includes(` ${nw} `) || n.includes(nw) : new RegExp(`\\b${nw}`).test(n) || (nw.length >= 5 && squashed.includes(nw))) {
      return { ok: false, reason: "language", message: "This post looks like it breaks the community guidelines. Please rephrase it." };
    }
  }
  return { ok: true };
}

/** Distinct reports after which content is hidden automatically until a moderator looks at it. */
export const AUTO_HIDE_REPORTS = 3;
export const REPORT_REASONS = ["spam", "harassment", "hate", "sexual", "scam", "misinformation", "other"] as const;
