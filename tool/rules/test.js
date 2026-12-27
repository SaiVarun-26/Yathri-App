// Checks database.rules.json without touching Firebase.
//   cd tool/rules && npm install && npm test
const targaryen = require('targaryen');
const { readFileSync } = require('fs');
const { join } = require('path');

const rules = JSON.parse(readFileSync(join(__dirname, '../../database.rules.json'), 'utf8'));
const now = Date.now();
const hour = Math.floor((now - 3 * 3600e3) / 1800000) * 1800000;
const id = '3f2a9c1e-5b7d-4e8a-9c21-7d4e5f6a8b90';
const taken = id.replace('3', '4');

const TN = '/regions/india_tamil-nadu';
const LK = '/regions/sri-lanka';
const db = targaryen.database(
  rules,
  { regions: { 'india_tamil-nadu': { trips: { [taken]: { hour: 1 } } }, 'sri-lanka': { trips: { [taken]: { hour: 1 } } } } },
  now,
);

const account = (uid, claims) => ({ uid, token: claims, ...claims });
const citizen = { uid: 'u1', provider: 'anonymous', token: {} };
const reading = ['dashboard.read', 'analytics.read', 'heatmap.read'];
const officer = (country, region = 'National', permissions = [...reading, 'advisories.write']) =>
  account('gov', { role: 'government', country, region, displayName: 'Transport Authority', permissions });
const tamilNadu = officer('India', 'Tamil Nadu');
const sriLanka = officer('Sri Lanka');

let bad = 0;
const check = (name, want, result) => {
  if (result.allowed !== want) bad++;
  console.log(result.allowed === want ? 'ok  ' : 'FAIL', name, result.allowed === want ? '' : result.info || '');
};
const write = (who, path, value) => db.as(who).write(path, value);
const read = (who, path) => db.as(who).read(path);

console.log('Trips');
const trip = { originZone: '1300_8022', destinationZone: '1301_8025', mode: 'bus', distanceKm: 4.5, hour, durationMin: 25 };
const at = `${TN}/trips/${id}`;
check('citizen writes a good summary', true, write(citizen, at, trip));
check('and one for another government', true, write(citizen, `${LK}/trips/${id}`, trip));
check('signed-out write refused', false, write(null, at, trip));
check('push id (timestamp) refused', false, write(citizen, `${TN}/trips/-NabcdefghijklmnopQR`, trip));
check('exact distance refused', false, write(citizen, at, { ...trip, distanceKm: 4.37 }));
check('exact time refused', false, write(citizen, at, { ...trip, hour: hour + 61000 }));
check('exact duration refused', false, write(citizen, at, { ...trip, durationMin: 23 }));
check('extra field (lat) refused', false, write(citizen, at, { ...trip, lat: 13.08 }));
check('uid field refused', false, write(citizen, at, { ...trip, uid: 'u1' }));
check('future hour refused', false, write(citizen, at, { ...trip, hour: hour + 24 * 3600e3 }));
check('overwrite refused', false, write(citizen, `${TN}/trips/${taken}`, trip));
check('delete refused, even by its own officer', false, write(tamilNadu, `${TN}/trips/${taken}`, null));
check('badly named region refused', false, write(citizen, `/regions/Tamil Nadu/trips/${id}`, trip));
check('anything else under a region refused', false, write(citizen, `${TN}/notes/x`, 'a'));
check('the shared list from before regions is closed', false, write(citizen, `/gov/trips/${id}`, trip));

console.log('Each government sees only its own trips');
check('Tamil Nadu reads Tamil Nadu', true, read(tamilNadu, `${TN}/trips`));
check('Sri Lanka reads Sri Lanka', true, read(sriLanka, `${LK}/trips`));
check('Tamil Nadu cannot read Sri Lanka', false, read(tamilNadu, `${LK}/trips`));
check('Sri Lanka cannot read Tamil Nadu', false, read(sriLanka, `${TN}/trips`));
check('nor one record of it', false, read(sriLanka, `${TN}/trips/${taken}`));
check('nobody reads every region', false, read(tamilNadu, '/regions'));
check('nor a whole region with its future data', false, read(tamilNadu, TN));
check('capitals in a claim do not matter', true, read(officer('SRI LANKA', 'national'), `${LK}/trips`));
check('all of India cannot read one state', false, read(officer('India'), `${TN}/trips`));
check('a state cannot read its country', false, read(officer('Sri Lanka', 'Western'), `${LK}/trips`));
check('a later client is separate without new rules', true, read(officer('India', 'Kerala'), '/regions/india_kerala/trips'));
check('and cannot read its neighbour', false, read(officer('India', 'Kerala'), `${TN}/trips`));
check('a similar name is not enough', false, read(officer('India', 'Tamil Nadu North'), `${TN}/trips`));
check('citizen cannot read trips', false, read(citizen, `${TN}/trips`));
check('signed-out cannot read trips', false, read(null, `${TN}/trips`));
check('a place without the role is not enough', false, read(account('x', { country: 'Sri Lanka' }), `${LK}/trips`));
check('nor another role', false, read(account('x', { role: 'citizen', country: 'Sri Lanka' }), `${LK}/trips`));
check('nor the role without a place', false, read(account('x', { role: 'government', permissions: reading }), `${LK}/trips`));
check('nor a country without a region', false, read(account('x', { role: 'government', country: 'Sri Lanka', permissions: reading }), `${LK}/trips`));
check('the earlier admin claims open nothing', false, read(account('x', { admin: true }), `${TN}/trips`));
check('nor the earlier role', false, read(account('x', { role: 'government_admin', country: 'Sri Lanka', region: 'National', permissions: reading }), `${LK}/trips`));

console.log('Permissions');
const only = (...permissions) => officer('Sri Lanka', 'National', permissions);
check('dashboard.read is enough to read trips', true, read(only('dashboard.read'), `${LK}/trips`));
check('wherever it is in the list', true, read(only('a', 'b', 'c', 'd', 'e', 'f', 'g', 'dashboard.read'), `${LK}/trips`));
check('no permissions, no trips', false, read(only(), `${LK}/trips`));
check('nor with other permissions only', false, read(only('analytics.read', 'heatmap.read', 'advisories.write'), `${LK}/trips`));
check('nor without the list', false, read(account('x', { role: 'government', country: 'Sri Lanka', region: 'National' }), `${LK}/trips`));
check('a citizen cannot use the claims of a profile they wrote themselves', false, read({ ...citizen, role: 'government', country: 'Sri Lanka', region: 'National', permissions: reading }, `${LK}/trips`));
check('an officer cannot read the old shared list', false, read(tamilNadu, '/gov/trips'));

console.log('Public notices');
const alert = { type: 'weather', title: 'Heavy rain', message: 'Avoid low roads', issuedAt: { '.sv': 'timestamp' }, expiresAt: now + 1e7 };
check('officer posts at home', true, write(tamilNadu, `${TN}/alerts/a1`, alert));
check('officer cannot post elsewhere', false, write(tamilNadu, `${LK}/alerts/a1`, alert));
check('officer withdraws at home', true, write(sriLanka, `${LK}/alerts/a1`, null));
check('officer cannot withdraw elsewhere', false, write(sriLanka, `${TN}/alerts/a1`, null));
check('an officer who may only read cannot post', false, write(officer('India', 'Tamil Nadu', reading), `${TN}/alerts/a1`, alert));
check('nor withdraw', false, write(officer('Sri Lanka', 'National', reading), `${LK}/alerts/a1`, null));
check('citizen cannot post', false, write(citizen, `${TN}/alerts/a1`, alert));
check('citizen reads notices', true, read(citizen, `${TN}/alerts`));

console.log('Private backups and offers');
const own = { id: 't', start: now - 9e5, end: now, mode: 'car', confidence: 0.8, distanceM: 5123.4, maxSpeedMps: 14.2, movingSeconds: 800, originZone: '1300_8022', destinationZone: '1301_8025', costInr: 38.2, userCorrected: false, shared: true, updated: now };
check('own trip backup', true, write(citizen, '/users/u1/trips/t', own));
check('own trip with route refused', false, write(citizen, '/users/u1/trips/t', { ...own, route: [{ lat: 1 }] }));
check("someone else's trip refused", false, write(citizen, '/users/u2/trips/t', own));
check('delete own trips', true, write(citizen, '/users/u1/trips', null));
check('officer cannot read a user', false, read(tamilNadu, '/users/u1'));

console.log('Profiles');
const stamp = { '.sv': 'timestamp' };
const google = (uid, email) => ({ uid, provider: 'google.com', token: { email, firebase: { sign_in_provider: 'google.com' } } });
const asha = google('u1', 'asha@example.com');
const guest = { uid: 'u1', provider: 'anonymous', token: { firebase: { sign_in_provider: 'anonymous' } } };
const profile = { uid: 'u1', displayName: 'Asha', email: 'asha@example.com', photoURL: 'https://example.com/a.jpg', country: 'IN', consent: false, createdAt: stamp, lastLogin: stamp };
const mine = '/users/u1/profile';
check('first sign-in creates a profile', true, write(asha, mine, profile));
const { photoURL, displayName, ...bare } = profile;
check('also without a photo or a name', true, write(asha, mine, bare));
check('a guest has no profile', false, write(guest, mine, profile));
check("someone else's profile refused", false, write(google('u2', 'asha@example.com'), mine, profile));
check('another uid inside it refused', false, write(asha, mine, { ...profile, uid: 'u2' }));
check('another email than their own refused', false, write(asha, mine, { ...profile, email: 'x@example.com' }));
check('a made-up joining date refused', false, write(asha, mine, { ...profile, createdAt: now - 1e9 }));
check('a phone number or anything else refused', false, write(asha, mine, { ...profile, phone: '1' }));
check('a badly written country refused', false, write(asha, mine, { ...profile, country: 'India' }));
const known = targaryen.database(rules, { users: { u1: { profile: { ...profile, createdAt: now - 1e9, lastLogin: now - 1e6 } } } }, now);
const change = (who, value) => known.as(who).update(mine, value);
check('the next sign-in updates it', true, change(asha, { displayName: 'Asha R', lastLogin: stamp, consent: true }));
check('the joining date cannot change', false, change(asha, { createdAt: stamp }));
check('changing the sharing choice alone', true, change(asha, { consent: true }));
check('they read their own', true, known.as(asha).read(mine));
check('another citizen cannot', false, known.as(google('u2', 'b@example.com')).read(mine));
check('an officer cannot', false, known.as(tamilNadu).read(mine));
check('nor can any officer list people', false, known.as(sriLanka).read('/users'));
check('they delete everything of theirs', true, known.as(asha).write('/users/u1', null));

check('citizen reads offers', true, read(citizen, '/offers'));
check('nobody writes offers from an app', false, write(tamilNadu, '/offers/x', { title: 'a' }));

console.log(bad ? `${bad} FAILED` : 'ALL PASS');
process.exit(bad ? 1 : 0);
