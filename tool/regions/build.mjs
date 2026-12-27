// Builds a region's dataset, the GeoJSON file in assets/regions.
//
//   cd tool/regions
//   node build.mjs specs/india_tamil-nadu.json "TAMIL NADU_DISTRICTS.geojson" ../../assets/regions/india_tamil-nadu.geojson
//   node build.mjs specs/sri-lanka.json ne_10m_admin_1_states_provinces.geojson ../../assets/regions/sri-lanka.geojson
//
// The spec says where the borders come from, which property of the source file
// holds each level of the geography, and lists the towns. See docs/regions.md,
// "Adding a government region".
//
// Borders shared by two areas are simplified once and used by both, so
// neighbours never overlap or leave a gap. Larger areas, such as provinces,
// are joined from the smallest ones and so follow the same lines.
const TOLERANCE = 0.004; // degrees, about 440 m
const MIN_ISLAND = 0.002; // square degrees; smaller islands are left out

/** Twice the area, negative for a clockwise ring. */
const signed = (r) => {
  let a = 0;
  for (let i = 0, j = r.length - 1; i < r.length; j = i++) a += r[j][0] * r[i][1] - r[i][0] * r[j][1];
  return a;
};
const area = (r) => Math.abs(signed(r) / 2);

function simplify(line) {
  const keep = new Uint8Array(line.length);
  keep[0] = keep[line.length - 1] = 1;
  const stack = [[0, line.length - 1]];
  while (stack.length) {
    const [a, b] = stack.pop();
    const [ax, ay] = line[a];
    const dx = line[b][0] - ax;
    const dy = line[b][1] - ay;
    const length = Math.hypot(dx, dy);
    let far = 0;
    let at = -1;
    for (let i = a + 1; i < b; i++) {
      const px = line[i][0] - ax;
      const py = line[i][1] - ay;
      const d = length < 1e-9 ? Math.hypot(px, py) : Math.abs(px * dy - py * dx) / length;
      if (d > far) [far, at] = [d, i];
    }
    if (far > TOLERANCE) {
      keep[at] = 1;
      stack.push([a, at], [at, b]);
    }
  }
  return line.filter((_, i) => keep[i]);
}

const inside = (x, y, r) => {
  let c = false;
  for (let i = 0, j = r.length - 1; i < r.length; j = i++)
    if (r[i][1] > y !== r[j][1] > y && x < ((r[j][0] - r[i][0]) * (y - r[i][1])) / (r[j][1] - r[i][1]) + r[i][0]) c = !c;
  return c;
};

/** The point furthest from every edge: where a label fits best. */
function labelPoint(r) {
  const xs = r.map((p) => p[0]);
  const ys = r.map((p) => p[1]);
  const [x0, x1, y0, y1] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
  let best = [-1, 0, 0];
  for (let i = 1; i < 40; i++)
    for (let j = 1; j < 40; j++) {
      const x = x0 + ((x1 - x0) * i) / 40;
      const y = y0 + ((y1 - y0) * j) / 40;
      if (!inside(x, y, r)) continue;
      let d = Infinity;
      for (const [px, py] of r) d = Math.min(d, Math.hypot(px - x, py - y));
      if (d > best[0]) best = [d, x, y];
    }
  return [best[1], best[2]];
}

const round = (p) => p.map((n) => Math.round(n * 1000) / 1000);
const text = (p) => p.join(',');

/** Three decimals (about 110 m), without repeats, anticlockwise. */
function tidy(ring) {
  const out = [];
  for (const p of ring.map(round)) if (!out.length || text(out[out.length - 1]) !== text(p)) out.push(p);
  if (out.length > 1 && text(out[0]) === text(out[out.length - 1])) out.pop();
  return signed(out) < 0 ? out.reverse() : out;
}

/** The outline around several areas: every edge that only one of them has. */
function join(rings) {
  const next = new Map();
  for (const r of rings)
    r.forEach((p, i) => {
      const [a, b] = [text(p), text(r[(i + 1) % r.length])];
      if (next.get(b)?.has(a)) next.get(b).delete(a);
      else (next.get(a) ?? next.set(a, new Set()).get(a)).add(b);
    });
  const out = [];
  for (const [start, ends] of next)
    while (ends.size) {
      const ring = [];
      let at = start;
      do {
        ring.push(at.split(',').map(Number));
        const to = next.get(at).values().next().value;
        next.get(at).delete(to);
        at = to;
      } while (at !== start);
      if (signed(ring) > 0) out.push(ring);
    }
  return out.sort((a, b) => area(b) - area(a)).filter((r, i) => i === 0 || area(r) >= MIN_ISLAND);
}

const slug = (name) => name.toLowerCase().replace(/[^a-z]+/g, '-');

export function build(spec, geojson) {
  const key = (p) => p[0].toFixed(5) + ',' + p[1].toFixed(5);
  const nameAt = (f, level) => {
    const raw = f.properties[level.key];
    return level.names?.[raw] ?? raw;
  };
  const smallest = spec.levels.length - 1;
  const areas = geojson.features
    .filter((f) => Object.entries(spec.select ?? {}).every(([k, v]) => f.properties[k] === v))
    .map((f) => {
      const g = f.geometry;
      const polygons = g.type === 'Polygon' ? [g.coordinates] : g.coordinates;
      const rings = [];
      for (const [outer] of polygons) {
        const ring = [];
        for (const p of outer) if (!ring.length || key(ring[ring.length - 1]) !== key(p)) ring.push(p);
        if (key(ring[0]) === key(ring[ring.length - 1])) ring.pop();
        rings.push(ring);
      }
      rings.sort((a, b) => area(b) - area(a));
      return {
        names: spec.levels.map((l) => nameAt(f, l)),
        rings: rings.filter((r, i) => i === 0 || area(r) >= MIN_ISLAND),
      };
    })
    .sort((a, b) => (a.names[smallest] < b.names[smallest] ? -1 : 1));

  // A vertex where the set of neighbours differs between rings is a junction.
  const near = new Map();
  for (const d of areas)
    for (const r of d.rings)
      r.forEach((p, i) => {
        const k = key(p);
        if (!near.has(k)) near.set(k, new Set());
        near.get(k).add(key(r[(i + 1) % r.length])).add(key(r[(i + r.length - 1) % r.length]));
      });

  for (const d of areas) {
    const rings = d.rings.map((r) => {
      let cuts = r.map((p, i) => (near.get(key(p)).size > 2 ? i : -1)).filter((i) => i >= 0);
      if (cuts.length < 2) cuts = [0, r.length >> 1];
      const out = [];
      cuts.forEach((from, n) => {
        const to = cuts[(n + 1) % cuts.length];
        const arc = [r[from]];
        for (let i = from; i !== to; ) arc.push(r[(i = (i + 1) % r.length)]);
        // The same direction whichever area asks, for the same result.
        const flip = key(arc[0]) > key(arc[arc.length - 1]);
        const s = simplify(flip ? arc.reverse() : arc);
        if (flip) s.reverse();
        out.push(...s.slice(0, -1));
      });
      return out;
    });
    d.label = labelPoint(rings[0]);
    d.rings = rings.map(tidy);
  }

  const feature = (properties, geometry) => ({ type: 'Feature', properties, geometry });
  const shape = (level, names, rings, label = labelPoint(rings[0])) =>
    feature(
      {
        kind: 'area',
        level,
        id: slug(names[level]),
        name: names[level],
        ...(level > 0 && { parent: slug(names[level - 1]) }),
        label: round(label),
      },
      { type: 'MultiPolygon', coordinates: rings.map((r) => [[...r, r[0]]]) },
    );
  const features = [];
  for (let level = 0; level < smallest; level++) {
    const groups = Map.groupBy(areas, (d) => d.names[level]);
    for (const name of [...groups.keys()].sort()) {
      const members = groups.get(name);
      features.push(shape(level, members[0].names, join(members.flatMap((d) => d.rings))));
    }
  }
  for (const d of areas) features.push(shape(smallest, d.names, d.rings, d.label));

  const ids = features.map((f) => f.properties.id);
  const twice = ids.find((id, i) => ids.indexOf(id) !== i);
  if (twice) throw new Error(`Two areas would share the id "${twice}". Give one another name in the spec.`);

  const point = (lat, lng) => ({ type: 'Point', coordinates: [lng, lat] });
  for (const [name, lat, lng, radiusKm] of spec.cities)
    features.push(feature({ kind: 'city', id: slug(name), name, radiusKm }, point(lat, lng)));
  for (const [name, lat, lng] of spec.places) features.push(feature({ kind: 'place', name }, point(lat, lng)));

  const { name, source } = spec;
  return `{"type":"FeatureCollection","name":${JSON.stringify(name)},"source":${JSON.stringify(source)},"features":[\n${features
    .map((f) => JSON.stringify(f))
    .join(',\n')}\n]}\n`;
}

if (typeof process !== 'undefined' && process.argv?.[2]) {
  const { readFileSync, writeFileSync } = await import('node:fs');
  const [spec, source, target] = process.argv.slice(2);
  if (!target) {
    console.error('Usage: node build.mjs <spec.json> <borders.geojson> <output.geojson>');
    process.exit(1);
  }
  const out = build(JSON.parse(readFileSync(spec, 'utf8')), JSON.parse(readFileSync(source, 'utf8')));
  writeFileSync(target, out);
  const kinds = Map.groupBy(JSON.parse(out).features, (f) => f.properties.kind + (f.properties.level ?? ''));
  console.log(`${target}: ${[...kinds].map(([k, v]) => `${v.length} ${k}`).join(', ')}, ${(out.length / 1024).toFixed(0)} KB`);
}
