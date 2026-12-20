import { readFileSync } from "node:fs";
import { join } from "node:path";

import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "bun:test";

import { Tray } from "../components/demos/tray";
import { forAll, pick } from "./property";

/*
 * Property tests for bugs the site shipped once. Each names the fix it guards.
 */

describe("the zero key (ENG-2533, #29)", () => {
  it("keeps room for beads under every digit, 0 included, at any size", () => {
    forAll(100, (random, seed) => {
      const html = renderToStaticMarkup(
        <Tray
          width={280 + Math.floor(random() * 500)}
          layer="numbers"
          order={pick(random, ["abc", "qwerty"] as const)}
          globe={random() < 0.5}
          noStrip={random() < 0.5}
        />,
      );
      // One bead box per digit key, so 0 keeps the box's height under its numeral like 1 to 9.
      expect(html.match(/class="mk-beads"/g)?.length, `seed ${seed}`).toBe(10);
    });
  });
});

/** The images in an .ico, each with whether it keeps an alpha channel. */
function icoImages(file: Buffer) {
  const count = file.readUInt16LE(4);

  return Array.from({ length: count }, (_, i) => {
    const entry = 6 + 16 * i;
    const size = file.readUInt8(entry) || 256;
    const offset = file.readUInt32LE(entry + 12);
    const png = file
      .subarray(offset, offset + 8)
      .equals(Buffer.from("\x89PNG\r\n\x1a\n", "latin1"));
    // A PNG's color type (6 is RGBA, 4 gray with alpha); a BMP's bit count (32 carries alpha).
    const alpha = png
      ? [4, 6].includes(file.readUInt8(offset + 25))
      : file.readUInt16LE(offset + 14) === 32;

    return { size, alpha };
  });
}

describe("the favicon (ab1562a)", () => {
  it("keeps its transparent corners in every size", () => {
    const images = icoImages(readFileSync(join(import.meta.dirname, "..", "app", "favicon.ico")));

    expect(images.map((i) => i.size).toSorted((a, b) => a - b)).toEqual([16, 32, 48, 64]);
    for (const image of images) expect(image.alpha, `${image.size}px`).toBe(true);
  });
});
