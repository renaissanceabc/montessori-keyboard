import type { CSSProperties, ReactNode } from "react";

import { BEADS_BY_DIGIT, isVowel, MARK_NAMES, PHONOGRAMS, ROWS, type Order } from "@/lib/keyboard";

/*
 * The keyboard as the app draws it, at true iOS points, for the demos on the
 * site's phones: the strip, the ten-tile grid (KeyRow in Keys.swift), the
 * function keys and the phonogram popup. Nothing here is interactive: a demo's
 * script decides what's pressed, held and typed, and names each part with
 * data-target so its pointer can find it.
 */

/** The strip above the tiles: up to three rhymes for the word being typed, or blank. */
export type Strip = string[];

export type TrayProps = {
  /** The keyboard's width in points: the phone screen's (402), or less in the app's settings preview. */
  width: number;
  order?: Order;
  cursive?: boolean;
  /** Shift is on: the letters show as capitals and the shift tile is lit, as in the app. */
  shifted?: boolean;
  layer?: "letters" | "numbers";
  strip?: Strip;
  /** No strip row at all (the settings preview), rather than an empty one. */
  noStrip?: boolean;
  /** The key a finger is on: it sinks, and a letter lifts a larger copy above the finger. */
  down?: string | null;
  /** The phonogram popup over a held letter: the letter, then its teams; `chosen` is lit. */
  popup?: { letter: string; choices: string[]; chosen: number | null } | null;
  /** The globe key: the real keyboard has it, the settings preview doesn't. */
  globe?: boolean;
  /** Draw the home indicator's strip under the keys (the keyboard at the foot of a screen). */
  home?: boolean;
  className?: string;
  /** Makes the tray a real keyboard: keys, strip words and popup chips become buttons that call these. */
  live?: Live;
};

/** What a live tray does when it's used (the site's try-it keyboard). */
export type Live = {
  /** A key was tapped, by its id: a letter, a digit or mark, or shift, delete, 123, space, return. */
  onKey: (id: string) => void;
  /** A finger went down on a key or lifted off it, so a hold can open the phonograms. */
  onDown?: (id: string) => void;
  onUp?: () => void;
  /** The up arrow was pressed on a letter: the keyboard's way to hold it. */
  onHold?: (id: string) => void;
  /** A word in the strip was tapped. */
  onWord: (word: string) => void;
  /** A letter team in the popup was tapped. */
  onPick: (team: string) => void;
};

const NAMES: Record<string, string> = {
  ...MARK_NAMES,
  shift: "Shift",
  delete: "Delete",
  "123": "Numbers",
  space: "Space",
  return: "Return",
  globe: "Next keyboard",
};

/** A pressed look that follows the finger at once, like the scripted demos' data-pressed. */
const press = {
  onPointerDown: (e: { currentTarget: HTMLElement }) => {
    e.currentTarget.dataset.pressed = "";
  },
  onPointerUp: (e: { currentTarget: HTMLElement }) => {
    delete e.currentTarget.dataset.pressed;
  },
  onPointerLeave: (e: { currentTarget: HTMLElement }) => {
    delete e.currentTarget.dataset.pressed;
  },
  onPointerCancel: (e: { currentTarget: HTMLElement }) => {
    delete e.currentTarget.dataset.pressed;
  },
};

const GAP = 6;
/** The room at each side of the rows (KeyboardView.edgeMargin). */
const EDGE = 7;
const ROW_H = 46;
const ROW_GAP = 11;
const STRIP_H = 44;

/** A word in tile colors: blue vowels, red consonants. */
export function Colored({ word }: { word: string }) {
  return (
    <>
      {[...word].map((ch, i) => (
        <span key={i} className={isVowel(ch.toLowerCase()) ? "mk-v" : "mk-c"}>
          {ch}
        </span>
      ))}
    </>
  );
}

type Key = {
  id: string;
  w?: number;
  node: ReactNode;
  kind: "letter" | "fn" | "digit" | "mark" | "blank";
  letter?: string;
  /** Shares the room left over, so the row meets both edges (RowKey.fills). */
  fills?: boolean;
  /** Keys that together take the room of `w` tiles, gaps included (RowKey.spans). */
  parts?: Key[];
};

/**
 * Lays a row on the app's ten-tile grid, as RowLayout.spans does in KeyRows.swift: tiles one unit wide,
 * wider keys in units, keys that fill sharing the spare room, the row centered. Blanks only hold room.
 */
function layout(width: number, keys: Key[]) {
  const W = width - 2 * EDGE;
  const weights = keys.map((k) => k.w ?? 1);
  const inner = keys.map((k, i) => (k.parts ? Math.max(weights[i] - 1, 0) * GAP : 0));
  const gaps = GAP * (keys.length - 1) + inner.reduce((a, b) => a + b, 0);
  const sum = weights.reduce((a, b) => a + b, 0);
  let unit = (W - GAP * 9) / 10;

  if (sum * unit + gaps > W) unit = (W - gaps) / sum;
  const fillWeight = keys.reduce((a, k, i) => a + (k.fills ? weights[i] : 0), 0);
  const spare = fillWeight > 0 ? Math.max(W - (sum * unit + gaps), 0) : 0;
  const widths = keys.map(
    (k, i) => weights[i] * unit + inner[i] + (k.fills ? (spare * weights[i]) / fillWeight : 0),
  );
  const total = widths.reduce((a, b) => a + b, 0) + GAP * (keys.length - 1);
  let x = EDGE + (W - total) / 2;

  return keys.flatMap((k, i) => {
    const w = widths[i];
    const start = x;

    x += w + GAP;
    if (k.parts) {
      const n = k.parts.length;
      const pw = (w - GAP * (n - 1)) / n;

      return k.parts.map((part, j) => ({ ...part, x: start + j * (pw + GAP), w: pw }));
    }

    return k.kind === "blank" ? [] : [{ ...k, x: start, w }];
  });
}

const ICONS = {
  shift: (
    <svg
      width="22"
      height="22"
      viewBox="0 0 20 20"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.6"
      strokeLinejoin="round"
    >
      <path d="M10 3 3 10.5h4V17h6v-6.5h4Z" />
    </svg>
  ),
  delete: (
    <svg
      width="25"
      height="19"
      viewBox="0 0 24 18"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.6"
      strokeLinejoin="round"
      strokeLinecap="round"
    >
      <path d="M8 2h13a1.5 1.5 0 0 1 1.5 1.5v11A1.5 1.5 0 0 1 21 16H8L1.5 9Z" />
      <path d="m11.5 6 6 6m0-6-6 6" />
    </svg>
  ),
  return: (
    <svg
      width="22"
      height="18"
      viewBox="0 0 22 18"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.7"
      strokeLinejoin="round"
      strokeLinecap="round"
    >
      <path d="M19 2v7a2 2 0 0 1-2 2H4" />
      <path d="m8 6.5-4.5 4.5L8 15.5" />
    </svg>
  ),
  globe: (
    <svg
      width="20"
      height="20"
      viewBox="0 0 20 20"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.5"
    >
      <circle cx="10" cy="10" r="8" />
      <ellipse cx="10" cy="10" rx="3.6" ry="8" />
      <path d="M2 10h16M3.5 5.5h13M3.5 14.5h13" />
    </svg>
  ),
};

/** The quantity under a digit: its beads, in the bead stair's color. Zero keeps the empty space, so its numeral sits as high as the rest. */
function Beads({ n }: { n: number }) {
  const color = BEADS_BY_DIGIT[n];

  if (!color) return <span className="mk-beads" aria-hidden="true" />;

  return (
    <span
      className="mk-beads"
      style={{ gridTemplateColumns: `repeat(${Math.min(n, 5)}, 4px)` }}
      aria-hidden="true"
    >
      {Array.from({ length: n }, (_, i) => (
        <i key={i} style={{ background: color }} data-pale={n === 7 || undefined} />
      ))}
    </span>
  );
}

function rows(
  order: Order,
  layer: "letters" | "numbers",
  globe: boolean,
  shifted = false,
): Key[][] {
  const out: Key[][] = [];
  const fw = order === "abc" ? 1 : 1.45;

  if (layer === "letters") {
    ROWS[order].forEach((letters, i) => {
      const keys: Key[] = letters.map((l) => ({
        id: l,
        kind: "letter",
        letter: l,
        node: shifted ? l.toUpperCase() : l,
      }));

      if (i === 2) {
        keys.unshift({ id: "shift", w: fw, fills: true, kind: "fn", node: ICONS.shift });
        keys.push({ id: "delete", w: fw, fills: true, kind: "fn", node: ICONS.delete });
      }
      out.push(keys);
    });
  } else {
    out.push(
      [1, 2, 3, 4, 5, 6, 7, 8, 9, 0].map((d) => ({
        id: String(d),
        kind: "digit",
        node: (
          <>
            <span>{d}</span>
            <Beads n={d} />
          </>
        ),
      })),
    );
    out.push([..."-/:;()$&@"].map((s) => ({ id: s, kind: "mark", node: s })));
    // An empty space under shift, the marks across the letters' room, delete where it sits on the letters.
    out.push([
      { id: "blank", w: fw, fills: true, kind: "blank", node: null },
      {
        id: "marks",
        w: ROWS[order][2].length,
        kind: "mark",
        node: null,
        parts: [...".,?!'"].map((s): Key => ({ id: s, kind: "mark", node: s })),
      },
      { id: "delete", w: fw, fills: true, kind: "fn", node: ICONS.delete },
    ]);
  }

  out.push([
    {
      id: "123",
      w: globe ? 1.5 : 2.3,
      fills: true,
      kind: "fn",
      node: layer === "letters" ? "123" : "abc",
    },
    ...(globe
      ? [{ id: "globe", w: 1.2, fills: true, kind: "fn" as const, node: ICONS.globe }]
      : []),
    { id: "space", w: globe ? 4.6 : 5, fills: true, kind: "fn", node: null },
    { id: "return", w: globe ? 2 : 2.3, fills: true, kind: "fn", node: ICONS.return },
  ]);

  return out;
}

/** Where the phonogram popup sits over the held key (PopupLayout in PhonogramPopup.swift). */
function popupLayout(anchor: { x: number; y: number; w: number }, count: number, width: number) {
  const chip = { w: 38, h: 44 };
  const gap = 5;
  const inset = 6;
  const margin = 4;
  const room = (width - 2 * margin - 2 * inset - (count - 1) * gap) / count;
  const cw = Math.min(chip.w, room);
  const w = count * cw + (count - 1) * gap + 2 * inset;
  const h = chip.h + 2 * inset + 2;
  const x = Math.min(
    Math.max(anchor.x + anchor.w / 2 - inset - cw / 2, margin),
    width - margin - w,
  );
  const y = Math.max(anchor.y - 4 - h, 0);

  // Where the held key's middle falls in the popup, so it grows out of the key, not its own corner.
  const ox = anchor.x + anchor.w / 2 - x;

  return { x, y, w, h, ox, cw, chipH: chip.h, inset, gap };
}

export function Tray({
  width,
  order = "qwerty",
  cursive = false,
  shifted = false,
  layer = "letters",
  strip = [],
  noStrip = false,
  down = null,
  popup = null,
  globe = true,
  home = true,
  className,
  live,
}: TrayProps) {
  const grid = rows(order, layer, globe, shifted).map((r) => layout(width, r));
  const top = noStrip ? 0 : STRIP_H;
  const rowsH = grid.length * ROW_H + (grid.length + 1) * ROW_GAP;
  const height = top + rowsH + (home ? 34 : 0);

  // The popup sits over the held key, in the keyboard's own space (it can't draw above the keyboard's top).
  let pop: ReturnType<typeof popupLayout> | null = null;

  if (popup) {
    grid.forEach((r, ri) =>
      r.forEach((k) => {
        if (k.id === popup.letter) {
          pop = popupLayout(
            { x: k.x, y: top + ROW_GAP + ri * (ROW_H + ROW_GAP), w: k.w },
            popup.choices.length,
            width,
          );
        }
      }),
    );
  }

  const p = pop as ReturnType<typeof popupLayout> | null;

  return (
    <div
      className={["mk-tray", className].filter(Boolean).join(" ")}
      data-cursive={cursive || undefined}
      style={{ width, height } as CSSProperties}
    >
      {!noStrip && (
        <div
          className="mk-strip"
          data-target="strip"
          role={live ? "group" : undefined}
          aria-label={live ? "Rhymes" : undefined}
        >
          {strip.length > 0 &&
            [0, 1, 2].map((i) => {
              const w = strip[i];

              if (live && w) {
                return (
                  // Keyed by its place, not its word, so a swap keeps the focus on the slot.
                  <button
                    key={i}
                    type="button"
                    className="mk-slot"
                    // The letters are drawn apart, which a screen reader would spell out.
                    aria-label={w}
                    {...press}
                    onClick={() => live.onWord(w)}
                  >
                    <Colored word={w} />
                  </button>
                );
              }

              return (
                <span key={i} className="mk-slot" data-target={w && `chip-${w}`}>
                  {w && <Colored word={w} />}
                </span>
              );
            })}
        </div>
      )}
      {grid.map((r, ri) => (
        <div key={ri} className="mk-row" style={{ top: top + ROW_GAP + ri * (ROW_H + ROW_GAP) }}>
          {r.map((k) => {
            const common = {
              className: `mk-key mk-${k.kind}`,
              "data-tone": k.letter ? (isVowel(k.letter) ? "v" : "c") : undefined,
              "data-down": down === k.id || undefined,
              "data-letter":
                k.kind === "letter" && !popup
                  ? shifted
                    ? k.letter?.toUpperCase()
                    : k.letter
                  : undefined,
              "data-lit": (k.id === "shift" && shifted) || undefined,
              style: { left: k.x, width: k.w },
            };
            const face = <span className="mk-face">{k.node}</span>;

            if (live) {
              const name = k.id === "123" && layer === "numbers" ? "Letters" : NAMES[k.id];
              const teams = layer === "letters" && k.id in PHONOGRAMS;

              return (
                <button
                  key={k.id}
                  type="button"
                  {...common}
                  data-key={k.id}
                  aria-label={name ?? (shifted ? k.id.toUpperCase() : k.id)}
                  aria-pressed={k.id === "shift" ? shifted : undefined}
                  aria-expanded={teams ? popup?.letter === k.id : undefined}
                  aria-keyshortcuts={teams ? "ArrowUp" : undefined}
                  onKeyDown={(e) => {
                    if (!teams || e.key !== "ArrowUp") return;
                    e.preventDefault();
                    live.onHold?.(k.id);
                  }}
                  onPointerDown={(e) => {
                    press.onPointerDown(e);
                    live.onDown?.(k.id);
                  }}
                  onPointerUp={(e) => {
                    press.onPointerUp(e);
                    live.onUp?.();
                  }}
                  onPointerLeave={(e) => {
                    press.onPointerLeave(e);
                    live.onUp?.();
                  }}
                  onPointerCancel={press.onPointerCancel}
                  onContextMenu={(e) => e.preventDefault()}
                  onClick={() => live.onKey(k.id)}
                >
                  {face}
                </button>
              );
            }

            return (
              <span key={k.id} {...common} data-target={`key-${k.id}`}>
                {face}
              </span>
            );
          })}
        </div>
      ))}
      {p && popup && (
        <div
          className="mk-popup"
          role={live ? "group" : undefined}
          aria-label={live ? `Letter teams for ${popup.letter}` : undefined}
          style={{
            left: p.x,
            top: p.y,
            width: p.w,
            height: p.h,
            transformOrigin: `${p.ox}px 100%`,
          }}
        >
          {popup.choices.map((c, i) => {
            const common = {
              className: "mk-pchip",
              "data-on": popup.chosen === i || undefined,
              style: {
                left: p.inset + i * (p.cw + p.gap),
                top: p.inset,
                width: p.cw,
                height: p.chipH,
              },
            };

            return live ? (
              <button key={c} type="button" {...common} onClick={() => live.onPick(c)}>
                <Colored word={c} />
              </button>
            ) : (
              <span key={c} {...common} data-target={`pop-${i}`}>
                <Colored word={c} />
              </span>
            );
          })}
        </div>
      )}
      {home && <div className="mk-home" style={{ top: top + rowsH }} />}
    </div>
  );
}

/** The tray's height in points, for laying out the screen above it. */
export function trayHeight({
  noStrip = false,
  home = true,
}: { noStrip?: boolean; home?: boolean } = {}) {
  return (noStrip ? 0 : STRIP_H) + 4 * ROW_H + 5 * ROW_GAP + (home ? 34 : 0);
}
