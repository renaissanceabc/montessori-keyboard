import { readFileSync } from "node:fs";
import { join } from "node:path";

import { describe, expect, it } from "bun:test";

const site = join(import.meta.dirname, "..");

/** The characters scripts/site-font.py keeps, besides Basic Latin. */
const kept = new Set(
  readFileSync(join(site, "../../scripts/site-font.py"), "utf8")
    .match(/^UNICODES = \[([\s\S]*?)^\]/m)?.[1]
    .match(/(?<!range\(.*)0x[0-9A-F]+/g)
    ?.map(Number),
);

describe("the trimmed Allo", () => {
  it("has every character the pages use (add new ones to scripts/site-font.py, then `bun run site-font`)", () => {
    expect(kept.size).toBeGreaterThan(20);

    for (const path of new Bun.Glob("{app,components,lib}/**/*.{ts,tsx,css}").scanSync(site)) {
      const text = readFileSync(join(site, path), "utf8");
      const missing = [...new Set(text)].filter((c) => c > "~" && !kept.has(c.codePointAt(0) ?? 0));
      expect(missing, path).toEqual([]);
    }
  });
});
