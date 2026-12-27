// Checks the admin tools without touching Firebase: npm test
import assert from 'node:assert/strict';
import test from 'node:test';
import { regionOfZone, regions } from '../regions/regions.mjs';
import { plan } from './move-trips.mjs';
import { claimsFor, parse } from './set-admin.mjs';

test('an account gets one place, and only one that exists', () => {
  assert.deepEqual(parse(['a@b.in', '--country', 'India', '--state', 'Tamil Nadu']), { email: 'a@b.in', country: 'India', state: 'Tamil Nadu' });
  assert.deepEqual(parse(['a@b.lk', '--country', 'Sri Lanka']), { email: 'a@b.lk', country: 'Sri Lanka' });
  assert.deepEqual(parse(['a@b.lk', '--remove']), { email: 'a@b.lk', remove: true });
  assert.throws(() => parse(['a@b.in', '--country', 'India']), /No region "india"/);
  assert.throws(() => parse(['a@b.in', '--country', 'India', '--state', 'Kerala']), /Tamil Nadu \(india_tamil-nadu\), Sri Lanka/);
  for (const args of [[], ['a@b.in'], ['a@b.in', '--state', 'Tamil Nadu'], ['a@b.in', '--country'], ['a@b.in', '--country', '--state', 'x'], ['a@b.in', '--remove', 'x']])
    assert.throws(() => parse(args), /Usage/, args.join(' '));
});

test('changing the place leaves nothing of the old one', () => {
  const india = claimsFor({ country: 'India', state: 'Tamil Nadu' }, { admin: true, other: 1 });
  assert.deepEqual(india, { other: 1, role: 'government_admin', country: 'India', state: 'Tamil Nadu' });
  assert.deepEqual(claimsFor({ country: 'Sri Lanka' }, india), { other: 1, role: 'government_admin', country: 'Sri Lanka' });
  assert.deepEqual(claimsFor({ remove: true }, india), { other: 1 });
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
