// The region files in assets/regions, for the command-line tools.
import { readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const folder = fileURLToPath(new URL('../../assets/regions/', import.meta.url));
const slug = (name) => name.toLowerCase().replaceAll(' ', '-');

/** The region of an account that covers a whole country. */
export const NATIONAL = 'National';

/** The same id as RegionConfig.idFor in the app and database.rules.json. */
export const regionId = (country, region) =>
  region.toLowerCase() === NATIONAL.toLowerCase() ? slug(country) : `${slug(country)}_${slug(region)}`;

/** Every region that has a map: its id, name and smallest areas' outlines. */
export function regions() {
  return readdirSync(folder)
    .filter((f) => f.endsWith('.geojson'))
    .map((f) => {
      const { name, features } = JSON.parse(readFileSync(folder + f, 'utf8'));
      const areas = features.filter((x) => x.properties.kind === 'area');
      const smallest = Math.max(...areas.map((x) => x.properties.level));
      return {
        id: f.replace('.geojson', ''),
        name,
        rings: areas.filter((x) => x.properties.level === smallest).flatMap((x) => x.geometry.coordinates.map((p) => p[0])),
      };
    });
}

function inside(x, y, ring) {
  let c = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const [[ax, ay], [bx, by]] = [ring[i], ring[j]];
    if (ay > y !== by > y && x < ((bx - ax) * (y - ay)) / (by - ay) + ax) c = !c;
  }
  return c;
}

function gap(x, y, ring) {
  let nearest = Infinity;
  for (let i = 1; i < ring.length; i++) {
    const [[ax, ay], [bx, by]] = [ring[i - 1], ring[i]];
    const [dx, dy] = [bx - ax, by - ay];
    const length = dx * dx + dy * dy;
    const t = length ? Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / length)) : 0;
    nearest = Math.min(nearest, Math.hypot(x - ax - t * dx, y - ay - t * dy));
  }
  return nearest;
}

/** The region a zone such as "1300_8021" is in, as RegionLoader.ofZone. */
export function regionOfZone(zone, all) {
  const m = /^(-?\d+)_(-?\d+)$/.exec(zone ?? '');
  if (!m) return null;
  const [y, x] = [(+m[1] + 0.5) * 0.01, (+m[2] + 0.5) * 0.01];
  return (
    all.find((r) => r.rings.some((ring) => inside(x, y, ring))) ??
    all.find((r) => r.rings.some((ring) => gap(x, y, ring) < 0.02)) ??
    null
  );
}
