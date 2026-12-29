import { AbsoluteFill, useCurrentFrame, useVideoConfig } from "remotion";
import { BLOOD, BONE, box, drop, inked, PAPER, type P } from "./ink";
import { about, art, clamp, Cross, ease, File, Logo, Mark, mix, MONO, out, Pointer, SANS, Sheets, spring, Stamp } from "./parts";

export const DEMO = 11.6, RELEASE = 18;

// ---------------------------------------------------------------- the story, in seconds

const FOLDERS = [
  { name: "Downloads", files: ["ticket.pdf", "vesuvio.jpg", "cat.gif"], from: -9 },
  { name: "Desktop", files: ["todo.txt", "map.png", "budget.csv"], from: 4.35 },
  { name: "Naples trip", files: [] as string[], from: 7.35 },
];
const GRABS = [
  { file: "ticket.pdf", folder: 0, slot: 0, grab: 0.45, drop: 2.75 },
  { file: "vesuvio.jpg", folder: 0, slot: 1, grab: 3.3, drop: 4.0 },
  { file: "map.png", folder: 1, slot: 1, grab: 5.2, drop: 5.85 },
  { file: "budget.csv", folder: 1, slot: 2, grab: 6.35, drop: 7.0 },
];
const SHOWN = 1.75, SHAKE = 1.0, ALL = { grab: 8.25, drop: 9.1 }, CLOSE = 10.25;
const CAPTIONS: [number, string][] = [
  [-9, "Shake a file"], [1.95, "Drop it on the shelf"], [4.35, "Grab more from anywhere"], [7.45, "Drag them all out"], [9.2, "Always a copy"],
];
const SWAP = 0.45;

// ---------------------------------------------------------------- where things are, in points

interface Place { w: number; h: number; scale: number; win: { x: number; y: number; w: number; h: number }; shelf: P; caption: number }
const WIDE: Place = { w: 768, h: 432, scale: 2.5, win: { x: 38, y: 128, w: 344, h: 204 }, shelf: [446, 104], caption: 40 };
const TALL: Place = { w: 450, h: 562.5, scale: 2.4, win: { x: 53, y: 92, w: 344, h: 154 }, shelf: [96, 262], caption: 34 };
const SHELF_W = 268, HEAD = 40;

const slotAt = (p: Place, i: number): P => [p.win.x + 12 + i * 80, p.win.y + 40 + (p.win.h - 154) / 2];
const tileAt = (p: Place, i: number): P => [p.shelf[0] + 14 + (i % 3) * 80, p.shelf[1] + HEAD + Math.floor(i / 3) * 92];
const heightFor = (n: number) => HEAD + (n ? Math.ceil(n / 3) * 92 + 6 : 118) + (n > 1 ? 50 : 0);

const pointerAt = (p: Place, t: number, loop: boolean): P => {
  const file = (i: number): P => { const [x, y] = slotAt(p, i); return [x + 42, y + 40]; };
  const near: P = [p.shelf[0] - 28, p.shelf[1] + 79], [sx, sy] = p.shelf;
  const last = heightFor(GRABS.length), strip: P = [sx + 150, sy + last - 28], x: P = [sx + 25, sy + 23];
  const rest: P = [file(0)[0] + 26, file(0)[1] + 52];
  const keys: [number, P][] = [
    [0, rest], [0.35, file(0)], [0.5, file(0)], [0.95, near], [1.95, near], [2.6, [sx + 134, sy + 84]], [2.8, [sx + 134, sy + 84]],
    [3.2, file(1)], [3.35, file(1)], [3.9, [sx + 150, sy + 86]], [4.1, [sx + 150, sy + 86]],
    [5.05, file(1)], [5.25, file(1)], [5.75, [sx + 160, sy + 90]], [5.95, [sx + 160, sy + 90]],
    [6.25, file(2)], [6.4, file(2)], [6.9, [sx + 120, sy + 100]], [7.1, [sx + 120, sy + 100]],
    [8.05, strip], [8.3, strip], [9.0, [p.win.x + 176, p.win.y + 84 + (p.win.h - 154) / 2]], [9.45, [p.win.x + 176, p.win.y + 84 + (p.win.h - 154) / 2]],
    [10.1, x], [10.4, x], [DEMO, loop ? rest : x],
  ];
  let i = keys.findIndex(([at]) => at > t);
  if (i < 0) i = keys.length - 1;
  const [t0, a] = keys[Math.max(i - 1, 0)], [t1, b] = keys[i], k = ease((t - t0) / Math.max(t1 - t0, 0.001));
  // A shallow arc, as a hand would.
  const bend = Math.sin(Math.PI * k) * Math.min(Math.hypot(b[0] - a[0], b[1] - a[1]) * 0.07, 16);
  const s = t - SHAKE, shake = s > 0 && s < 0.9 ? 40 * Math.sin(2 * Math.PI * 4.45 * s) * Math.min(s / 0.1, 1, (0.9 - s) / 0.12) : 0;
  return [mix(a[0], b[0], k) + shake, mix(a[1], b[1], k) - bend];
};

// ---------------------------------------------------------------- the parts

const Splash = ({ x, y, since, seed }: { x: number; y: number; since: number; seed: number }) => {
  if (since < 0 || since > 0.45) return null;
  const k = out(since / 0.45);
  return (
    <>{Array.from({ length: 11 }, (_, i) => {
      const a = i * 2.4 + seed, far = 30 + ((i * 37 + seed * 11) % 26);
      return <circle key={i} cx={x + Math.cos(a) * far * k} cy={y + Math.sin(a) * far * k + 22 * k * k} r={(2 + (i % 3) * 1.3) * (1 - k * 0.85)} fill={BLOOD} />;
    })}</>
  );
};

const Folder = ({ p, folder, t, into, away }: { p: Place; folder: number; t: number; into: number; away: number }) => {
  const f = FOLDERS[folder], { x, y, w, h } = p.win, k = spring(into, 17), gone = ease(away / 0.2);
  if (into <= 0 || gone >= 1) return null;
  return (
    <g transform={about(x + w / 2, y + h / 2, mix(0.86, 1, k) * mix(1, 0.92, gone), mix(0.03, 0, k))} opacity={Math.min(clamp(into / 0.1), 1 - gone)}>
      <path d={inked(box(x + 5, y + 6, w, h, 12), 3, 1.1, 31 + folder)} fill={PAPER} />
      <path d={inked(box(x, y, w, h, 12), 2.4, 1.1, 23 + folder)} fill="#fff" stroke={PAPER} strokeWidth={2.6} />
      <path d={`M${x + 1} ${y + 31}H${x + w - 1}`} stroke={PAPER} strokeWidth={2} />
      {[0, 1, 2].map((i) => <circle key={i} cx={x + 17 + i * 14} cy={y + 16} r={4} fill={i ? "none" : BLOOD} stroke={i ? PAPER : BLOOD} strokeWidth={1.7} />)}
      <text x={x + w / 2} y={y + 20.5} fontFamily={MONO} fontWeight={700} fontSize={12.5} fill={PAPER} textAnchor="middle">{f.name.toUpperCase()}</text>
      {f.files.map((name, i) => {
        const g = GRABS.find((g) => g.folder === folder && g.slot === i), held = g && t > g.grab && t < g.drop;
        const [fx, fy] = slotAt(p, i);
        return <g key={name} opacity={held ? 0.4 : 1}><File name={name} x={fx} y={fy} color={PAPER} hover={g ? clamp((t - g.grab + 0.16) / 0.1) * clamp((g.drop - t) / 0.1) : 0} /></g>;
      })}
      {folder === 2 && GRABS.map((g, i) => {
        const since = t - ALL.drop - i * 0.05, s = spring(since, 17), [fx, fy] = slotAt(p, i);
        return since > 0 && <g key={g.file} transform={about(fx + 40, fy + 40, mix(0.45, 1, s), mix(-0.12, 0, s))} opacity={clamp(since / 0.1)}><File name={g.file} x={fx} y={fy} color={PAPER} /></g>;
      })}
    </g>
  );
};

const Shelf = ({ p, t, at }: { p: Place; t: number; at: (t: number) => P }) => {
  const since = t - SHOWN, gone = out((t - CLOSE) / 0.16);
  if (since <= 0 || gone >= 1) return null;
  const [x, y] = p.shelf, mid = x + SHELF_W / 2;
  const n = GRABS.filter((g) => g.drop <= t).length, landed = n ? t - GRABS[n - 1].drop : 9;
  const h = n ? mix(heightFor(n - 1), heightFor(n), out(landed / 0.2)) : heightFor(0);
  // How long a file has been held over it, as a share of the time the blood takes to rise.
  let near = 0;
  for (let i = 0; i < 12; i++) {
    const u = t - i * 0.023, [px, py] = at(u);
    if (GRABS.some((g) => u > g.grab && u < g.drop) && px > x && px < x + SHELF_W && py > y && py < y + h) near += 1 / 12;
  }
  const s = spring(since, 15), swing = since < 0.9 ? 0.32 * Math.exp(-3.4 * since) * Math.sin(17 * since) : 0;
  const all = clamp((t - ALL.grab + 0.2) / 0.1) * (t < ALL.drop ? 1 : 0), closing = clamp((t - CLOSE + 0.2) / 0.1);
  return (
    <g transform={`${about(x, y + 79, mix(0.55, 1, s))} ${about(mid, y + h / 2, mix(1, 0.8, gone))}`} opacity={Math.min(clamp(since / 0.1), 1 - gone)}>
      <g style={{ filter: "drop-shadow(0 5px 9px rgba(0,0,0,.28))" }}>
        <path d={inked(box(x + 4, y + 4, SHELF_W - 8, h - 8, 16), 3, 1, 5)} fill={PAPER} stroke={near > 0.1 ? BLOOD : "none"} strokeWidth={2.5} />
      </g>
      <Cross x={x + 25} y={y + 23} r={4.5} color={closing ? BLOOD : "#b8b8b8"} width={1.7} />
      {n === 0 ? (
        <>
          <Mark x={mid} y={y + 36} thirst={ease(near)} turn={swing} />
          <Stamp x={mid} y={y + 111} h={25} size={12.5} text="Drop it here" seed={17} />
        </>
      ) : (
        <>
          <Sheets x={x + SHELF_W - 25} y={y + 23} />
          <Stamp x={mid} y={y + 11} h={23} size={11.5} text={n === 1 ? "1 file" : `${n} files`} seed={18} since={landed} />
          {GRABS.slice(0, n).map((g, i) => {
            const k = spring(t - g.drop, 19), [fx, fy] = tileAt(p, i);
            return (
              <g key={g.file} transform={`translate(0 ${mix(-26, 0, k)}) ${about(fx + 40, fy + 44, mix(0.45, 1, k), mix(-0.12, 0, k))}`} opacity={clamp((t - g.drop) / 0.12)}>
                <File name={g.file} x={fx} y={fy} color={BONE} />
              </g>
            );
          })}
          {n > 1 && (
            <g opacity={mix(1, 0.6, all) * clamp((h - heightFor(n) + 12) / 12)}>
              <Stamp x={mid} y={y + h - 44} h={30} size={12.5} w={SHELF_W - 28} text="Drag them all" seed={21} />
            </g>
          )}
          <Splash x={tileAt(p, n - 1)[0] + 40} y={tileAt(p, n - 1)[1] + 36} since={landed} seed={n} />
        </>
      )}
    </g>
  );
};

const Scene = ({ p, t, loop }: { p: Place; t: number; loop: boolean }) => {
  const at = (u: number) => pointerAt(p, u, loop), [px, py] = at(t);
  const held = GRABS.find((g) => t > g.grab && t < g.drop), all = t > ALL.grab && t < ALL.drop;
  const press = GRABS.some((g) => t > g.grab - 0.08 && t < g.drop) || (t > ALL.grab - 0.08 && t < ALL.drop) || (t > CLOSE - 0.1 && t < CLOSE + 0.05);
  const tilt = Math.max(-0.3, Math.min(0.3, (px - at(t - 0.03)[0]) * 0.012));
  const lift = held ? out((t - held.grab) / 0.15) : out((t - ALL.grab) / 0.15);
  const back = loop ? 10.55 : 99, cap = CAPTIONS.filter(([from]) => from <= t).pop()!;
  const caption: [number, string] = loop && t > back + 0.1 ? [back + 0.1, CAPTIONS[0][1]] : cap;
  return (
    <g>
      {FOLDERS.map((f, i) => <Folder key={f.name} p={p} folder={i} t={t} into={t - f.from} away={t - (FOLDERS[i + 1]?.from ?? back) + 0.05} />)}
      {t > back && <Folder p={p} folder={0} t={-1} into={t - back} away={-9} />}
      <Stamp x={p.w / 2} y={p.caption} h={42} size={p === WIDE ? 25 : 24} text={caption[1]} seed={3 + caption[1].length} since={t - caption[0]} />
      <Shelf p={p} t={t} at={at} />
      <Splash x={p.win.x + 176} y={p.win.y + 84} since={t - ALL.drop} seed={4} />
      {(held ? [held] : all ? GRABS : []).map((g, i) => (
        <g key={g.file} transform={`translate(${px - 28 + i * 7} ${py - 28 + i * 7}) ${about(28, 0, mix(0.8, 1, lift), tilt + (all ? (i - 1.5) * 0.07 : 0))}`} opacity={0.94}>{art[g.file]}</g>
      ))}
      <Pointer x={px} y={py} down={press ? 1 : 0} />
    </g>
  );
};

/** What each app weighs to download, as drops of that area. */
const Sizes = ({ p, t }: { p: Place; t: number }) => {
  const wide = p === WIDE, big = wide ? 90 : 92, r = (mb: number) => big * Math.sqrt(mb / 37.3);
  const base = wide ? 332 : 408;
  const rows = [
    { name: "Dropover", size: "37.3 MB", mb: 37.3, x: wide ? 200 : 140, at: 0.15 },
    { name: "Perch", size: "4.7 MB", mb: 4.74, x: wide ? 420 : 290, at: 0.45 },
    { name: "Dropula", size: SIZE.text, mb: SIZE.mb, x: wide ? 610 : 388, at: 0.95 },
  ];
  return (
    <g>
      {rows.map(({ name, size, mb, x, at }) => {
        const s = spring(t - at, 15), mine = name === "Dropula", R = r(mb);
        return (
          <g key={name} opacity={clamp((t - at) / 0.1)}>
            <g transform={about(x, base, mix(0.3, 1, s))}><path d={inked(drop(x, base - R, R), Math.min(R * 0.05, 2.4), Math.max(R / 60, 0.3), 11)} fill={mine ? BONE : PAPER} /></g>
            <text x={x} y={base + 28} fontFamily={MONO} fontWeight={700} fontSize={wide ? 19 : 17} fill={mine ? BONE : PAPER} textAnchor="middle">{size}</text>
            <text x={x} y={base + 48} fontFamily={SANS} fontWeight={600} fontSize={14} fill={mine ? BONE : PAPER} textAnchor="middle">{name}</text>
          </g>
        );
      })}
      <Stamp x={p.w / 2} y={wide ? 30 : 48} h={42} size={wide ? 25 : 24} text="Download size" seed={9} since={t} bg={PAPER} ink={BONE} />
      <text x={p.w / 2} y={wide ? 410 : 505} fontFamily={SANS} fontWeight={600} fontSize={wide ? 14 : 14.5} fill={PAPER} textAnchor="middle" opacity={clamp((t - 1.5) / 0.2)}>{SIZE.rest}</text>
    </g>
  );
};
const SIZE = { mb: 0.18, text: "0.18 MB", rest: "At rest: 15 MB of memory, 0 ms of CPU." };

const Name = ({ p, t }: { p: Place; t: number }) => {
  const wide = p === WIDE, x = p.w / 2, y = wide ? 158 : 214, k = out(t / 0.6), R = mix(760, 52, k), y0 = mix(p.h / 2, y, k);
  const show = (at: number) => clamp((t - at) / 0.2);
  return (
    <g>
      <rect width={p.w} height={p.h} fill={PAPER} />
      <Logo x={x} y={y0} r={R} bite={spring(t - 0.6, 15)} />
      <text x={x} y={y + 116} fontFamily={MONO} fontWeight={800} fontSize={54} fill={BONE} textAnchor="middle" opacity={show(0.75)}>DROPULA</text>
      {(wide ? ["A floating shelf for files on your Mac. Free, written in Blood."] : ["A floating shelf for files on your Mac.", "Free, written in Blood."]).map((line, i) => (
        <text key={line} x={x} y={y + 150 + i * 24} fontFamily={SANS} fontWeight={500} fontSize={18} fill={BONE} textAnchor="middle" opacity={show(1)}>{line}</text>
      ))}
      <Stamp x={x} y={y + (wide ? 174 : 202)} h={36} size={wide ? 17 : 16.5} text="github.com/creja-it/dropula" seed={12} since={t - 1.3} />
    </g>
  );
};

const Frame = ({ children, bg }: { children: (p: Place) => React.ReactNode; bg: string }) => {
  const { width, height } = useVideoConfig(), p = width > height ? WIDE : TALL;
  return (
    <AbsoluteFill style={{ background: bg }}>
      <svg width={width} height={height} viewBox={`0 0 ${p.w} ${p.h}`} fill="none">{children(p)}</svg>
    </AbsoluteFill>
  );
};

export const Demo = () => {
  const t = useCurrentFrame() / useVideoConfig().fps;
  return <Frame bg={BONE}>{(p) => <Scene p={p} t={t} loop />}</Frame>;
};

const FLOOD = 10.6, NAME = 14.4;

export const Release = () => {
  const t = useCurrentFrame() / useVideoConfig().fps;
  return (
    <Frame bg={BONE}>
      {(p) => {
        const level = mix(p.h + 30, -40, ease((t - FLOOD) / 0.6));
        const wave = Array.from({ length: 41 }, (_, i) => `${(i * p.w) / 40} ${(level + 12 * Math.sin(i * 0.55 + t * 9) + 6 * Math.sin(i * 1.3 - t * 6)).toFixed(1)}`);
        return (
          <>
            {t < FLOOD + 0.6 && <Scene p={p} t={t} loop={false} />}
            {t > FLOOD && t < NAME && <path d={`M${wave.join("L")}L${p.w} ${p.h}H0Z`} fill={BLOOD} />}
            {t > FLOOD + 0.6 && t < NAME && <Sizes p={p} t={t - FLOOD - 0.6} />}
            {t >= NAME && <Name p={p} t={t - NAME} />}
          </>
        );
      }}
    </Frame>
  );
};
