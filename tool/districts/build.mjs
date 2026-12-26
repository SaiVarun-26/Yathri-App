// Builds lib/features/government/domain/tamil_nadu_districts.g.dart.
//
//   node build.mjs "TAMIL NADU_DISTRICTS.geojson" > ../../lib/features/government/domain/tamil_nadu_districts.g.dart
//
// Source: https://github.com/datta07/INDIAN-SHAPEFILES (MIT licence), file
// STATES/TAMIL NADU/TAMIL NADU_DISTRICTS.geojson, all 38 districts.
//
// Borders shared by two districts are simplified once and used by both, so
// neighbours never overlap or leave a gap.
const TOLERANCE = 0.004; // degrees, about 440 m
const MIN_ISLAND = 0.002; // square degrees; smaller islands are left out
const NAMES = { Tuticorin: 'Thoothukudi', Villupuram: 'Viluppuram', 'The Nilgiris': 'Nilgiris' };

const area = (r) => {
  let a = 0;
  for (let i = 0, j = r.length - 1; i < r.length; j = i++) a += r[j][0] * r[i][1] - r[i][0] * r[j][1];
  return Math.abs(a / 2);
};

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

/** Google's encoded polyline format, three decimals (about 110 m). */
function encode(ring) {
  let out = '';
  const put = (n) => {
    let v = n < 0 ? ~(n << 1) : n << 1;
    while (v >= 0x20) {
      out += String.fromCharCode((0x20 | (v & 0x1f)) + 63);
      v >>= 5;
    }
    out += String.fromCharCode(v + 63);
  };
  let [lat, lng] = [0, 0];
  for (const [x, y] of ring) {
    const [a, b] = [Math.round(y * 1000), Math.round(x * 1000)];
    if (out && a === lat && b === lng) continue;
    put(a - lat);
    put(b - lng);
    [lat, lng] = [a, b];
  }
  return out;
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
  return [best[2], best[1]];
}

export function build(geojson) {
  const key = (p) => p[0].toFixed(5) + ',' + p[1].toFixed(5);
  const districts = geojson.features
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
        name: NAMES[f.properties.dtname] ?? f.properties.dtname,
        rings: rings.filter((r, i) => i === 0 || area(r) >= MIN_ISLAND),
      };
    })
    .sort((a, b) => (a.name < b.name ? -1 : 1));

  // A vertex where the set of neighbours differs between rings is a junction.
  const near = new Map();
  for (const d of districts)
    for (const r of d.rings)
      r.forEach((p, i) => {
        const k = key(p);
        if (!near.has(k)) near.set(k, new Set());
        near.get(k).add(key(r[(i + 1) % r.length])).add(key(r[(i + r.length - 1) % r.length]));
      });

  let points = 0;
  const rows = districts.map((d) => {
    const rings = d.rings.map((r) => {
      let cuts = r.map((p, i) => (near.get(key(p)).size > 2 ? i : -1)).filter((i) => i >= 0);
      if (cuts.length < 2) cuts = [0, r.length >> 1];
      const out = [];
      cuts.forEach((from, n) => {
        const to = cuts[(n + 1) % cuts.length];
        const arc = [r[from]];
        for (let i = from; i !== to; ) arc.push(r[(i = (i + 1) % r.length)]);
        // The same direction whichever district asks, for the same result.
        const flip = key(arc[0]) > key(arc[arc.length - 1]);
        const s = simplify(flip ? arc.reverse() : arc);
        if (flip) s.reverse();
        out.push(...s.slice(0, -1));
      });
      points += out.length;
      return out;
    });
    const id = d.name.toLowerCase().replace(/[^a-z]+/g, '-');
    const [lat, lng] = labelPoint(rings[0]);
    const shapes = rings.map((r) => `\n    r'${encode(r)}',`).join('');
    return `  District('${id}', '${d.name}', ${lat.toFixed(3)}, ${lng.toFixed(3)}, [${shapes}\n  ]),`;
  });

  return {
    points,
    count: districts.length,
    dart: `// Generated by tool/districts/build.mjs. Do not edit by hand.
//
// District boundaries from https://github.com/datta07/INDIAN-SHAPEFILES,
// Copyright (c) 2022, MIT licence (see tool/districts/LICENCE). Simplified to
// about 440 m.
part of 'district.dart';

const _districts = <District>[
${rows.join('\n')}
];
`,
  };
}

if (typeof process !== 'undefined' && process.argv?.[2]) {
  const { readFileSync } = await import('node:fs');
  const { dart, count, points } = build(JSON.parse(readFileSync(process.argv[2], 'utf8')));
  process.stdout.write(dart);
  console.error(`${count} districts, ${points} points`);
}
