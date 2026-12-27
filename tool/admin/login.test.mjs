// Signs in for real, against Firebase's local Auth emulator, then checks what
// each token may read with the project's own database rules.
//   cd tool/rules && npm install && cd ../admin && npm install && npm run test:login
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import test, { before } from 'node:test';
import { fileURLToPath } from 'node:url';
import { claimsFor, connect, save, strip } from './officers.mjs';
import { demoAccounts } from './seed-demo.mjs';

const host = process.env.FIREBASE_AUTH_EMULATOR_HOST;
assert.ok(host, 'Run this with "npm run test:login", never against a real project.');

const targaryen = createRequire(new URL('../rules/', import.meta.url))('targaryen');
const rules = JSON.parse(readFileSync(new URL('../../database.rules.json', import.meta.url), 'utf8'));
const database = targaryen.database(rules, {
  regions: { 'india_tamil-nadu': { trips: { a: { hour: 1 } } }, 'sri-lanka': { trips: { b: { hour: 1 } } } },
});

const password = `Test-${Date.now()}`;
const script = (...args) =>
  execFileSync(process.execPath, args, { cwd: fileURLToPath(new URL('.', import.meta.url)), env: { ...process.env, DEMO_PASSWORD: password }, encoding: 'utf8' });

/** What the portal's sign-in sends, and the claims Firebase signs into the token. */
async function call(path, body) {
  const answer = await fetch(`http://${host}/${path}?key=local`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
  const json = await answer.json();
  if (!answer.ok) throw new Error(json.error.message);
  return json;
}
const claims = (token) => JSON.parse(Buffer.from(token.split('.')[1], 'base64url'));
const signIn = (email, secret) => call('identitytoolkit.googleapis.com/v1/accounts:signInWithPassword', { email, password: secret, returnSecureToken: true });
const reads = (token, region) => database.as({ uid: token.user_id, token, ...token }).read(`/regions/${region}/trips`).allowed;

let auth;
before(async () => {
  auth = await connect();
  assert.match(script('seed-demo.mjs'), /tn\.admin@flowatlas\.gov: created, Tamil Nadu, India, password from DEMO_PASSWORD/);
});

test('each demo account signs in with its own profile', async () => {
  for (const account of demoAccounts()) {
    const token = claims((await signIn(account.email, password)).idToken);
    assert.equal(token.name, account.name);
    for (const [name, value] of Object.entries(claimsFor(account))) assert.deepEqual(token[name], value, name);
  }
});

test('each reads its own region and no other', async () => {
  const [tn, lk] = await Promise.all(demoAccounts().map(async (a) => claims((await signIn(a.email, password)).idToken)));
  assert.deepEqual([reads(tn, 'india_tamil-nadu'), reads(tn, 'sri-lanka')], [true, false]);
  assert.deepEqual([reads(lk, 'sri-lanka'), reads(lk, 'india_tamil-nadu')], [true, false]);
});

test('a wrong password, an unknown address and a bad address are refused', async () => {
  await assert.rejects(signIn('tn.admin@flowatlas.gov', 'wrong-password'), /INVALID_PASSWORD|INVALID_LOGIN_CREDENTIALS/);
  await assert.rejects(signIn('nobody@flowatlas.gov', password), /EMAIL_NOT_FOUND|INVALID_LOGIN_CREDENTIALS/);
  await assert.rejects(signIn('not-an-address', password), /INVALID_EMAIL/);
});

test('an account someone makes for themselves opens nothing', async () => {
  const token = claims((await call('identitytoolkit.googleapis.com/v1/accounts:signUp', { email: 'me@example.com', password, returnSecureToken: true })).idToken);
  assert.equal(token.role, undefined);
  assert.deepEqual([reads(token, 'india_tamil-nadu'), reads(token, 'sri-lanka')], [false, false]);
});

test('removing an officer ends the session and the access', async () => {
  const { idToken, refreshToken } = await signIn('sl.admin@flowatlas.gov', password);
  // Firebase compares whole seconds.
  await new Promise((done) => setTimeout(done, 1100));
  await strip(auth, 'sl.admin@flowatlas.gov');
  await assert.rejects(auth.verifyIdToken(idToken, true), { code: 'auth/id-token-revoked' });
  // The real service refuses to renew the session. The emulator renews it, but
  // the new token no longer opens anything.
  const renewed = await call('securetoken.googleapis.com/v1/token', { grant_type: 'refresh_token', refresh_token: refreshToken });
  assert.equal(reads(claims(renewed.id_token), 'sri-lanka'), false);
});

test('a new officer chooses their own password', async () => {
  const link = /https?:\S+/.exec(script('officers.mjs', 'add', 'new@example.gov.lk', '--name', 'N. Perera', '--government', 'Sri Lanka Transport Authority', '--country', 'Sri Lanka', '--region', 'National'))[0];
  await assert.rejects(signIn('new@example.gov.lk', ''), /MISSING_PASSWORD/);
  const oobCode = new URL(link).searchParams.get('oobCode');
  await call('identitytoolkit.googleapis.com/v1/accounts:resetPassword', { oobCode, newPassword: 'my own words' });
  assert.equal(reads(claims((await signIn('new@example.gov.lk', 'my own words')).idToken), 'sri-lanka'), true);
  assert.match(script('officers.mjs', 'list'), /new@example\.gov\.lk {2}N\. Perera {2}Sri Lanka Transport Authority {2}National, Sri Lanka/);
});

test('someone who signed up with an officer\'s address first gets no access', async () => {
  const email = 'early@tn.example.gov.in';
  const officer = { ...demoAccounts()[0], email };
  await call('identitytoolkit.googleapis.com/v1/accounts:signUp', { email, password: 'the strangers own', returnSecureToken: true });
  await assert.rejects(save(auth, officer), /already has an account without government access/);
  assert.equal(claims((await signIn(email, 'the strangers own')).idToken).role, undefined);

  assert.equal((await save(auth, officer, { replace: true })).created, true);
  await assert.rejects(signIn(email, 'the strangers own'), /INVALID_PASSWORD|INVALID_LOGIN_CREDENTIALS/);

  // Changing an officer's profile later keeps the account, and accounts from
  // before permissions can be brought up to date.
  assert.equal((await save(auth, officer)).created, false);
  const { uid } = await auth.getUserByEmail(email);
  await auth.setCustomUserClaims(uid, { role: 'government_admin', country: 'India', state: 'Tamil Nadu' });
  assert.equal((await save(auth, officer)).created, false);
  assert.deepEqual((await auth.getUser(uid)).customClaims, claimsFor(officer));
});

test('moving an officer to another region leaves the old one closed', async () => {
  const [tn] = demoAccounts();
  await save(auth, { ...tn, country: 'Sri Lanka', region: 'National' });
  const token = claims((await signIn(tn.email, password)).idToken);
  assert.deepEqual([reads(token, 'sri-lanka'), reads(token, 'india_tamil-nadu')], [true, false]);
});

test('demo accounts can be deleted', async () => {
  assert.match(script('seed-demo.mjs', '--remove'), /tn\.admin@flowatlas\.gov: deleted/);
  await assert.rejects(signIn('tn.admin@flowatlas.gov', password), /EMAIL_NOT_FOUND|INVALID_LOGIN_CREDENTIALS/);
});
