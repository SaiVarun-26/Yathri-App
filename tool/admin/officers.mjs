// Government accounts for the portal: who works for which region, and what
// they may do.
//
//   cd tool/admin && npm install
//   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json \
//     node officers.mjs add s.kumar@tn.example.gov.in --name "S. Kumar" \
//       --government "Tamil Nadu Transport Authority" --country "India" --region "Tamil Nadu"
//   … node officers.mjs add n.perera@example.gov.lk --name "N. Perera" \
//       --government "Sri Lanka Transport Authority" --country "Sri Lanka" --region "National"
//   … node officers.mjs remove n.perera@example.gov.lk
//   … node officers.mjs list
//
// The service account key comes from Firebase console > Project settings >
// Service accounts. Keep it outside this folder and never commit it: it can
// read the whole database.
import { pathToFileURL } from 'node:url';
import { NATIONAL, regionId, regions } from '../regions/regions.mjs';

export const ROLE = 'government';
export const READING = ['dashboard.read', 'analytics.read', 'heatmap.read'];
export const PERMISSIONS = [...READING, 'advisories.write'];

const USAGE = `Usage:
  node officers.mjs add <email> --name "S. Kumar" --government "Tamil Nadu Transport Authority" --country "India" --region "Tamil Nadu" [--replace]
  node officers.mjs remove <email>
  node officers.mjs list

Use --region "National" for a whole country.
Officers can read the dashboard, the analysis pages and the map. Add --can-publish to let one publish public notices,
or --permissions "dashboard.read,heatmap.read" to choose.`;

/** What the command line asks for. Throws with an explanation if unclear. */
export function parse(args) {
  const [action, email, ...rest] = args;
  if (action === 'list' && args.length === 1) return { action };
  if (!['add', 'remove'].includes(action) || !email?.includes('@')) throw new Error(USAGE);
  if (action === 'remove') {
    if (rest.length) throw new Error(USAGE);
    return { action, email };
  }
  const publish = rest.includes('--can-publish');
  const replace = rest.includes('--replace');
  const pairs = rest.filter((a) => !['--can-publish', '--replace'].includes(a));
  const options = {};
  for (let i = 0; i < pairs.length; i += 2) {
    const [name, value] = [pairs[i], pairs[i + 1]?.trim()];
    if (!['--name', '--government', '--country', '--region', '--permissions'].includes(name) || !value || value.startsWith('--')) throw new Error(USAGE);
    options[name.slice(2)] = value;
  }
  const { name, government, country, region } = options;
  if (!name || !government || !country || !region) throw new Error(USAGE);
  const permissions = options.permissions?.split(',').map((p) => p.trim()) ?? [...READING, ...(publish ? ['advisories.write'] : [])];
  return { action, replace, ...checked({ email, name, government, country, region, permissions }) };
}

const regionName = (region) => (region.toLowerCase() === NATIONAL.toLowerCase() ? NATIONAL : region);

/** The officer again, once their region and permissions are known to exist. */
export function checked(officer) {
  const known = regions();
  const id = regionId(officer.country, officer.region);
  if (!known.some((r) => r.id === id)) {
    throw new Error(`No region "${id}" has been set up. Set up so far: ${known.map((r) => `${r.name} (${r.id})`).join(', ')}.`);
  }
  const odd = officer.permissions.filter((p) => !PERMISSIONS.includes(p));
  if (odd.length) throw new Error(`Unknown permission: ${odd.join(', ')}. Choose from ${PERMISSIONS.join(', ')}.`);
  if (!officer.permissions.includes('dashboard.read')) throw new Error('Without dashboard.read the officer could not open the portal.');
  return { ...officer, region: regionName(officer.region) };
}

/** The account's claims afterwards. Anything unrelated to the portal stays. */
export function claimsFor(officer, before = {}) {
  const { admin, role, country, state, region, displayName, permissions, ...others } = before;
  return officer
    ? {
        ...others,
        role: ROLE,
        country: officer.country,
        region: regionName(officer.region),
        displayName: officer.government,
        permissions: officer.permissions,
      }
    : others;
}

/** The project's accounts, or those of a local emulator if one is named. */
export async function connect() {
  const { applicationDefault, initializeApp } = await import('firebase-admin/app');
  const { getAuth } = await import('firebase-admin/auth');
  initializeApp(process.env.FIREBASE_AUTH_EMULATOR_HOST ? { projectId: process.env.GCLOUD_PROJECT } : { credential: applicationDefault() });
  return getAuth();
}

const find = (auth, email) =>
  auth.getUserByEmail(email).catch((error) => {
    if (error.code === 'auth/user-not-found') return null;
    throw error;
  });

/**
 * Creates the account if there is none, then writes its profile.
 *
 * Anyone can sign up with an officer's address before the officer is added,
 * and would keep their way in. So an account this tool did not set up is never
 * given access: with [replace] it is deleted and a new one takes its place.
 */
export async function save(auth, officer, { password, replace = false } = {}) {
  let user = await find(auth, officer.email);
  const { role, admin } = user?.customClaims ?? {};
  // Earlier versions of this tool set the other two.
  if (user && ![ROLE, 'government_admin'].includes(role) && admin !== true) {
    if (!replace) {
      throw new Error(`${officer.email} already has an account without government access. Someone may have signed up with this address, and could still use it.
Add --replace to delete that account and make a new one.`);
    }
    await auth.deleteUser(user.uid);
    user = null;
  }
  const created = !user;
  const details = { displayName: officer.name, ...(password && { password }) };
  user = created ? await auth.createUser({ email: officer.email, ...details }) : await auth.updateUser(user.uid, details);
  const before = user.customClaims ?? {};
  await auth.setCustomUserClaims(user.uid, claimsFor(officer, before));
  // Ends any sign-in that carries earlier access. A page that is already open
  // can keep reading until its token runs out, at most an hour.
  if (!created) await auth.revokeRefreshTokens(user.uid);
  return { created };
}

/** Takes the profile away. The account itself stays, without any access. */
export async function strip(auth, email) {
  const user = await find(auth, email);
  if (!user) throw new Error(`No account exists for ${email}.`);
  await auth.setCustomUserClaims(user.uid, claimsFor(null, user.customClaims ?? {}));
  await auth.revokeRefreshTokens(user.uid);
}

async function list(auth) {
  let page;
  do {
    page = await auth.listUsers(1000, page?.pageToken);
    for (const u of page.users) {
      const c = u.customClaims ?? {};
      if (c.role === ROLE) console.log(`${u.email}  ${u.displayName ?? ''}  ${c.displayName}  ${c.region}, ${c.country}  ${(c.permissions ?? []).join(' ')}${u.disabled ? '  disabled' : ''}`);
    }
  } while (page.pageToken);
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  try {
    const { action, replace, ...officer } = parse(process.argv.slice(2));
    const auth = await connect();
    if (action === 'list') await list(auth);
    else if (action === 'remove') {
      await strip(auth, officer.email);
      console.log(`Removed portal access from ${officer.email}. Open sessions end within an hour.`);
    } else {
      const { created } = await save(auth, officer, { replace });
      const place = officer.region === NATIONAL ? officer.country : officer.region;
      console.log(`${officer.email} can open the ${place} dashboard, and only that one.`);
      if (created) {
        // Nobody else ever knows the officer's password.
        console.log(`Send them this link to choose a password:\n${await auth.generatePasswordResetLink(officer.email)}`);
      } else console.log('If they were signed in, that ends within an hour and they sign in again.');
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
