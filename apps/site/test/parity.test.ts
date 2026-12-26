import { readFileSync } from "node:fs";
import { join } from "node:path";

import { describe, expect, it } from "bun:test";

import {
  BEADS,
  FAMILIES,
  LISTED,
  MARK_NAMES,
  PHONOGRAMS,
  ROWS,
  UNLIKE,
  rhymesFor,
} from "../lib/keyboard";

/**
 * The site draws the keyboard from its own copy of the app's tables. These read the Swift sources and
 * hold the copy to them, so a change to one side fails here until the other follows (docs/invariants.md).
 */
const coreDir = join(import.meta.dirname, "..", "..", "ios", "Sources", "Core");
const core = (file: string) => readFileSync(join(coreDir, file), "utf8");

/** `"a": ["ai", "ay"],` lines of a Swift dictionary literal, as a record. */
function swiftTable(source: string, name: string): Record<string, string[]> {
  const body = source.slice(source.indexOf(name)).split("]\n")[0] ?? "";
  const table: Record<string, string[]> = {};
  for (const [, key = "", list = ""] of body.matchAll(/"(\w+)": \[([^\]]*)\]/g)) {
    table[key] = [...list.matchAll(/"(\w+)"/g)].map((m) => m[1] ?? "");
  }
  return table;
}

describe("the site's keyboard matches the app's", () => {
  it("offers the same phonograms on the same tiles", () => {
    expect(PHONOGRAMS).toEqual(swiftTable(core("Phonograms.swift"), "byLetter"));
  });

  it("uses the app's word families, word for word", () => {
    const source = core("WordFamilies.swift");
    const unlike = /let unlike: Set<String> = \[([^\]]*)\]/.exec(source)?.[1] ?? "";

    expect(FAMILIES).toEqual(swiftTable(source, "let families"));
    expect(LISTED).toEqual(swiftTable(source, "let listed"));
    expect([...UNLIKE]).toEqual([...unlike.matchAll(/"(\w+)"/g)].map((m) => m[1] ?? ""));
  });

  // The same words as WordFamiliesTests.swift and InvariantTests.swift, so both searches agree.
  it("finds a word's rhymes the way the app does", () => {
    expect(rhymesFor("cat")).toEqual(["bat", "hat", "mat"]);
    expect(rhymesFor("at")).toEqual(["bat", "cat", "hat"]);
    expect(rhymesFor("Cow")).toEqual(["how", "now", "wow"]);
    expect(rhymesFor("snow")).toEqual(["grow", "show", "low"]);
    expect(rhymesFor("bear")).toEqual(["pear", "wear", "swear"]);
    expect(rhymesFor("quick")).toEqual(["kick", "lick", "pick"]);
    expect(rhymesFor("yet")).toEqual(["jet", "net", "pet"]);
    for (const word of ["great", "robin", "what", "scow", "flying", "typing", "stylish", "squat"]) {
      expect(rhymesFor(word)).toEqual([]);
    }
  });

  it("lays the letters in the app's rows, in both orders", () => {
    const letters = core("Letters.swift");
    for (const order of ["abc", "qwerty"] as const) {
      const line = new RegExp(`case \\.${order}: \\[([^\\]]*)\\]`).exec(letters)?.[1] ?? "";
      const app = [...line.matchAll(/"(\w+)"/g)].map((m) => [...(m[1] ?? "")]);
      expect(ROWS[order]).toEqual(app);
    }
  });

  it("names every mark on 123 as the app does", () => {
    const swift = core("MarkNames.swift");
    const app = Object.fromEntries(
      [...swift.matchAll(/^ {8}"(.)": \["([^"]+)"/gm)].map((m) => [m[1], m[2]]),
    );
    const marks = [..."-/:;()$&@", ...".,?!'"];
    expect(MARK_NAMES).toEqual(Object.fromEntries(marks.map((m) => [m, app[m]])));
  });

  it("paints the bead stair in the app's colors", () => {
    const beads = core("Beads.swift");
    const hexes = [...beads.matchAll(/0x([0-9A-F]{6}),\s+\/\/ \d/g)].map((m) => `#${m[1]}`);
    const ten = /ten: UInt32 = 0x([0-9A-F]{6})/.exec(beads)?.[1];
    expect(BEADS.map((b) => b.color)).toEqual([...hexes, `#${ten}`]);
  });
});
