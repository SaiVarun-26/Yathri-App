// Moves trips from before regions, at gov/trips, to the government each one
// belongs to, at regions/{region}/trips. Needed once, after the new database
// rules are deployed and before the old list is wanted on a dashboard.
//
//   cd tool/admin && npm install
//   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json \
//     node move-trips.mjs https://<project>.firebasedatabase.app
//   … add --apply to make the change. Without it, this only counts.
//
// Nothing is deleted without a copy: trips outside every region stay at
// gov/trips, where no app or dashboard can read them. Each moved trip gets a
// new random id, because the oldest ids reveal the moment of upload.
import { randomUUID } from 'node:crypto';
import { pathToFileURL } from 'node:url';
import { regionOfZone, regions } from '../regions/regions.mjs';

/** Database paths to write in one go, with a count for each region. */
export function plan(trips, all = regions(), newId = randomUUID) {
  const updates = {};
  const counts = {};
  let left = 0;
  for (const [id, trip] of Object.entries(trips ?? {})) {
    const region = regionOfZone(trip?.originZone, all) ?? regionOfZone(trip?.destinationZone, all);
    if (!region) {
      left++;
      continue;
    }
    updates[`regions/${region.id}/trips/${newId()}`] = trip;
    updates[`gov/trips/${id}`] = null;
    counts[region.name] = (counts[region.name] ?? 0) + 1;
  }
  return { updates, counts, left };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const [databaseURL, flag] = process.argv.slice(2);
  if (!databaseURL?.startsWith('https://') || (flag && flag !== '--apply')) {
    console.error('Usage: node move-trips.mjs <database URL> [--apply]');
    process.exit(1);
  }
  const { applicationDefault, deleteApp, initializeApp } = await import('firebase-admin/app');
  const { getDatabase } = await import('firebase-admin/database');
  const app = initializeApp({ credential: applicationDefault(), databaseURL });
  try {
    const db = getDatabase(app);
    const { updates, counts, left } = plan((await db.ref('gov/trips').get()).val());
    const apply = flag === '--apply';
    for (const [name, n] of Object.entries(counts)) console.log(`${name}: ${n} trips ${apply ? 'moved' : 'to move'}`);
    if (left) console.log(`Outside every region: ${left}, left where they are`);
    if (!Object.keys(updates).length) console.log('Nothing to move.');
    else if (apply) {
      // Both halves of a move are always in the same write.
      const paths = Object.entries(updates);
      for (let i = 0; i < paths.length; i += 1000) await db.ref().update(Object.fromEntries(paths.slice(i, i + 1000)));
      console.log('Done.');
    } else console.log('Nothing has been changed. Run again with --apply to move them.');
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
  await deleteApp(app);
}
