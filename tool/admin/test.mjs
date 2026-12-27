// Checks the admin tools without touching Firebase: npm test
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { regionId, regionOfZone, regions } from '../regions/regions.mjs';
import { plan } from './move-trips.mjs';
import { claimsFor, parse, PERMISSIONS, READING } from './officers.mjs';
import { demoAccounts } from './seed-demo.mjs';

const add = (...rest) => parse(['add', 'a@b.in', '--name', 'A. B', '--government', 'Transport', ...rest]);

test('an account gets one region, and only one that exists', () => {
  assert.deepEqual(add('--country', 'India', '--region', 'Tamil Nadu'), {
    action: 'add', replace: false, email: 'a@b.in', name: 'A. B', government: 'Transport', country: 'India', region: 'Tamil Nadu', permissions: READING,
  });
  assert.equal(add('--country', 'Sri Lanka', '--region', 'national', '--replace').region, 'National');
  assert.equal(add('--country', 'Sri Lanka', '--region', 'National', '--replace').replace, true);
  assert.deepEqual(parse(['remove', 'a@b.lk']), { action: 'remove', email: 'a@b.lk' });
  assert.deepEqual(parse(['list']), { action: 'list' });
  assert.throws(() => add('--country', 'India', '--region', 'National'), /No region "india"/);
  assert.throws(() => add('--country', 'India', '--region', 'Kerala'), /Tamil Nadu \(india_tamil-nadu\), Sri Lanka/);
  for (const args of [[], ['add'], ['add', 'a@b.in'], ['remove'], ['remove', 'a@b.in', 'x'], ['list', 'x'], ['drop', 'a@b.in']])
    assert.throws(() => parse(args), /Usage/, args.join(' '));
  for (const rest of [['--country', 'India'], ['--country', '--region', 'x'], ['--country', 'India', '--region', 'Tamil Nadu', '--state', 'x']])
    assert.throws(() => add(...rest), /Usage/, rest.join(' '));
});

test('permissions are only what was asked for', () => {
  const place = ['--country', 'India', '--region', 'Tamil Nadu'];
  assert.deepEqual(add(...place, '--can-publish').permissions, PERMISSIONS);
  assert.deepEqual(add(...place, '--permissions', 'dashboard.read, heatmap.read').permissions, ['dashboard.read', 'heatmap.read']);
  assert.throws(() => add(...place, '--permissions', 'dashboard.read,everything'), /Unknown permission: everything/);
  assert.throws(() => add(...place, '--permissions', 'heatmap.read'), /dashboard\.read/);
  assert.ok(PERMISSIONS.length <= 8, 'the database rules look at the first eight');
});

test('changing the region leaves nothing of the old one', () => {
  const officer = (country, region) => ({ government: 'G', country, region, permissions: READING });
  const india = claimsFor(officer('India', 'Tamil Nadu'), { admin: true, state: 'x', other: 1 });
  assert.deepEqual(india, { other: 1, role: 'government', country: 'India', region: 'Tamil Nadu', displayName: 'G', permissions: READING });
  assert.deepEqual(claimsFor(officer('Sri Lanka', 'national'), india), { other: 1, role: 'government', country: 'Sri Lanka', region: 'National', displayName: 'G', permissions: READING });
  assert.deepEqual(claimsFor(null, india), { other: 1 });
});

test('demo accounts are valid and carry no password', () => {
  const raw = readFileSync(new URL('demo-accounts.json', import.meta.url), 'utf8');
  assert.doesNotMatch(raw, /password/i);
  assert.deepEqual(demoAccounts().map((a) => regionId(a.country, a.region)), ['india_tamil-nadu', 'sri-lanka']);
});

test('zones are placed as the app places them', () => {
  const all = regions();
  const at = (zone) => regionOfZone(zone, all)?.id ?? null;
  assert.equal(at('1300_8021'), 'india_tamil-nadu');
  assert.equal(at('692_7987'), 'sri-lanka');
  assert.equal(at('693_7984'), 'sri-lanka'); // Colombo Fort, centre just offshore
  assert.equal(at('1297_7759'), null); // Bengaluru
  assert.equal(at(7), null);
});

test('old trips move to their own government, with new ids, and none is lost', () => {
  const trip = (originZone, destinationZone) => ({ originZone, destinationZone, hour: 1 });
  const old = {
    '-Push1': trip('1300_8021', '1297_8022'),
    '-Push2': trip('692_7987', '729_8063'),
    '-Push3': trip('1297_7759', '1300_8021'),
    '-Push4': trip('1297_7759', '1297_7759'),
    '-Push5': 'broken',
  };
  let n = 0;
  const { updates, counts, left } = plan(old, regions(), () => `new${++n}`);
  assert.deepEqual(counts, { 'Tamil Nadu': 2, 'Sri Lanka': 1 });
  assert.equal(left, 2);
  assert.deepEqual(updates, {
    'regions/india_tamil-nadu/trips/new1': old['-Push1'],
    'gov/trips/-Push1': null,
    'regions/sri-lanka/trips/new2': old['-Push2'],
    'gov/trips/-Push2': null,
    'regions/india_tamil-nadu/trips/new3': old['-Push3'],
    'gov/trips/-Push3': null,
  });
  assert.deepEqual(plan(null).updates, {});
});
