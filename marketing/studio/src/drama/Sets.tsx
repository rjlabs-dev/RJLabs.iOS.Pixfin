// The sets, flat and outlined: the flat's living room, the high street and the park at dusk, and a
// family house's hallway in the afternoon. Each is an SVG group in its own world coordinates; a
// shot's camera frames part of it.

import type React from "react";
import { random } from "remotion";
import { INK } from "./Person";

const LINE = 6;

export const ROOM = { width: 2000, height: 1920, floor: 1380 };
export const STREET = { width: 3400, height: 1920, kerb: 1600 };
export const PARK = { width: 2400, height: 1920 };

const Glow: React.FC<{ id: string; x: number; y: number; r: number; color: string; strength?: number }> = ({ id, x, y, r, color, strength = 0.55 }) => (
  <>
    <defs>
      <radialGradient id={id}>
        <stop offset="0%" stopColor={color} stopOpacity={strength} />
        <stop offset="100%" stopColor={color} stopOpacity={0} />
      </radialGradient>
    </defs>
    <circle cx={x} cy={y} r={r} fill={`url(#${id})`} />
  </>
);

const DuskSky: React.FC<{ id: string; width: number; height: number; stops?: readonly string[] }> = ({
  id,
  width,
  height,
  stops = ["#262463", "#5B3F8E", "#B4598A", "#F4935F"],
}) => (
  <>
    <defs>
      <linearGradient id={id} x1="0" y1="0" x2="0" y2="1">
        {stops.map((color, index) => (
          <stop key={color} offset={`${(index / (stops.length - 1)) * 100}%`} stopColor={color} />
        ))}
      </linearGradient>
    </defs>
    <rect x={0} y={0} width={width} height={height} fill={`url(#${id})`} />
  </>
);

const Stars: React.FC<{ seed: string; width: number; height: number; count: number; frame: number }> = ({ seed, width, height, count, frame }) => (
  <>
    {Array.from({ length: count }, (_, index) => {
      const twinkle = 0.45 + 0.4 * Math.sin(frame / 14 + index * 1.7);
      return (
        <circle
          key={index}
          cx={random(`${seed}x${index}`) * width}
          cy={random(`${seed}y${index}`) * height}
          r={2 + random(`${seed}r${index}`) * 3}
          fill="#FFF6D8"
          opacity={twinkle}
        />
      );
    })}
  </>
);

// ---------------------------------------------------------------------------------------------
// The living room: sofa on the left, window, bookshelf, the front door on the right.

export const Room: React.FC<{ frame: number; doorOpen: number }> = ({ frame, doorOpen }) => {
  const { width, height, floor } = ROOM;
  return (
    <g>
      <rect x={0} y={0} width={width} height={floor} fill="#F1D3A6" />
      {Array.from({ length: 21 }, (_, index) => (
        <rect key={index} x={index * 100 + 40} y={0} width={18} height={floor} fill="#E8C392" opacity={0.6} />
      ))}
      <rect x={0} y={floor - 220} width={width} height={220} fill="#E2B77F" />
      <rect x={0} y={floor - 232} width={width} height={16} fill="#C99A5E" />
      <rect x={0} y={floor} width={width} height={height - floor} fill="#B97F52" />
      {Array.from({ length: 7 }, (_, row) => (
        <path key={row} d={`M 0 ${floor + 40 + row * 80} L ${width} ${floor + 40 + row * 80}`} stroke="#A06A42" strokeWidth={5} />
      ))}
      <rect x={0} y={floor - 10} width={width} height={22} fill="#7E5233" />

      {/* Window, dusk outside */}
      <g>
        <rect x={620} y={250} width={460} height={540} rx={12} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
        <svg x={644} y={274} width={412} height={492} viewBox="0 0 412 492">
          <DuskSky id="roomSky" width={412} height={492} />
          <Stars seed="room" width={412} height={220} count={10} frame={frame} />
          <circle cx={300} cy={130} r={40} fill="#FFF1C9" opacity={0.9} />
          {[0, 70, 140, 200, 270, 330].map((x, index) => (
            <rect key={x} x={x} y={300 - (index % 3) * 50} width={64} height={260} fill="#2D2550" />
          ))}
          {[20, 90, 150, 220, 290, 350].map((x, index) => (
            <rect key={x} x={x} y={330 - (index % 3) * 40} width={14} height={18} fill="#FFD36E" opacity={0.85} />
          ))}
        </svg>
        <path d="M 850 274 L 850 766 M 644 520 L 1056 520" stroke="#FFFFFF" strokeWidth={16} />
        <path d="M 600 230 Q 640 520 590 820 L 540 820 Q 560 520 540 230 Z" fill="#D2556B" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
        <path d="M 1100 230 Q 1060 520 1110 820 L 1160 820 Q 1140 520 1160 230 Z" fill="#D2556B" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
        <rect x={520} y={214} width={660} height={22} rx={11} fill="#7E5233" stroke={INK} strokeWidth={LINE} />
      </g>

      {/* Pictures */}
      <rect x={200} y={360} width={220} height={170} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
      <rect x={218} y={378} width={184} height={134} fill="#8FD3EA" />
      <path d="M 260 450 Q 300 410 350 445 L 375 425 L 372 470 L 350 455 Q 300 490 260 450 Z" fill="#F7A23B" stroke={INK} strokeWidth={4} />
      <rect x={250} y={590} width={120} height={150} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
      <circle cx={310} cy={665} r={40} fill="#F4C95D" />

      {/* Bookshelf */}
      <g>
        <rect x={1170} y={480} width={260} height={900} fill="#9C6A45" stroke={INK} strokeWidth={LINE} />
        {[0, 1, 2, 3].map((shelf) => (
          <g key={shelf}>
            <rect x={1186} y={500 + shelf * 215} width={228} height={195} fill="#7A4F31" />
            {Array.from({ length: 7 }, (_, index) => {
              const tall = 130 + random(`b${shelf}${index}`) * 55;
              const colors = ["#E05D5D", "#4E8FD9", "#F2B33D", "#3FA37A", "#8C5BD6", "#F08A5D", "#2FA79B"];
              return (
                <rect
                  key={index}
                  x={1192 + index * 31}
                  y={695 + shelf * 215 - tall}
                  width={27}
                  height={tall}
                  fill={colors[(index + shelf * 2) % colors.length]}
                  stroke={INK}
                  strokeWidth={3}
                />
              );
            })}
            <rect x={1170} y={695 + shelf * 215} width={260} height={16} fill="#B98559" stroke={INK} strokeWidth={4} />
          </g>
        ))}
      </g>

      {/* Lamp and its light */}
      <Glow id="roomLamp" x={1060} y={760} r={420} color="#FFD98A" strength={0.5} />
      <path d="M 1060 820 L 1060 1360" stroke={INK} strokeWidth={14} />
      <ellipse cx={1060} cy={1366} rx={70} ry={18} fill="#4B3B5C" stroke={INK} strokeWidth={LINE} />
      <path d="M 990 700 L 1130 700 L 1100 820 L 1020 820 Z" fill="#FFE6A8" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />

      {/* Plant */}
      <g>
        {[-40, -10, 25, 55].map((angle, index) => (
          <ellipse key={index} cx={110 + angle * 1.6} cy={1080 - index * 10} rx={34} ry={110} transform={`rotate(${angle} 110 1200)`} fill={index % 2 ? "#4F9A5B" : "#3E8550"} stroke={INK} strokeWidth={5} />
        ))}
        <path d="M 50 1200 L 170 1200 L 150 1360 L 70 1360 Z" fill="#E07A4F" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
      </g>

      {/* Rug */}
      <ellipse cx={700} cy={1560} rx={560} ry={120} fill="#E9A176" stroke={INK} strokeWidth={LINE} />
      <ellipse cx={700} cy={1560} rx={460} ry={84} fill="none" stroke="#F6C9A0" strokeWidth={14} />

      {/* Sofa */}
      <g>
        <rect x={200} y={930} width={840} height={290} rx={60} fill="#5873D1" stroke={INK} strokeWidth={LINE} />
        <rect x={250} y={1130} width={740} height={160} rx={30} fill="#6A86E3" stroke={INK} strokeWidth={LINE} />
        <path d="M 620 1135 L 620 1285" stroke={INK} strokeWidth={4} opacity={0.6} />
        <rect x={160} y={1060} width={130} height={300} rx={50} fill="#5873D1" stroke={INK} strokeWidth={LINE} />
        <rect x={950} y={1060} width={130} height={300} rx={50} fill="#5873D1" stroke={INK} strokeWidth={LINE} />
        <rect x={240} y={1280} width={760} height={80} rx={20} fill="#4A62B8" stroke={INK} strokeWidth={LINE} />
        <rect x={290} y={980} width={170} height={150} rx={40} fill="#F2B33D" stroke={INK} strokeWidth={LINE} transform="rotate(-10 375 1055)" />
      </g>

      {/* The front door */}
      <g>
        <rect x={1490} y={540} width={360} height={840} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
        <rect x={1510} y={560} width={320} height={820} fill="#1E1A33" />
        <rect x={1510} y={560} width={320} height={820} fill="#FFB36B" opacity={0.25 * doorOpen} />
        <g transform={`translate(1510 0) scale(${1 - 0.82 * doorOpen} 1) translate(-1510 0)`}>
          <rect x={1510} y={560} width={320} height={820} fill="#A4663F" stroke={INK} strokeWidth={LINE} />
          <rect x={1550} y={610} width={240} height={300} rx={8} fill="#B87A4F" stroke={INK} strokeWidth={4} />
          <rect x={1550} y={960} width={240} height={360} rx={8} fill="#B87A4F" stroke={INK} strokeWidth={4} />
          <circle cx={1790} cy={990} r={20} fill="#F4C95D" stroke={INK} strokeWidth={5} />
        </g>
        <rect x={1880} y={720} width={90} height={14} rx={7} fill="#7E5233" stroke={INK} strokeWidth={4} />
        <path d="M 1900 734 Q 1880 860 1910 940 L 1960 940 Q 1975 860 1950 734 Z" fill="#D2556B" stroke={INK} strokeWidth={5} />
      </g>
    </g>
  );
};

// ---------------------------------------------------------------------------------------------
// The high street at dusk: far skyline, shopfronts, lamps, pavement and road.

const SHOPS = [
  { x: 0, w: 520, h: 760, wall: "#6B5B95", awning: "#E8574F", sign: "BAKERY" },
  { x: 540, w: 460, h: 860, wall: "#4F6A9C", awning: "#F2B33D", sign: "BOOKS" },
  { x: 1020, w: 560, h: 720, wall: "#7A5C7E", awning: "#2FA79B", sign: "CAFÉ" },
  { x: 1600, w: 480, h: 900, wall: "#556F8F", awning: "#F08A5D", sign: "FLOWERS" },
  { x: 2100, w: 540, h: 780, wall: "#6E5A8A", awning: "#5873D1", sign: "PIZZA" },
  { x: 2660, w: 740, h: 840, wall: "#4E6286", awning: "#E8574F", sign: "MARKET" },
];

export const Street: React.FC<{ frame: number; parallax: number }> = ({ frame, parallax }) => {
  const { width, kerb } = STREET;
  const ground = 1260;
  return (
    <g>
      <DuskSky id="streetSky" width={width} height={ground} />
      <Stars seed="street" width={width} height={500} count={40} frame={frame} />
      <circle cx={2700 + parallax * 0.6} cy={260} r={70} fill="#FFF1C9" opacity={0.95} />
      <g transform={`translate(${parallax * 0.5} 0)`}>
        {Array.from({ length: 18 }, (_, index) => (
          <rect key={index} x={index * 210 - 200} y={640 - random(`sky${index}`) * 220} width={200} height={700} fill="#352B5E" />
        ))}
      </g>
      {SHOPS.map((shop) => {
        const top = ground - shop.h;
        return (
          <g key={shop.sign}>
            <rect x={shop.x} y={top} width={shop.w} height={shop.h} fill={shop.wall} stroke={INK} strokeWidth={LINE} />
            {[0, 1].map((row) =>
              [0, 1, 2].map((col) => (
                <rect
                  key={`${row}${col}`}
                  x={shop.x + 40 + col * ((shop.w - 80) / 3)}
                  y={top + 50 + row * 150}
                  width={(shop.w - 80) / 3 - 30}
                  height={100}
                  rx={6}
                  fill={random(`${shop.sign}${row}${col}`) > 0.35 ? "#FFD36E" : "#2C2450"}
                  stroke={INK}
                  strokeWidth={4}
                />
              )),
            )}
            <rect x={shop.x + 30} y={ground - 360} width={shop.w - 60} height={300} fill="#FFE3A0" stroke={INK} strokeWidth={LINE} />
            <rect x={shop.x + 30} y={ground - 360} width={shop.w - 60} height={300} fill="#FFB36B" opacity={0.35} />
            <path
              d={`M ${shop.x + 10} ${ground - 400} L ${shop.x + shop.w - 10} ${ground - 400} L ${shop.x + shop.w - 30} ${ground - 330} L ${shop.x + 30} ${ground - 330} Z`}
              fill={shop.awning}
              stroke={INK}
              strokeWidth={LINE}
              strokeLinejoin="round"
            />
            {Array.from({ length: Math.floor((shop.w - 40) / 60) }, (_, index) => (
              <rect key={index} x={shop.x + 30 + index * 60} y={ground - 400} width={30} height={70} fill="#FFFFFF" opacity={0.35} />
            ))}
            <rect x={shop.x + shop.w / 2 - 110} y={ground - 470} width={220} height={60} rx={10} fill="#FDF4E3" stroke={INK} strokeWidth={5} />
            <text x={shop.x + shop.w / 2} y={ground - 428} textAnchor="middle" fontSize={34} fontWeight={800} fill="#3A2F55" fontFamily="SF Pro Rounded, sans-serif">
              {shop.sign}
            </text>
          </g>
        );
      })}
      <rect x={0} y={ground} width={width} height={kerb - ground} fill="#9C93B5" />
      {Array.from({ length: 30 }, (_, index) => (
        <path key={index} d={`M ${index * 120} ${ground} L ${index * 120 - 60} ${kerb}`} stroke="#877EA3" strokeWidth={5} />
      ))}
      <rect x={0} y={kerb} width={width} height={34} fill="#B9B1CE" stroke={INK} strokeWidth={LINE} />
      <rect x={0} y={kerb + 34} width={width} height={400} fill="#3D3A55" />
      {Array.from({ length: 12 }, (_, index) => (
        <rect key={index} x={index * 320 + 40} y={kerb + 160} width={160} height={18} fill="#E9E3C9" />
      ))}
      {[420, 1260, 2100, 2940].map((x) => (
        <Lamp key={x} id={`street${x}`} x={x} top={620} base={ground + 230} />
      ))}
    </g>
  );
};

export const Lamp: React.FC<{ id: string; x: number; top: number; base: number }> = ({ id, x, top, base }) => (
  <g>
    <Glow id={`${id}glow`} x={x} y={top + 40} r={360} color="#FFD98A" strength={0.6} />
    <path d={`M ${x} ${top + 70} L ${x} ${base}`} stroke="#2A2845" strokeWidth={22} />
    <rect x={x - 30} y={base - 20} width={60} height={30} rx={8} fill="#2A2845" />
    <path d={`M ${x - 45} ${top + 70} L ${x + 45} ${top + 70} L ${x + 30} ${top} L ${x - 30} ${top} Z`} fill="#FFF0B8" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
    <path d={`M ${x - 40} ${top} L ${x + 40} ${top} L ${x} ${top - 34} Z`} fill="#2A2845" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
  </g>
);

export const Bush: React.FC<{ x: number; y: number; scale?: number; tint?: string }> = ({ x, y, scale = 1, tint = "#3F8A4E" }) => (
  <g transform={`translate(${x} ${y}) scale(${scale})`}>
    {[
      [-200, -40, 130],
      [-80, -110, 150],
      [70, -100, 150],
      [190, -30, 130],
      [0, 0, 170],
    ].map(([cx, cy, r], index) => (
      <circle key={index} cx={cx} cy={cy} r={r} fill={index % 2 ? tint : "#4C9A5A"} stroke={INK} strokeWidth={LINE} />
    ))}
    <rect x={-330} y={60} width={660} height={700} fill={tint} />
    {[-150, -30, 110].map((cx, index) => (
      <path key={index} d={`M ${cx} ${-60 + index * 10} q 20 -30 40 0`} stroke="#6DBB72" strokeWidth={8} fill="none" strokeLinecap="round" />
    ))}
  </g>
);

// ---------------------------------------------------------------------------------------------
// The park at dusk: tree line, grass, a winding path, a bench, a lamp, fireflies.

export const Park: React.FC<{ frame: number }> = ({ frame }) => {
  const { width, height } = PARK;
  const horizon = 1080;
  return (
    <g>
      <DuskSky id="parkSky" width={width} height={horizon + 40} stops={["#1F2259", "#4B3A86", "#9C4E86", "#E9845F"]} />
      <Stars seed="park" width={width} height={520} count={34} frame={frame} />
      <circle cx={520} cy={300} r={64} fill="#FFF1C9" opacity={0.95} />
      {Array.from({ length: 16 }, (_, index) => (
        <circle key={index} cx={index * 170 - 40} cy={horizon - 30 - random(`tree${index}`) * 120} r={150 + random(`treeR${index}`) * 60} fill="#26324F" />
      ))}
      <rect x={0} y={horizon} width={width} height={height - horizon} fill="#3F6E4A" />
      <rect x={0} y={horizon} width={width} height={70} fill="#355E40" />
      <path d={`M ${width * 0.15} ${height} C ${width * 0.4} 1500, ${width * 0.75} 1300, ${width * 0.9} ${horizon + 20} L ${width * 0.97} ${horizon + 20} C ${width * 0.85} 1320, ${width * 0.6} 1560, ${width * 0.55} ${height} Z`} fill="#C9B48E" stroke={INK} strokeWidth={LINE} />
      <Lamp id="parkLamp" x={560} top={560} base={1360} />
      {/* Bench */}
      <g>
        <rect x={820} y={1120} width={700} height={44} rx={14} fill="#B8743F" stroke={INK} strokeWidth={LINE} />
        <rect x={820} y={1180} width={700} height={44} rx={14} fill="#B8743F" stroke={INK} strokeWidth={LINE} />
        <rect x={880} y={1220} width={26} height={110} fill="#3C3550" stroke={INK} strokeWidth={4} />
        <rect x={1434} y={1220} width={26} height={110} fill="#3C3550" stroke={INK} strokeWidth={4} />
        <rect x={800} y={1310} width={740} height={50} rx={14} fill="#C9844C" stroke={INK} strokeWidth={LINE} />
        <rect x={860} y={1355} width={30} height={170} fill="#3C3550" stroke={INK} strokeWidth={4} />
        <rect x={1450} y={1355} width={30} height={170} fill="#3C3550" stroke={INK} strokeWidth={4} />
      </g>
      {Array.from({ length: 14 }, (_, index) => {
        const t = frame / 30;
        const fx = random(`ffx${index}`) * width + Math.sin(t * 0.8 + index) * 40;
        const fy = 900 + random(`ffy${index}`) * 600 + Math.cos(t * 0.7 + index * 2) * 30;
        const on = 0.35 + 0.65 * Math.max(0, Math.sin(t * 2.2 + index * 1.3));
        return (
          <g key={index} opacity={on}>
            <circle cx={fx} cy={fy} r={26} fill="#F8F28A" opacity={0.25} />
            <circle cx={fx} cy={fy} r={7} fill="#FDFBC4" />
          </g>
        );
      })}
    </g>
  );
};

// ---------------------------------------------------------------------------------------------
// A family house's hallway, afternoon: the stairs on the left (seen from the front), a clock and
// family photos on the wall, coat hooks with the dog's lead, and the front door on the right.

export const HALL = { width: 2400, height: 1920, floor: 1400 };
/** The stairs: their middle, each step's rise and how many. Someone sitting on the third step has their feet on the floor. */
export const STAIRS = { x: 440, rise: 84, steps: 9 };

export const Hall: React.FC<{ frame: number; leadOnHook: boolean }> = ({ frame, leadOnHook }) => {
  const { width, height, floor } = HALL;
  const seconds = Math.floor(frame / 30);
  const hand = (seconds % 60) * 6;
  return (
    <g>
      <rect x={-2000} y={-2000} width={width + 4000} height={2000 + floor} fill="#CFE3D2" />
      <rect x={-2000} y={floor} width={width + 4000} height={3000} fill="#B98A5C" />
      <rect x={0} y={0} width={width} height={floor} fill="#CFE3D2" />
      {Array.from({ length: 25 }, (_, index) => (
        <rect key={index} x={index * 100 + 30} y={0} width={10} height={floor - 380} fill="#BFD7C3" opacity={0.7} />
      ))}
      <rect x={0} y={floor - 380} width={width} height={380} fill="#A9C9B2" />
      <rect x={0} y={floor - 392} width={width} height={18} fill="#8DB39A" stroke={INK} strokeWidth={4} />
      {Array.from({ length: 12 }, (_, index) => (
        <rect key={index} x={index * 210 + 40} y={floor - 340} width={160} height={290} rx={10} fill="none" stroke="#8DB39A" strokeWidth={8} />
      ))}
      <rect x={0} y={floor} width={width} height={height - floor} fill="#B98A5C" />
      {Array.from({ length: 7 }, (_, row) => (
        <path key={row} d={`M -2000 ${floor + 40 + row * 80} L ${width + 2000} ${floor + 40 + row * 80}`} stroke="#A27447" strokeWidth={5} />
      ))}
      <rect x={-2000} y={floor - 10} width={width + 4000} height={22} fill="#7E5233" />

      {/* Ceiling light */}
      <Glow id="hallLight" x={1250} y={200} r={700} color="#FFF2C4" strength={0.45} />
      <path d="M 1250 0 L 1250 120" stroke={INK} strokeWidth={8} />
      <path d="M 1170 120 L 1330 120 L 1300 200 L 1200 200 Z" fill="#FFE6A8" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />

      {/* The stairs, from the front: a carpet runner up the middle, banister on the right. */}
      <g>
        <rect x={STAIRS.x - 320} y={floor - STAIRS.rise * STAIRS.steps - 300} width={640} height={300} fill="#B7D2BE" />
        {Array.from({ length: STAIRS.steps }, (_, index) => {
          const step = STAIRS.steps - index;
          const inset = step * 10;
          const top = floor - STAIRS.rise * step;
          return (
            <g key={step}>
              <rect x={STAIRS.x - 300 + inset} y={top} width={600 - inset * 2} height={STAIRS.rise} fill="#F4EBDD" stroke={INK} strokeWidth={5} />
              <rect x={STAIRS.x - 130 + inset / 3} y={top} width={260 - (inset * 2) / 3} height={STAIRS.rise} fill="#B84A4A" />
              <rect x={STAIRS.x - 300 + inset} y={top} width={600 - inset * 2} height={14} fill="#FFFFFF" opacity={0.6} />
              <circle cx={STAIRS.x - 130 + inset / 3} cy={top + 10} r={7} fill="#E0B44C" />
              <circle cx={STAIRS.x + 130 - inset / 3} cy={top + 10} r={7} fill="#E0B44C" />
            </g>
          );
        })}
        {Array.from({ length: STAIRS.steps }, (_, index) => {
          const top = floor - STAIRS.rise * (index + 1);
          const x = STAIRS.x + 300 - (index + 1) * 10 + 30;
          return <rect key={index} x={x} y={top - 260} width={14} height={260} fill="#FFFFFF" stroke={INK} strokeWidth={4} />;
        })}
        <path
          d={`M ${STAIRS.x + 360} ${floor - 330} L ${STAIRS.x + 300 - STAIRS.steps * 10 + 36} ${floor - STAIRS.rise * STAIRS.steps - 262}`}
          stroke="#7E5233"
          strokeWidth={26}
          strokeLinecap="round"
        />
        <rect x={STAIRS.x + 330} y={floor - 360} width={62} height={360} rx={8} fill="#9C6A45" stroke={INK} strokeWidth={LINE} />
        <circle cx={STAIRS.x + 361} cy={floor - 372} r={30} fill="#9C6A45" stroke={INK} strokeWidth={LINE} />
      </g>

      {/* The clock */}
      <g>
        <circle cx={1000} cy={520} r={110} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
        <circle cx={1000} cy={520} r={92} fill="none" stroke="#8DB39A" strokeWidth={6} />
        {Array.from({ length: 12 }, (_, index) => {
          const angle = (index / 12) * Math.PI * 2;
          return <circle key={index} cx={1000 + Math.sin(angle) * 78} cy={520 - Math.cos(angle) * 78} r={6} fill={INK} />;
        })}
        <path d="M 1000 520 L 1000 462" stroke={INK} strokeWidth={10} strokeLinecap="round" transform="rotate(100 1000 520)" />
        <path d="M 1000 520 L 1000 446" stroke={INK} strokeWidth={8} strokeLinecap="round" transform="rotate(10 1000 520)" />
        <path d="M 1000 530 L 1000 440" stroke="#D2443C" strokeWidth={4} strokeLinecap="round" transform={`rotate(${hand} 1000 520)`} />
      </g>

      {/* Family photos */}
      <rect x={1180} y={420} width={200} height={240} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
      <rect x={1198} y={438} width={164} height={204} fill="#9FD6EE" />
      <circle cx={1250} cy={540} r={30} fill="#F2C4A0" stroke={INK} strokeWidth={4} />
      <circle cx={1310} cy={550} r={26} fill="#F7D0B2" stroke={INK} strokeWidth={4} />
      <ellipse cx={1290} cy={615} rx={40} ry={22} fill="#E89B47" stroke={INK} strokeWidth={4} />
      <rect x={1420} y={480} width={170} height={140} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
      <rect x={1436} y={496} width={138} height={108} fill="#F6D58E" />
      <ellipse cx={1505} cy={570} rx={44} ry={24} fill="#E89B47" stroke={INK} strokeWidth={4} />

      {/* Console table with a bowl of keys */}
      <g>
        <rect x={1120} y={930} width={460} height={34} rx={8} fill="#9C6A45" stroke={INK} strokeWidth={LINE} />
        <rect x={1150} y={964} width={24} height={436} fill="#7E5233" stroke={INK} strokeWidth={4} />
        <rect x={1526} y={964} width={24} height={436} fill="#7E5233" stroke={INK} strokeWidth={4} />
        <path d="M 1280 930 Q 1340 980 1400 930 Z" fill="#4E8FD9" stroke={INK} strokeWidth={5} />
        <path d="M 1460 930 L 1470 860 L 1510 860 L 1520 930 Z" fill="#E07A4F" stroke={INK} strokeWidth={5} />
        {[-20, 0, 20].map((angle) => (
          <ellipse key={angle} cx={1490} cy={800} rx={16} ry={60} transform={`rotate(${angle} 1490 860)`} fill="#4F9A5B" stroke={INK} strokeWidth={4} />
        ))}
      </g>

      {/* Coat hooks, coats and the lead */}
      <g>
        <rect x={1640} y={640} width={260} height={30} rx={8} fill="#7E5233" stroke={INK} strokeWidth={LINE} />
        <path d="M 1670 670 Q 1640 820 1660 1000 L 1760 1000 Q 1770 820 1720 670 Z" fill="#4E6A9C" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
        <path d="M 1740 670 Q 1730 800 1750 900 L 1830 900 Q 1840 800 1800 670 Z" fill="#D2556B" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
        {leadOnHook && (
          <g>
            <path d="M 1870 670 C 1900 760 1840 820 1880 900" stroke="#D2443C" strokeWidth={14} fill="none" strokeLinecap="round" />
            <rect x={1866} y={896} width={28} height={40} rx={8} fill="#C9CED8" stroke={INK} strokeWidth={4} />
          </g>
        )}
      </g>

      {/* The front door, a mat in front */}
      <g>
        <rect x={1960} y={540} width={380} height={860} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
        <rect x={1980} y={560} width={340} height={840} fill="#2E6B5A" stroke={INK} strokeWidth={LINE} />
        <rect x={2040} y={600} width={220} height={150} rx={60} fill="#CDEBF5" stroke={INK} strokeWidth={5} />
        <rect x={2020} y={800} width={260} height={240} rx={8} fill="#3A7D6A" stroke={INK} strokeWidth={4} />
        <rect x={2020} y={1080} width={260} height={280} rx={8} fill="#3A7D6A" stroke={INK} strokeWidth={4} />
        <circle cx={2290} cy={1040} r={18} fill="#F4C95D" stroke={INK} strokeWidth={5} />
        <rect x={2100} y={940} width={80} height={20} rx={4} fill="#F4C95D" stroke={INK} strokeWidth={4} />
      </g>
      <rect x={1960} y={floor + 40} width={400} height={70} rx={14} fill="#8C6A3F" stroke={INK} strokeWidth={5} />

      {/* Runner rug down the hall */}
      <path d={`M 700 ${floor + 160} L 2000 ${floor + 160} L 2080 ${floor + 420} L 620 ${floor + 420} Z`} fill="#D88B5E" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
      <path d={`M 760 ${floor + 200} L 1960 ${floor + 200} L 2020 ${floor + 380} L 690 ${floor + 380} Z`} fill="none" stroke="#F3C39B" strokeWidth={12} />
    </g>
  );
};

// ---------------------------------------------------------------------------------------------
// A small flat's lounge at night, lights off for a movie: the sofa faces the camera (the TV is on
// our side, so its light falls on the room from the front), a night window behind, a clock at
// twenty to midnight, and the door out to the stairs on the right.

export const LOUNGE = { width: 2200, height: 1920, floor: 1400 };
/** Where the two sit: their feet on the floor in front of the sofa. */
export const SEATS = { left: 860, right: 1300 };
/** The door out: its frame's left edge and width. */
export const LOUNGE_DOOR = { x: 1760, width: 320 };

export const Lounge: React.FC<{ frame: number; doorOpen: number }> = ({ frame, doorOpen }) => {
  const { width, height, floor } = LOUNGE;
  const door = LOUNGE_DOOR;
  return (
    <g>
      <rect x={-2000} y={-2000} width={width + 4000} height={2000 + floor} fill="#2B3263" />
      <rect x={-2000} y={floor} width={width + 4000} height={3000} fill="#3A2C45" />
      {Array.from({ length: 23 }, (_, index) => (
        <rect key={index} x={index * 100 + 30} y={0} width={12} height={floor} fill="#323A72" opacity={0.8} />
      ))}
      <rect x={-2000} y={floor - 10} width={width + 4000} height={22} fill="#1F1830" />
      {Array.from({ length: 7 }, (_, row) => (
        <path key={row} d={`M -2000 ${floor + 40 + row * 80} L ${width + 2000} ${floor + 40 + row * 80}`} stroke="#33263E" strokeWidth={5} />
      ))}

      {/* Window, night outside */}
      <g>
        <rect x={180} y={330} width={420} height={520} rx={12} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
        <svg x={204} y={354} width={372} height={472} viewBox="0 0 372 472">
          <rect width={372} height={472} fill="#0F1638" />
          <Stars seed="lounge" width={372} height={260} count={14} frame={frame} />
          <circle cx={270} cy={110} r={38} fill="#FFF1C9" />
          {[0, 80, 150, 230, 300].map((x, index) => (
            <rect key={x} x={x} y={300 - (index % 3) * 40} width={70} height={200} fill="#1C2450" />
          ))}
          {[20, 100, 170, 250, 320].map((x, index) => (
            <rect key={x} x={x} y={330 - (index % 3) * 30} width={14} height={18} fill="#FFD36E" opacity={0.8} />
          ))}
        </svg>
        <path d="M 390 354 L 390 826 M 204 590 L 576 590" stroke="#FFFFFF" strokeWidth={14} />
        <path d="M 160 310 Q 200 590 150 880 L 100 880 Q 120 590 100 310 Z" fill="#6E4A8E" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
        <path d="M 620 310 Q 580 590 630 880 L 680 880 Q 660 590 680 310 Z" fill="#6E4A8E" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
        <rect x={80} y={296} width={620} height={22} rx={11} fill="#1F1830" stroke={INK} strokeWidth={LINE} />
      </g>

      {/* The clock: twenty to midnight */}
      <g>
        <circle cx={1080} cy={420} r={96} fill="#E9E4F5" stroke={INK} strokeWidth={LINE} />
        {Array.from({ length: 12 }, (_, index) => {
          const angle = (index / 12) * Math.PI * 2;
          return <circle key={index} cx={1080 + Math.sin(angle) * 70} cy={420 - Math.cos(angle) * 70} r={5} fill={INK} />;
        })}
        <path d="M 1080 420 L 1080 372" stroke={INK} strokeWidth={10} strokeLinecap="round" transform="rotate(-10 1080 420)" />
        <path d="M 1080 420 L 1080 356" stroke={INK} strokeWidth={8} strokeLinecap="round" transform="rotate(240 1080 420)" />
      </g>

      {/* A poster and a shelf */}
      <rect x={1300} y={300} width={260} height={340} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
      <rect x={1318} y={318} width={224} height={304} fill="#D2556B" />
      <circle cx={1430} cy={430} r={70} fill="#F4C95D" />
      <path d="M 1340 600 L 1430 480 L 1520 600 Z" fill="#3A2C45" />
      <rect x={1290} y={720} width={300} height={22} rx={6} fill="#5B4570" stroke={INK} strokeWidth={4} />
      {[1310, 1350, 1385, 1420].map((x, index) => (
        <rect key={x} x={x} y={720 - 90 - (index % 2) * 20} width={30} height={90 + (index % 2) * 20} fill={["#4E8FD9", "#F2B33D", "#3FA37A", "#E05D5D"][index]} stroke={INK} strokeWidth={3} />
      ))}
      <path d="M 1500 720 L 1510 660 L 1550 660 L 1560 720 Z" fill="#E07A4F" stroke={INK} strokeWidth={4} />

      {/* A small lamp, low */}
      <Glow id="loungeLamp" x={250} y={1080} r={360} color="#FFB36B" strength={0.35} />
      <rect x={170} y={1180} width={160} height={220} fill="#5B4570" stroke={INK} strokeWidth={LINE} />
      <path d="M 250 1180 L 250 1100" stroke={INK} strokeWidth={10} />
      <path d="M 190 1040 L 310 1040 L 290 1110 L 210 1110 Z" fill="#FFCF8A" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />

      {/* The sofa, facing us */}
      <g>
        <rect x={600} y={880} width={960} height={330} rx={70} fill="#C4596B" stroke={INK} strokeWidth={LINE} />
        <rect x={650} y={1150} width={860} height={150} rx={30} fill="#D96B7E" stroke={INK} strokeWidth={LINE} />
        <path d="M 1080 1155 L 1080 1295" stroke={INK} strokeWidth={4} opacity={0.6} />
        <rect x={560} y={1020} width={140} height={340} rx={56} fill="#C4596B" stroke={INK} strokeWidth={LINE} />
        <rect x={1460} y={1020} width={140} height={340} rx={56} fill="#C4596B" stroke={INK} strokeWidth={LINE} />
        <rect x={640} y={1290} width={880} height={80} rx={20} fill="#A84A5B" stroke={INK} strokeWidth={LINE} />
        <rect x={700} y={940} width={170} height={150} rx={40} fill="#F2B33D" stroke={INK} strokeWidth={LINE} transform="rotate(-10 785 1015)" />
        <path d="M 1290 940 Q 1420 920 1440 1080 L 1300 1090 Z" fill="#7E5BC2" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
        <rect x={680} y={1370} width={24} height={30} fill="#1F1830" />
        <rect x={1460} y={1370} width={24} height={30} fill="#1F1830" />
      </g>

      {/* The door out */}
      <g>
        <rect x={door.x} y={560} width={door.width} height={floor - 560} fill="#FFFFFF" stroke={INK} strokeWidth={LINE} />
        <rect x={door.x + 18} y={578} width={door.width - 36} height={floor - 578} fill="#0E0B1C" />
        <rect x={door.x + 18} y={578} width={door.width - 36} height={floor - 578} fill="#FFD98A" opacity={0.3 * doorOpen} />
        <g transform={`translate(${door.x + 18} 0) scale(${1 - 0.82 * doorOpen} 1) translate(${-door.x - 18} 0)`}>
          <rect x={door.x + 18} y={578} width={door.width - 36} height={floor - 578} fill="#5B4570" stroke={INK} strokeWidth={LINE} />
          <rect x={door.x + 50} y={620} width={door.width - 100} height={280} rx={8} fill="#6B5384" stroke={INK} strokeWidth={4} />
          <rect x={door.x + 50} y={950} width={door.width - 100} height={380} rx={8} fill="#6B5384" stroke={INK} strokeWidth={4} />
          <circle cx={door.x + door.width - 50} cy={990} r={18} fill="#F4C95D" stroke={INK} strokeWidth={5} />
        </g>
      </g>

      {/* Rug */}
      <ellipse cx={1080} cy={floor + 190} rx={620} ry={120} fill="#4B3A6E" stroke={INK} strokeWidth={LINE} />
      <ellipse cx={1080} cy={floor + 190} rx={520} ry={86} fill="none" stroke="#6E5A94" strokeWidth={14} />
      <rect x={0} y={height} width={1} height={1} fill="none" />
    </g>
  );
};

/** The TV's light on the room: a cool wash from the front that flickers with the film. */
export const TvLight: React.FC<{ t: number; on: boolean; width: number; height: number }> = ({ t, on, width, height }) => {
  const flicker = on ? 0.16 + 0.06 * Math.sin(t * 9) + 0.04 * Math.sin(t * 23 + 1) : 0.1;
  return <rect x={-2000} y={-2000} width={width + 4000} height={height + 4000} fill={on ? "#7FB6FF" : "#5A6BB0"} opacity={flicker} style={{ mixBlendMode: "screen" }} />;
};

// ---------------------------------------------------------------------------------------------
// A residential street at night: a terrace of houses, one first-floor window lit (the flat with
// the lounge), lamps along the pavement, a hedge, the road.

export const BLOCK = { width: 3200, height: 1920, pavement: 1600 };
/** The flat's lit window, first floor of the second house. */
export const FLAT_WINDOW = { x: 1060, y: 520, width: 300, height: 340 };

const HOUSES = [
  { x: -200, brick: "#6A4A5E", door: "#2E6B5A" },
  { x: 700, brick: "#7A5160", door: "#C4596B" },
  { x: 1600, brick: "#5E4A66", door: "#4E6A9C" },
  { x: 2500, brick: "#704E58", door: "#E0B44C" },
];

export const Block: React.FC<{ frame: number; inWindow?: React.ReactNode; tv?: number }> = ({ frame, inWindow, tv = 0 }) => {
  const { width, pavement } = BLOCK;
  const ground = 1440;
  const w = FLAT_WINDOW;
  const lit = new Set(["700-1", "1600-2", "2500-0"]);
  return (
    <g>
      <defs>
        <linearGradient id="blockSky" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#0B1030" />
          <stop offset="100%" stopColor="#2A2F66" />
        </linearGradient>
        <clipPath id="flatWindow">
          <rect x={w.x} y={w.y} width={w.width} height={w.height} />
        </clipPath>
      </defs>
      <rect x={-2000} y={-2000} width={width + 4000} height={2000 + ground} fill="url(#blockSky)" />
      <Stars seed="block" width={width} height={420} count={46} frame={frame} />
      <circle cx={2650} cy={170} r={64} fill="#FFF1C9" />
      <Glow id="blockMoon" x={2650} y={170} r={220} color="#FFF1C9" strength={0.25} />

      {HOUSES.map((house) => (
        <g key={house.x}>
          <path d={`M ${house.x} 400 L ${house.x + 450} 200 L ${house.x + 900} 400 Z`} fill="#3A2C45" stroke={INK} strokeWidth={LINE} strokeLinejoin="round" />
          <rect x={house.x + 620} y={180} width={80} height={140} fill="#5A3E4E" stroke={INK} strokeWidth={LINE} />
          <rect x={house.x} y={400} width={900} height={ground - 400} fill={house.brick} stroke={INK} strokeWidth={LINE} />
          {Array.from({ length: 14 }, (_, row) => (
            <path key={row} d={`M ${house.x} ${450 + row * 72} L ${house.x + 900} ${450 + row * 72}`} stroke="#000000" strokeWidth={3} opacity={0.12} />
          ))}
          {[0, 1, 2].map((slot) => {
            const x = house.x + 120 + slot * 260;
            const key = `${house.x}-${slot}`;
            const flat = house.x === 700 && slot === 1;
            const on = lit.has(key);
            if (flat) return null;
            return (
              <g key={slot}>
                <rect x={x} y={520} width={220} height={300} rx={8} fill={on ? "#FFD98A" : "#1C2148"} stroke={INK} strokeWidth={LINE} />
                <path d={`M ${x + 110} 520 L ${x + 110} 820 M ${x} 670 L ${x + 220} 670`} stroke="#E9E4F5" strokeWidth={10} />
              </g>
            );
          })}
          {/* Ground floor: a bay window and the door */}
          <rect x={house.x + 120} y={980} width={360} height={300} rx={8} fill={house.x === 1600 ? "#FFD98A" : "#1C2148"} stroke={INK} strokeWidth={LINE} />
          <path d={`M ${house.x + 240} 980 L ${house.x + 240} 1280 M ${house.x + 360} 980 L ${house.x + 360} 1280`} stroke="#E9E4F5" strokeWidth={10} />
          <rect x={house.x + 600} y={1020} width={180} height={420} fill={house.door} stroke={INK} strokeWidth={LINE} />
          <rect x={house.x + 630} y={1050} width={120} height={70} rx={30} fill="#FFD98A" opacity={0.85} stroke={INK} strokeWidth={4} />
          <circle cx={house.x + 755} cy={1250} r={12} fill="#F4C95D" stroke={INK} strokeWidth={4} />
        </g>
      ))}

      {/* The flat's window: warm, with the TV's flicker, and whoever stands in it. */}
      <rect x={w.x} y={w.y} width={w.width} height={w.height} fill="#FFCF7A" />
      <rect x={w.x} y={w.y} width={w.width} height={w.height} fill="#7FB6FF" opacity={0.25 + 0.1 * Math.sin(frame / 3.3) * tv} />
      <g clipPath="url(#flatWindow)">{inWindow}</g>
      <path d={`M ${w.x - 10} ${w.y} Q ${w.x + 40} ${w.y + 170} ${w.x + 10} ${w.y + w.height} L ${w.x - 10} ${w.y + w.height} Z`} fill="#6E4A8E" stroke={INK} strokeWidth={4} />
      <path d={`M ${w.x + w.width + 10} ${w.y} Q ${w.x + w.width - 40} ${w.y + 170} ${w.x + w.width - 10} ${w.y + w.height} L ${w.x + w.width + 10} ${w.y + w.height} Z`} fill="#6E4A8E" stroke={INK} strokeWidth={4} />
      <rect x={w.x} y={w.y} width={w.width} height={w.height} rx={8} fill="none" stroke={INK} strokeWidth={LINE} />
      <rect x={w.x - 24} y={w.y + w.height} width={w.width + 48} height={24} rx={6} fill="#E9E4F5" stroke={INK} strokeWidth={LINE} />

      {/* Front walls with hedges, the pavement, kerb and road */}
      {HOUSES.map((house) => (
        <g key={`wall${house.x}`}>
          <rect x={house.x + 20} y={ground - 60} width={520} height={80} fill="#8C6A7E" stroke={INK} strokeWidth={5} />
          <Bush x={house.x + 280} y={ground - 70} scale={0.42} tint="#2F5E43" />
        </g>
      ))}
      <rect x={-2000} y={ground + 20} width={width + 4000} height={pavement - ground + 60} fill="#6E6A8A" />
      {Array.from({ length: 34 }, (_, index) => (
        <path key={index} d={`M ${index * 110 - 200} ${ground + 20} L ${index * 110 - 240} ${pavement + 80}`} stroke="#5F5B7B" strokeWidth={5} />
      ))}
      <rect x={-2000} y={pavement + 80} width={width + 4000} height={30} fill="#8E8AAA" stroke={INK} strokeWidth={LINE} />
      <rect x={-2000} y={pavement + 110} width={width + 4000} height={600} fill="#25233A" />
      {Array.from({ length: 12 }, (_, index) => (
        <rect key={index} x={index * 320 - 100} y={pavement + 230} width={160} height={16} fill="#C9C3A9" opacity={0.8} />
      ))}
      {[420, 1900, 2950].map((x) => (
        <Lamp key={x} id={`block${x}`} x={x} top={720} base={pavement + 70} />
      ))}
    </g>
  );
};
