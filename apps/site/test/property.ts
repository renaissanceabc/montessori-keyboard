/** A seeded random source for property tests (mulberry32): the same seed draws the same cases, so a failure reproduces. */
export function seeded(seed: number) {
  let a = seed >>> 0;

  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);

    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Runs `body` on `cases` draws, each from its own seed, which the failure message should name. */
export function forAll(cases: number, body: (random: () => number, seed: number) => void) {
  for (let i = 0; i < cases; i++) {
    const seed = 0x4d4b4559 + i;

    body(seeded(seed), seed);
  }
}

export function pick<T>(random: () => number, items: readonly T[]): T {
  return items[Math.floor(random() * items.length)];
}
