// Gives an account access to one government's portal, or takes it away.
//
//   cd tool/admin && npm install
//   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json \
//     node set-admin.mjs officer@tn.example.gov.in --country "India" --state "Tamil Nadu"
//   … node set-admin.mjs officer@example.gov.lk --country "Sri Lanka"
//   … node set-admin.mjs officer@example.gov.lk --remove
//
// Create the account first in Firebase console > Authentication > Users. The
// service account key comes from Project settings > Service accounts. Keep it
// outside this folder and never commit it: it can read the whole database.
import { pathToFileURL } from 'node:url';
import { regionId, regions } from '../regions/regions.mjs';

const USAGE = `Usage:
  node set-admin.mjs <email> --country "Sri Lanka"
  node set-admin.mjs <email> --country "India" --state "Tamil Nadu"
  node set-admin.mjs <email> --remove`;

/** What the command line asks for. Throws with an explanation if unclear. */
export function parse(args) {
  const [email, ...rest] = args;
  if (!email?.includes('@')) throw new Error(USAGE);
  if (rest.length === 1 && rest[0] === '--remove') return { email, remove: true };
  const options = {};
  for (let i = 0; i < rest.length; i += 2) {
    const [name, value] = [rest[i], rest[i + 1]?.trim()];
    if (!['--country', '--state'].includes(name) || !value || value.startsWith('--')) throw new Error(USAGE);
    options[name.slice(2)] = value;
  }
  if (!options.country) throw new Error(USAGE);
  const id = regionId(options.country, options.state);
  const known = regions();
  if (!known.some((r) => r.id === id)) {
    throw new Error(`No region "${id}" has been set up. Set up so far: ${known.map((r) => `${r.name} (${r.id})`).join(', ')}.`);
  }
  return { email, ...options };
}

/** The account's claims afterwards. Anything unrelated to the portal stays. */
export function claimsFor({ remove, country, state }, before = {}) {
  const { admin: _, role: __, country: ___, state: ____, ...others } = before;
  return remove ? others : { ...others, role: 'government_admin', country, ...(state && { state }) };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  try {
    const request = parse(process.argv.slice(2));
    const { applicationDefault, initializeApp } = await import('firebase-admin/app');
    const { getAuth } = await import('firebase-admin/auth');
    initializeApp({ credential: applicationDefault() });
    const auth = getAuth();
    const user = await auth.getUserByEmail(request.email);
    const before = user.customClaims ?? {};
    await auth.setCustomUserClaims(user.uid, claimsFor(request, before));
    // Ends the sign-in that carries the old access. A page that is already
    // open can keep reading until its token runs out, at most an hour.
    const hadAccess = before.role === 'government_admin' || before.admin === true;
    if (hadAccess) await auth.revokeRefreshTokens(user.uid);
    console.log(
      request.remove
        ? `Removed portal access from ${request.email}. Open sessions end within an hour.`
        : `${request.email} can now open the ${request.state ?? request.country} portal, and only that one.` +
            (hadAccess ? ' Earlier access ends within an hour, and they need to sign in again.' : ''),
    );
  } catch (error) {
    console.error(error.code === 'auth/user-not-found' ? 'No account exists for that email. Create it in the Firebase console first.' : error.message);
    process.exit(1);
  }
}
