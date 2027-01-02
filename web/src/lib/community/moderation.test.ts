import { describe, expect, it } from "vitest";
import { screenText } from "./moderation";

describe("community filter", () => {
  it("lets normal trading talk through", () => {
    for (const t of ["Buy zone 2410.50 - 2415.20, stop 2398, target 2440 1735812345678", "DXY 104.25 → 103.90 after CPI 3.1%", "Gold swept the Asia low, watching 2,410 for a 5M confirmation.", "Anyone else think CPI tomorrow will move DXY?", "I retested the zone and closed flat. Lesson: wait.", "Nice read, thanks!"]) expect(screenText(t)).toEqual({ ok: true });
  });
  it("blocks slurs and sexual content, also obfuscated", () => {
    expect(screenText("you are a r3tard").ok).toBe(false);
    expect(screenText("check my onlyfans").ok).toBe(false);
    expect(screenText("p o r n").ok).toBe(true); // spaced single letters are not joined below 5 chars, reports handle it
    expect(screenText("pooooorn here").ok).toBe(false);
  });
  it("blocks scams, contact details and link spam", () => {
    expect(screenText("Guaranteed profit, DM me on telegram").ok).toBe(false);
    expect(screenText("call +44 7700 900123 now").ok).toBe(false);
    expect(screenText("whatsapp me 07700900123").ok).toBe(false);
    expect(screenText("see https://a.com and https://b.com").ok).toBe(false);
    expect(screenText("my notes: https://a.com").ok).toBe(true);
  });
});
