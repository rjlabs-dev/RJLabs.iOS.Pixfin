// A phone close up: the tank as the app draws it, cartoon-simplified. The creature swims in the
// water, Pixfin peeks over the steps panel near the right edge, and the steps bar's segments fill
// toward a stage line, where the creature changes form (same size, a new sprite) with a flash; the
// last line completes the tank, with a bigger bloom.

import type React from "react";
import { Img, interpolate, random, staticFile } from "remotion";
import { Pixfin } from "../diver/Pixfin";
import type { PixfinFace, StagedImage } from "../types";

export const SCREEN = { width: 900, height: 1960 };
const FONT = `"SF Pro Rounded", -apple-system, "Helvetica Neue", sans-serif`;

export type TankPhoneProps = {
  readonly t: number;
  readonly art: Record<string, StagedImage>;
  readonly steps: number;
  readonly budget: number;
  readonly segments: number;
  /** The creature's sprite before and after the stage-up (staged art keys). */
  readonly before: string;
  readonly after: string;
  /** The stage-up completes the tank. */
  readonly completes?: boolean;
  /** Seconds since the creature changed form; negative before. */
  readonly sinceStageUp: number;
  /** 0 hidden below the panel to 1 peeking over it. */
  readonly pixfinUp: number;
  readonly pixfinFace: PixfinFace;
  readonly pixfinArms: readonly [number, number];
};

const fmt = (value: number) => Math.round(value).toLocaleString("en-US");

export const TankScreen: React.FC<TankPhoneProps> = ({ t, art, steps, budget, segments, before, after, completes = false, sinceStageUp, pixfinUp, pixfinFace, pixfinArms }) => {
  const { width, height } = SCREEN;
  const grown = sinceStageUp >= 0;
  const sprite = grown ? art[after]! : art[before]!;
  const fishWidth = 660;
  const pop = grown ? interpolate(sinceStageUp, [0, 0.12, 0.45], [1.18, 1.1, 1], { extrapolateRight: "clamp" }) : 1;
  const fishX = width / 2 + Math.sin(t * 0.7) * 50;
  const fishY = 930 + Math.sin(t * 1.4) * 18;
  const flash = grown ? interpolate(sinceStageUp, completes ? [0, 0.08, 1.2] : [0, 0.08, 0.7], [0, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }) : 0;
  const ring = grown ? interpolate(sinceStageUp, [0, 0.9], [0, 1], { extrapolateRight: "clamp" }) : 0;
  // A completion blooms twice: a second ring and burst half a second after the first.
  const ring2 = grown && completes ? interpolate(sinceStageUp, [0.45, 1.5], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }) : 0;
  const glow = grown && completes ? interpolate(sinceStageUp, [0, 0.3, 3], [0, 0.9, 0.45], { extrapolateRight: "clamp" }) : 0;
  const perSegment = budget / segments;
  const panelTop = 1470;

  return (
    <div style={{ position: "absolute", inset: 0, overflow: "hidden", fontFamily: FONT, background: "#16527E" }}>
      {/* Sky band and the water's surface */}
      <div style={{ position: "absolute", left: 0, top: 0, width, height: 320, background: "linear-gradient(#9FD6EE, #D6EFF8)" }} />
      <div style={{ position: "absolute", left: 60, top: 150, width: 110, height: 110, borderRadius: 60, background: "radial-gradient(#FFE68A, #FFC94A)", boxShadow: "0 0 50px #FFE68A" }} />
      <div style={{ position: "absolute", right: 60, top: 140, color: "#1D4E6E", fontSize: 76, fontWeight: 700 }}>64°</div>
      <svg style={{ position: "absolute", left: 0, top: 270 }} width={width} height={height - 270}>
        <defs>
          <linearGradient id="water" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="#6CC3E2" />
            <stop offset="45%" stopColor="#2E8DBE" />
            <stop offset="100%" stopColor="#134C7A" />
          </linearGradient>
          <linearGradient id="ray" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="#FFFFFF" stopOpacity={0.32} />
            <stop offset="100%" stopColor="#FFFFFF" stopOpacity={0} />
          </linearGradient>
        </defs>
        <path
          d={`M 0 ${40 + Math.sin(t * 2) * 6} ${Array.from({ length: 10 }, (_, index) => `Q ${index * 90 + 45} ${30 + Math.sin(t * 2 + index) * 10} ${(index + 1) * 90} ${40 + Math.sin(t * 2 + index + 1) * 6}`).join(" ")} L ${width} ${height} L 0 ${height} Z`}
          fill="url(#water)"
        />
        {[120, 330, 560, 760].map((x, index) => {
          const sway = Math.sin(t * 0.5 + index) * 30;
          return <path key={x} d={`M ${x - 40 + sway} 40 L ${x + 40 + sway} 40 L ${x + 170 + sway * 2} 1300 L ${x + 20 + sway * 2} 1300 Z`} fill="url(#ray)" />;
        })}
        {Array.from({ length: 16 }, (_, index) => {
          const speed = 40 + random(`bs${index}`) * 60;
          const y = (((random(`by${index}`) * 1700 - t * speed) % 1700) + 1700) % 1700;
          const x = random(`bx${index}`) * width + Math.sin(t + index) * 10;
          return <circle key={index} cx={x} cy={y + 60} r={4 + random(`br${index}`) * 8} fill="none" stroke="#FFFFFF" strokeWidth={2.5} opacity={0.55} />;
        })}
      </svg>

      {/* The camera button */}
      <div
        style={{
          position: "absolute",
          right: 50,
          top: 380,
          width: 110,
          height: 110,
          borderRadius: 60,
          background: "rgba(255,255,255,0.3)",
          border: "2px solid rgba(255,255,255,0.6)",
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
        }}
      >
        <svg width={56} height={44} viewBox="0 0 56 44">
          <path d="M 6 10 L 16 10 L 21 3 L 35 3 L 40 10 L 50 10 Q 54 10 54 14 L 54 38 Q 54 42 50 42 L 6 42 Q 2 42 2 38 L 2 14 Q 2 10 6 10 Z" fill="#FFFFFF" />
          <circle cx={28} cy={25} r={10} fill="#3E9CC6" />
        </svg>
      </div>

      {/* The creature */}
      {glow > 0 && (
        <div style={{ position: "absolute", left: fishX - 420, top: fishY - 420, width: 840, height: 840, borderRadius: "50%", background: "radial-gradient(rgba(255,240,170,0.9), rgba(255,240,170,0) 70%)", opacity: glow }} />
      )}
      {ring2 > 0 && ring2 < 1 && (
        <div
          style={{
            position: "absolute",
            left: fishX - 300 * (0.6 + ring2 * 1.2),
            top: fishY - 300 * (0.6 + ring2 * 1.2),
            width: 600 * (0.6 + ring2 * 1.2),
            height: 600 * (0.6 + ring2 * 1.2),
            borderRadius: "50%",
            border: `${12 * (1 - ring2)}px solid rgba(255,244,190,${1 - ring2})`,
          }}
        />
      )}
      {grown && (
        <div
          style={{
            position: "absolute",
            left: fishX - 300 * (0.6 + ring),
            top: fishY - 300 * (0.6 + ring),
            width: 600 * (0.6 + ring),
            height: 600 * (0.6 + ring),
            borderRadius: "50%",
            border: `${10 * (1 - ring)}px solid rgba(255,244,190,${1 - ring})`,
          }}
        />
      )}
      <div style={{ position: "absolute", left: fishX - fishWidth / 2, top: fishY - (fishWidth * sprite.size[1]) / sprite.size[0] / 2, width: fishWidth, transform: `scale(${pop}) rotate(${Math.sin(t * 1.4) * 2.5}deg)` }}>
        <Img src={staticFile(sprite.image)} style={{ width: "100%" }} />
      </div>
      {grown &&
        [ring, ...(completes ? [ring2] : [])].flatMap((wave, round) =>
          Array.from({ length: completes ? 14 : 10 }, (_, index) => {
          const count = completes ? 14 : 10;
          const angle = ((index + round * 0.5) / count) * Math.PI * 2;
          const reach = 200 + wave * (completes ? 380 : 260);
          const size = (completes ? 44 : 34) * (wave > 0 ? 1 - wave : 0);
          return (
            <div
              key={`${round}-${index}`}
              style={{
                position: "absolute",
                left: fishX + Math.cos(angle) * reach - size / 2,
                top: fishY + Math.sin(angle) * reach - size / 2,
                width: size,
                height: size,
                background: "#FFF6C2",
                clipPath: "polygon(50% 0, 62% 38%, 100% 50%, 62% 62%, 50% 100%, 38% 62%, 0 50%, 38% 38%)",
              }}
            />
          );
        }),
        )}

      {/* Pixfin, peeking over the steps panel */}
      <div style={{ position: "absolute", left: 0, top: 0, width, height: panelTop + 120, overflow: "hidden" }}>
        <Pixfin
          body={art["diver-body"]!}
          arm={art["diver-arm"]!}
          centerX={690}
          top={panelTop + 40 - 230 * pixfinUp + Math.sin(t * 2.4) * 6}
          width={340}
          leftAngle={pixfinArms[0]}
          rightAngle={pixfinArms[1]}
          face={pixfinFace}
        />
      </div>

      {/* The steps panel */}
      <div
        style={{
          position: "absolute",
          left: 40,
          top: panelTop,
          width: width - 80,
          height: 230,
          borderRadius: 44,
          background: "rgba(214,238,248,0.42)",
          border: "2px solid rgba(255,255,255,0.65)",
          backdropFilter: "blur(16px)",
          padding: "34px 40px",
          boxSizing: "border-box",
          color: "#FFFFFF",
        }}
      >
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline" }}>
          <div style={{ fontSize: 48, fontWeight: 700 }}>Steps</div>
          <div style={{ fontSize: 44, fontWeight: 600, fontVariantNumeric: "tabular-nums" }}>
            {fmt(steps)} / {fmt(budget)}
          </div>
        </div>
        <div style={{ display: "flex", gap: 12, marginTop: 30 }}>
          {Array.from({ length: segments }, (_, index) => {
            const fill = Math.min(1, Math.max(0, (steps - index * perSegment) / perSegment));
            return (
              <div key={index} style={{ flex: 1, height: 34, borderRadius: 17, background: "rgba(255,255,255,0.4)", overflow: "hidden" }}>
                <div style={{ width: `${fill * 100}%`, height: "100%", borderRadius: 17, background: "#22B24C" }} />
              </div>
            );
          })}
        </div>
      </div>

      {/* The tab bar */}
      <div
        style={{
          position: "absolute",
          left: 40,
          top: 1750,
          width: width - 80,
          height: 150,
          borderRadius: 75,
          background: "rgba(214,238,248,0.5)",
          border: "2px solid rgba(255,255,255,0.65)",
          display: "flex",
          justifyContent: "space-around",
          alignItems: "center",
          color: "#1D4E6E",
          fontSize: 28,
          fontWeight: 600,
        }}
      >
        {["Tank", "Progress", "Gallery", "Settings"].map((tab, index) => (
          <div key={tab} style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 6, color: index === 0 ? "#0A7FD6" : "#1D4E6E" }}>
            <div style={{ width: 44, height: 44, borderRadius: index === 0 ? 22 : 10, background: index === 0 ? "#0A7FD6" : "#1D4E6E", opacity: 0.85 }} />
            {tab}
          </div>
        ))}
      </div>

      <div style={{ position: "absolute", inset: 0, background: "#FFF8DC", opacity: flash * 0.75, pointerEvents: "none" }} />
    </div>
  );
};

/** The phone itself round the screen: a dark body with a rounded screen, Dynamic Island and all. */
export const PhoneBody: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <div style={{ position: "absolute", left: 0, top: 0, width: SCREEN.width + 60, height: SCREEN.height + 60, borderRadius: 140, background: "#1A1D26", border: "8px solid #3A3F4E", boxSizing: "border-box", boxShadow: "0 40px 90px rgba(0,0,0,0.45)" }}>
    <div style={{ position: "absolute", left: 22, top: 22, width: SCREEN.width, height: SCREEN.height, borderRadius: 112, overflow: "hidden" }}>
      {children}
      <div style={{ position: "absolute", left: SCREEN.width / 2 - 130, top: 26, width: 260, height: 74, borderRadius: 37, background: "#05060A" }} />
      <div style={{ position: "absolute", left: 70, top: 36, fontSize: 44, fontWeight: 700, color: "#10243A", fontFamily: FONT }}>8:42</div>
    </div>
  </div>
);
