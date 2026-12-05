// The three sets, flat and outlined, lit for dusk: the flat's living room, the high street and the
// park. Each is an SVG group in its own world coordinates; a shot's camera frames part of it.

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
