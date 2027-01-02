/**
 * Creates a signed-up, verified, approved test account with the labelled sample trading account on a LOCAL server,
 * for the iOS UI tests and Simulator screenshots in CI. Refuses to run against anything but localhost, so it can
 * never write to production. Prints the credentials as JSON.
 *
 *   E2E_BASE_URL=http://localhost:3000 DATABASE_URL=postgres://… npx tsx scripts/seed-ios-screens.ts
 */
import postgres from "postgres";

const base = process.env.E2E_BASE_URL ?? "http://localhost:3000";
if (!/^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(base)) throw new Error(`Refusing to seed ${base}: local servers only.`);
const dbUrl = process.env.DATABASE_URL ?? "";
if (!/@(localhost|127\.0\.0\.1)[:/]/.test(dbUrl)) throw new Error("Refusing to seed a non-local database.");

const email = `ios-screens-${Date.now()}@example.com`;
const password = "a-long-test-passphrase-42";
const H = { "Content-Type": "application/json", Origin: base };

async function outboxLink(part: string) {
  for (let i = 0; i < 80; i++) {
    const html = (await (await fetch(`${base}/dev/outbox`)).text()).replaceAll("&amp;", "&");
    for (const b of html.split('data-testid="mail"').filter((x) => x.includes(email))) {
      const m = b.match(new RegExp(`https?://[^\\s"<]*${part}[^\\s"<]*`));
      if (m) return m[0];
    }
    await new Promise((r) => setTimeout(r, 250));
  }
  throw new Error("verification mail not found");
}

async function main() {
  const up = await fetch(`${base}/api/auth/sign-up/email`, { method: "POST", headers: H, body: JSON.stringify({ name: "Alex Morgan", email, password }) });
  if (!up.ok) throw new Error(`sign-up ${up.status} ${await up.text()}`);
  await fetch(await outboxLink("/api/auth/verify-email"), { redirect: "manual" });

  const sql = postgres(dbUrl, { max: 1 });
  try {
    const [u] = await sql<{ id: string }[]>`select id from "user" where email = ${email}`;
    await sql`insert into membership (user_id, status, approved_at, approved_by) values (${u!.id}, 'approved', now(), 'ios-ci') on conflict (user_id) do update set status = 'approved'`;
    await sql`insert into access_grant (user_id, kind, plan, starts_at, ends_at, granted_by) values (${u!.id}, 'complimentary', 'premium', now(), now() + interval '7 days', 'ios-ci')`;
  } finally { await sql.end(); }

  const si = await fetch(`${base}/api/auth/sign-in/email`, { method: "POST", headers: H, body: JSON.stringify({ email, password }) });
  const token = si.headers.get("set-auth-token") ?? ((await si.json()) as { token?: string }).token;
  if (!token) throw new Error("no token");
  const A = { ...H, Authorization: `Bearer ${token}` };
  const me = await fetch(`${base}/api/mobile/v1/me`, { method: "PATCH", headers: A, body: JSON.stringify({ timezone: "Europe/Tallinn", experience: "intermediate", instruments: ["XAUUSD", "EURUSD", "NAS100"], riskAcknowledged: true, aiConsent: false }) });
  if (!me.ok) throw new Error(`profile ${me.status}`);
  const demo = await fetch(`${base}/api/mobile/v1/accounts/demo`, { method: "POST", headers: A });
  if (!demo.ok) throw new Error(`demo ${demo.status} ${await demo.text()}`);
  await fetch(`${base}/api/mobile/v1/community`, { method: "POST", headers: A, body: JSON.stringify({ text: "Watching the 1H demand zone on gold before CPI. Waiting for a 5M change of character, no chasing." }) });
  console.log(JSON.stringify({ email, password }));
}

main().catch((e) => { console.error(e); process.exit(1); });
