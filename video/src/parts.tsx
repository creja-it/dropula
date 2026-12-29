import type { ReactNode } from "react";
import { BLOOD, BONE, box, drop, fangs, inked, PAPER } from "./ink";

export const MONO = 'ui-monospace, "SF Mono", Menlo, monospace';
export const SANS = '-apple-system, "SF Pro Text", system-ui, sans-serif';

export const clamp = (x: number) => Math.min(Math.max(x, 0), 1);
export const ease = (x: number) => { const t = clamp(x); return t * t * (3 - 2 * t); };
export const out = (x: number) => 1 - (1 - clamp(x)) ** 3;
export const mix = (a: number, b: number, t: number) => a + (b - a) * t;
/** From 0 to 1 with the app's bounce, `t` seconds in. */
export const spring = (t: number, damping = 15) => (t <= 0 ? 0 : 1 - Math.exp(-damping * 0.62 * t) * Math.cos(20 * t));

/** Scale and turn about a point. */
export const about = (x: number, y: number, scale: number, turn = 0) =>
  `translate(${x} ${y}) rotate(${(turn * 180) / Math.PI}) scale(${scale}) translate(${-x} ${-y})`;

export const stampWidth = (text: string, size: number) => Math.ceil(text.length * size * 0.62) + size * 1.6;

/** Capitals printed on an inked strip, centred on x. `since` is how long ago it was printed. */
export const Stamp = ({ x, y, h, size, text, seed, w, since = 9, bg = BLOOD, ink = PAPER }: {
  x: number; y: number; h: number; size: number; text: string; seed: number; w?: number; since?: number; bg?: string; ink?: string;
}) => {
  const width = w ?? stampWidth(text, size), k = size / 12;
  return (
    <g transform={about(x, y + h / 2, mix(1.3, 1, spring(since, 17)), mix(-0.07, 0, spring(since, 17)))} opacity={clamp(since / 0.06)}>
      <path d={inked(box(x - width / 2 + 2, y + 2, width - 4, h - 4), 1.8 * k, k, seed)} fill={bg} />
      <text x={x} y={y + h / 2 + size * 0.355} fontFamily={MONO} fontWeight={700} fontSize={size} fill={ink} textAnchor="middle">{text.toUpperCase()}</text>
    </g>
  );
};

export const Cross = ({ x, y, r, color, width }: { x: number; y: number; r: number; color: string; width: number }) => (
  <path d={`M${x - r} ${y - r}L${x + r} ${y + r}M${x - r} ${y + r}L${x + r} ${y - r}`} stroke={color} strokeWidth={width} strokeLinecap="round" />
);

export const Sheets = ({ x, y }: { x: number; y: number }) => (
  <g transform={`translate(${x} ${y})`} fill="none" stroke={BONE} strokeOpacity={0.75} strokeWidth={1.7} strokeLinecap="round">
    <rect x={-2} y={-2.5} width={8} height={9} rx={1.5} />
    <path d="M-2.5 3H-6V-6H2V-3" />
  </g>
);

/** The Count on the empty shelf. `thirst` fills him up, `turn` swings him. */
export const Mark = ({ x, y, thirst, turn }: { x: number; y: number; thirst: number; turn: number }) => {
  const cy = y + 41, line = inked(drop(x, cy, 17), 1.4, 1, 11), level = mix(cy + 7, cy - 39, thirst);
  return (
    <g transform={about(x, y + 10, 1, turn)}>
      <clipPath id="count"><path d={line} /></clipPath>
      <path clipPath="url(#count)" d={`M${x - 30} ${level}C${x - 6} ${level - 5} ${x + 6} ${level + 5} ${x + 30} ${level}V${cy + 80}H${x - 30}Z`} fill={BLOOD} />
      <path d={line} fill="none" stroke={thirst > 0.5 ? BLOOD : BONE} strokeWidth={2.4} />
      <path d={fangs(x, cy - 3, 15)} fill={thirst > 0.5 ? PAPER : BONE} />
    </g>
  );
};

export const Logo = ({ x, y, r, bite = 1, color = BLOOD, hole = PAPER }: { x: number; y: number; r: number; bite?: number; color?: string; hole?: string }) => (
  <g>
    <path d={inked(drop(x, y, r), r * 0.075, r / 17, 11)} fill={color} />
    <g transform={about(x, y - r * 0.16, bite)}><path d={fangs(x, y, r)} fill={hole} /></g>
  </g>
);

const page = (inside: ReactNode) => (
  <>
    <rect x={7} y={1} width={42} height={54} fill="#fff" stroke={PAPER} strokeWidth={1.6} />
    {inside}
  </>
);

/** Pictures of files, 56 by 56. */
export const art: Record<string, ReactNode> = {
  "ticket.pdf": page(
    <>
      <rect x={12} y={7} width={32} height={9} fill={BLOOD} />
      <path d="M12 23H32M12 28H38M12 33H27" stroke={PAPER} strokeWidth={2} />
      <path d="M13 41V50M16 41V50M20 41V50M22 41V50M26 41V50M31 41V50M33 41V50M37 41V50M42 41V50" stroke={PAPER} strokeWidth={1.7} />
    </>,
  ),
  "vesuvio.jpg": (
    <>
      <rect x={0} y={8} width={56} height={40} fill={BLOOD} />
      <circle cx={42} cy={19} r={5.5} fill={BONE} />
      <path d="M0 48V41L15 24L19 21L23 25L27 22L32 27L48 40L56 44V48Z" fill={PAPER} />
      <path d="M21 23L20 29L23 33L21 38" stroke={BLOOD} strokeWidth={2} fill="none" />
      <rect x={1} y={9} width={54} height={38} fill="none" stroke="#fff" strokeWidth={2} />
      <rect x={-0.5} y={7.5} width={57} height={41} fill="none" stroke={PAPER} strokeWidth={1.2} />
    </>
  ),
  "map.png": (
    <>
      <rect x={2} y={4} width={52} height={48} fill="#fff" stroke={PAPER} strokeWidth={1.6} />
      <path d="M3 38C14 30 20 44 31 36S46 28 53 31V51H3Z" fill="#cfcfcf" />
      <path d="M10 45L18 27L33 30L40 17" stroke={PAPER} strokeWidth={2} strokeDasharray="3.5 3" fill="none" />
      <circle cx={10} cy={45} r={2.8} fill={PAPER} />
      <path d="M40 19C34 12 35 7 40 7S46 12 40 19Z" fill={BLOOD} />
    </>
  ),
  "budget.csv": page(
    <>
      <rect x={12} y={7} width={32} height={7} fill={PAPER} />
      <path d="M12 21H44M12 28H44M12 35H44M12 42H44M12 49H44M23 14V49M34 14V49" stroke="#9a9a9a" strokeWidth={1.2} />
      <rect x={34.6} y={42.6} width={9.4} height={6.4} fill={BLOOD} />
    </>,
  ),
  "cat.gif": (
    <>
      <rect x={4} y={4} width={48} height={48} fill="#cfcfcf" stroke={PAPER} strokeWidth={1.6} />
      <path d="M14 47V26L17 14L25 21H31L39 14L42 26V47Z" fill={PAPER} />
      <circle cx={22.5} cy={30} r={2.6} fill={BONE} /><circle cx={33.5} cy={30} r={2.6} fill={BONE} />
      <path d="M26 36H30L28 38.5Z" fill={BLOOD} />
    </>
  ),
  "todo.txt": page(
    <path d="M12 10H36M12 16H42M12 22H31M12 28H40M12 34H25" stroke="#8a8a8a" strokeWidth={2} />,
  ),
};

/** One file with its name, 80 by 88, as on the shelf. */
export const File = ({ name, x, y, color, hover = 0 }: { name: string; x: number; y: number; color: string; hover?: number }) => (
  <g transform={`translate(${x} ${y})`}>
    {hover > 0 && <rect width={80} height={88} rx={5} fill={color} opacity={0.11 * hover} />}
    <g transform={about(40, 36, 1 + 0.07 * hover)}><g transform="translate(12 8)">{art[name]}</g></g>
    <text x={40} y={80} fontFamily={SANS} fontSize={11} fontWeight={500} fill={color} textAnchor="middle">{name}</text>
  </g>
);

export const Pointer = ({ x, y, down }: { x: number; y: number; down: number }) => (
  <g transform={`translate(${x} ${y}) scale(${1.45 - 0.17 * down})`}>
    <path d="M0 0V16.2L3.9 12.6L6.4 18.4L9.2 17.2L6.7 11.5H12Z" fill={PAPER} stroke="#fff" strokeWidth={1.5} strokeLinejoin="round" />
  </g>
);
