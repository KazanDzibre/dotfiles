// drops.js — the drawing shared by the island's drops (DropActions.qml,
// SoundDrops.qml).
.pragma library

function mix(a, b, t) {
  return a + (b - a) * t;
}

function clamp(v, a, b) {
  return Math.max(a, Math.min(b, v));
}

function f(v) {
  return v.toFixed(1);
}

// A neck of liquid from (x0, y0) on the pill down to (x1, y1) in a drop, as an
// SVG path: `half` wide at both ends, drawn in to `waist` halfway.
function neck(x0, y0, x1, y1, half, waist) {
  const xm = (x0 + x1) / 2, ym = (y0 + y1) / 2;
  const near = (x, side, y) => `${f(mix(x, xm, 0.6) + side * waist)} ${f(mix(y, ym, 0.55))}`;
  const middle = side => `${f(xm + side * waist)} ${f(ym)}`;
  // The second half of each side mirrors its control through the waist, so the
  // curve runs smoothly through it.
  const past = (x, side, y) => `${f(2 * (xm + side * waist) - mix(x, xm, 0.6) - side * waist)} ${f(2 * ym - mix(y, ym, 0.55))}`;
  return `M ${f(x0 - half)} ${f(y0)} L ${f(x0 + half)} ${f(y0)}` //
  + ` Q ${near(x0, 1, y0)} ${middle(1)} Q ${past(x0, 1, y0)} ${f(x1 + half)} ${f(y1)}` //
  + ` L ${f(x1 - half)} ${f(y1)} Q ${near(x1, -1, y1)} ${middle(-1)} Q ${past(x1, -1, y1)} ${f(x0 - half)} ${f(y0)} Z `;
}

// Liquid lying in a round drop (or a square one) of radius `r` centred on
// (c, c): `level` 0..1 full, leaning by `tilt`, rippling by `amp` px. Every
// point of the surface is kept inside the drop, so nothing needs clipping.
function liquid(c, r, level, tilt, amp, phase, square) {
  if (level < 0.012)
    return "";
  const y = r - Math.min(1.02, level) * 2 * r;
  const steps = 18;
  let d = "";
  for (let i = 0; i <= steps; i++) {
    const a = Math.PI * i / steps;
    const x = -r * Math.cos(a), edge = square ? r : r * Math.sin(a);
    const top = y + tilt * x * 0.42 + amp * (Math.sin(x / 11 + phase) + 0.4 * Math.sin(x / 6 - phase * 1.7));
    d += `${i ? "L" : "M"} ${f(c + x)} ${f(c + clamp(top, -edge, edge))} `;
  }
  return d + (square ? `L ${f(c + r)} ${f(c + r)} L ${f(c - r)} ${f(c + r)} Z` : `A ${f(r)} ${f(r)} 0 0 1 ${f(c - r)} ${f(c)} Z`);
}
