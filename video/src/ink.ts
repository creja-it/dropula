// The app's own shapes, ported from native/ink.h. Here y goes down.
export const PAPER = "#0A0A0A", BLOOD = "#DC1F3A", BONE = "#F2F2F2";

export type P = [number, number];

const hash = (n: number, seed: number) => {
  let x = BigInt(Math.floor(n)) * 2654435n + BigInt(seed) * 40503n + 12345n;
  x = (x ^ (x >> 13n)) % 1000003n;
  x = (x * 48271n) % 2147483647n;
  return Number(x % 2001n) / 1000 - 1;
};

const stray = (at: number, seed: number) => {
  const n = Math.floor(at / 7), t = at / 7 - n;
  const wave = hash(n, seed) * (1 - t) + hash(n + 1, seed) * t;
  return hash(at / 3, seed + 7) > 0.86 ? wave * 0.5 - 0.5 : wave * 0.5;
};

const cache = new Map<string, string>();

/** A closed outline as an SVG path, its edge straying up to `rough` points. */
export const inked = (points: P[], rough: number, unit: number, seed: number): string => {
  const key = `${points.length}|${points[0]}|${points[points.length >> 1]}|${points[points.length - 1]}|${rough}|${unit}|${seed}`;
  const known = cache.get(key);
  if (known) return known;
  let walked = 0;
  const out: string[] = [];
  points.forEach((a, i) => {
    const b = points[(i + 1) % points.length], dx = b[0] - a[0], dy = b[1] - a[1], len = Math.hypot(dx, dy);
    if (!len) return;
    const steps = Math.max(Math.floor(len / 1.5 / unit), 1);
    for (let s = 0; s < steps; s++) {
      const t = s / steps, k = (rough ? stray((walked + len * t) / unit, seed) * rough : 0) / len;
      out.push(`${(a[0] + dx * t - dy * k).toFixed(2)} ${(a[1] + dy * t + dx * k).toFixed(2)}`);
    }
    walked += len;
  });
  const d = `M${out.join("L")}Z`;
  if (cache.size > 2000) cache.clear();
  cache.set(key, d);
  return d;
};

export const box = (x: number, y: number, w: number, h: number, r = 0): P[] => {
  if (!r) return [[x, y], [x + w, y], [x + w, y + h], [x, y + h]];
  const out: P[] = [];
  const corners: [number, number, number][] = [[x + w - r, y + r, -90], [x + w - r, y + h - r, 0], [x + r, y + h - r, 90], [x + r, y + r, 180]];
  for (const [cx, cy, from] of corners)
    for (let i = 0; i <= 8; i++) {
      const a = ((from + (i * 90) / 8) * Math.PI) / 180;
      out.push([cx + r * Math.cos(a), cy + r * Math.sin(a)]);
    }
  return out;
};

export const drop = (cx: number, cy: number, r: number): P[] => {
  const out: P[] = [];
  for (let i = 0; i <= 48; i++) {
    const a = Math.PI / 2 + Math.PI / 3 + ((4 * Math.PI) / 3) * (i / 48);
    out.push([cx + r * Math.cos(a), cy - r * Math.sin(a)]);
  }
  return [...out, [cx + r * 0.09, cy - r * 1.8], [cx, cy - r * 1.86], [cx - r * 0.09, cy - r * 1.8]];
};

export const fangs = (cx: number, cy: number, r: number): string => {
  const top = cy - r * 0.16, at = (x: number, y: number) => `${cx + r * x} ${top + r * y}`;
  return `M${at(-0.6, 0)}C${at(-0.25, 0.16)} ${at(0.25, 0.16)} ${at(0.6, 0)}L${at(0.54, 0.17)}L${at(0.36, 0.7)}L${at(0.17, 0.27)}L${at(-0.17, 0.27)}L${at(-0.36, 0.7)}L${at(-0.54, 0.17)}Z`;
};
