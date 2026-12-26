"""Proofs of the keyboard's layout math over every real keyboard width, with the Z3 SMT solver.

Each claim is checked by asking Z3 for a counterexample. "unsat" means none exists, so the claim holds for
every width in range, not just the ones a test samples. "sat" prints the counterexample.

The formulas mirror `RowLayout.spans` and `KeyboardRows` (KeyRows.swift) and `PopupLayout` (PhonogramPopup.swift). If either
changes, change this file with it. Run: uv run --with z3-solver apps/ios/Proofs/layout.py
"""

import sys

from z3 import And, If, Not, Or, Real, RealVal, Solver, sat

SPACING = 6  # KeyRow.spacing
SIDE = 7  # KeyboardView: 4pt tray margin + 3pt row padding, each side
WIDTHS = (320, 1400)  # narrowest iPhone to widest iPad, in points

failures = 0


def check(name, claim, *assumptions, expect_counterexample=False):
    """Searches for a case where the assumptions hold and the claim does not."""
    global failures
    s = Solver()
    s.add(*assumptions, Not(claim))
    found = s.check() == sat
    if found == expect_counterexample:
        verdict = "counterexample (expected)" if found else "proved"
    else:
        verdict = "FAILED"
        failures += 1
    print(f"{verdict:26} {name}")
    if found:
        m = s.model()
        print("    " + ", ".join(f"{d.name()} = {m[d].as_decimal(3)}" for d in m.decls()))


def keyrow(W, weights, fills, spans=None):
    """RowLayout.spans: the (x, width) of each key in a row `W` wide."""
    n = len(weights)
    spans = spans or [False] * n
    inner = [(w - 1) * SPACING if sp else 0 for w, sp in zip(weights, spans)]
    gaps = SPACING * (n - 1) + sum(inner)
    weight = sum(weights)
    unit0 = (W - SPACING * 9) / 10
    unit = If(weight * unit0 + gaps > W, (W - gaps) / weight, unit0)
    fill_weight = sum(w for w, f in zip(weights, fills) if f)
    spare = If(W - (weight * unit + gaps) > 0, W - (weight * unit + gaps), 0) if any(fills) else 0
    widths = [w * unit + i + (spare * w / fill_weight if f else 0) for w, i, f in zip(weights, inner, fills)]
    total = sum(widths) + SPACING * (n - 1)
    x = (W - total) / 2
    out = []
    for w in widths:
        out.append((x, w))
        x = x + w + SPACING
    return out


width = Real("width")
W = width - 2 * SIDE
in_range = And(width >= WIDTHS[0], width <= WIDTHS[1])

FUNCTION = {"abc": 1, "qwerty": RealVal(145) / 100}  # KeyboardRows.functionWeight
LAST_ROW = {"abc": 7, "qwerty": 7}
TOP_ROWS = {"abc": [10, 9], "qwerty": [10, 9]}

print("Key rows")
for order, fw in FUNCTION.items():
    n = LAST_ROW[order]
    letters = keyrow(W, [fw] + [1] * n + [fw], [True] + [False] * n + [True])
    numbers = keyrow(W, [fw, n, fw], [True, False, True], [False, True, False])

    # The comment on the 123 layer: "delete exactly where it is on the letters, so switching layers never moves it".
    check(
        f"{order}: delete sits in the same place on letters and 123",
        And(letters[-1][0] == numbers[-1][0], letters[-1][1] == numbers[-1][1]),
        in_range,
    )
    # "Letter tiles never fill, so a tile is the same width in every row."
    top = keyrow(W, [1] * TOP_ROWS[order][0], [False] * TOP_ROWS[order][0])
    check(f"{order}: a letter tile is as wide in the last row as the top", letters[1][1] == top[0][1], in_range)
    # Rows with a key that fills meet both edges of the tray.
    check(
        f"{order}: the last row runs edge to edge",
        And(letters[0][0] == 0, letters[-1][0] + letters[-1][1] == W),
        in_range,
    )
    # Every key has room.
    check(f"{order}: every key in the last row is wider than 20pt", And(*[w > 20 for _, w in letters]), in_range)

for globe in (False, True):
    weights = [RealVal(x) for x in (("1.5", "1.2", "4.6", "2") if globe else ("2.3", "5", "2.3"))]
    bottom = keyrow(W, weights, [True] * len(weights))
    check(
        f"bottom row {'with' if globe else 'without'} globe runs edge to edge",
        And(bottom[0][0] == 0, bottom[-1][0] + bottom[-1][1] == W),
        in_range,
    )

# The popup (PhonogramPopup.swift). Choices are a letter plus its teams: 2 to 8 with today's phonograms.
CHIP, GAP, INSET, MARGIN = 38, 5, 6, 4


def popup(anchor_mid, n, fixed):
    room = (width - 2 * MARGIN - 2 * INSET - (n - 1) * GAP) / n
    chip = If(room < CHIP, room, CHIP)
    size = n * chip + (n - 1) * GAP + 2 * INSET
    x0 = anchor_mid - INSET - chip / 2
    x = If(x0 < MARGIN, MARGIN, x0)
    x = If(x > width - MARGIN - size, width - MARGIN - size, x)
    slots = [x + INSET + i * (chip + GAP) + chip / 2 for i in range(n)]
    if fixed:
        # The fix: the letter takes the slot nearest the held key.
        letter = slots[0]
        for i in range(1, n):
            letter = If(abs_(slots[i] - anchor_mid) < abs_(letter - anchor_mid), slots[i], letter)
    else:
        letter = slots[0]
    return x, size, chip, slots, letter


def abs_(v):
    return If(v < 0, -v, v)


mid = Real("key_mid")
unit = (W - SPACING * 9) / 10
on_a_tile = And(mid >= SIDE + unit / 2, mid <= width - SIDE - unit / 2)

print("Phonogram popup")
for n in (2, 3, 4, 5, 6, 8):
    x, size, chip, slots, letter = popup(mid, n, fixed=True)
    check(
        f"{n} choices: the popup stays inside the keyboard",
        And(x >= MARGIN, x + size <= width - MARGIN, chip > 0),
        in_range,
        on_a_tile,
    )

    def nearest_is(target, slots=slots):
        return And(*[abs_(target - mid) <= abs_(s - mid) for s in slots])

    _, _, _, old_slots, old_letter = popup(mid, n, fixed=False)
    check(
        f"{n} choices, before the fix: the letter's chip is the one nearest the held key",
        nearest_is(old_letter, old_slots),
        in_range,
        on_a_tile,
        expect_counterexample=True,
    )
    check(f"{n} choices, after the fix: the letter's chip is nearest the held key", nearest_is(letter), in_range, on_a_tile)
    check(
        f"{n} choices, after the fix: the letter's chip overlaps the held key's center",
        abs_(letter - mid) <= (chip + GAP) / 2,
        in_range,
        on_a_tile,
    )

# A pressed letter, digit or mark lifts a copy as tall as the key and 1.45 times as wide, 0.1 of the key's height above
# it, moved in from any edge it would cross (LiftedTilePlace in Keys.swift). Apple's keyboard extensions can't draw
# outside their frame, so before the move an iPad's top row lost 14pt of it (ENG-2967) and any top row with the strip
# off lost most of it. The tile is 43pt on iPhone and 60pt on iPad (KeyboardView.tileHeight), and the top row starts at
# least 5pt down (topInset, with the strip off).
tile, key_x, key_y, key_w, board = Real("tile"), Real("key_x"), Real("key_y"), Real("key_w"), Real("board")
lift_w = key_w * RealVal(145) / 100
lift_wants_x = key_x + (key_w - lift_w) / 2
lift_wants_y = key_y - tile * RealVal(11) / 10
at_most_right = If(lift_wants_x <= board - lift_w, lift_wants_x, board - lift_w)
lift_x = If(at_most_right >= 0, at_most_right, RealVal(0))
lift_y = If(lift_wants_y >= 0, lift_wants_y, RealVal(0))
on_the_board = And(tile > 0, key_w > 0, lift_w <= board, key_x >= 0, key_x + key_w <= board, key_y >= 5)

print("Lifted tile")
check("a lifted copy stays inside the keyboard's top and sides", And(lift_y >= 0, lift_x >= 0, lift_x + lift_w <= board), on_the_board)
check("a lifted copy never drops below its key", lift_y + tile <= key_y + tile, on_the_board)

sys.exit(1 if failures else 0)
