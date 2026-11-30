"""An exhaustive model check of a key press (`KeyButton` in Keys.swift), before and after the fix.

The claim: every press that ends (rather than being cancelled by the system) does something. A tap types
the key; a hold that opens the phonogram popup hands the lift to the popup. Delete repeats while held.

Every sequence of touch events up to `DEPTH` long is replayed against a model of KeyButton's state, for a
letter with phonograms, a letter without, and delete. Run: python3 apps/ios/Proofs/press.py
"""

import itertools
import sys

DEPTH = 6
EVENTS = ("down", "move", "timer", "end", "cancel")


def run(events, key, fixed):
    """Replays touch events. Returns what the key did, or None if the run broke the touch rules."""
    active = held = timer = down = False
    did = []
    for e in events:
        if e == "down":
            if down:
                return None
            down = True
            if not active:  # onChanged fires begin() on the first change
                active, held = True, False
                if key["repeats"]:
                    did.append("tap")
                    timer = True
                elif key["holds"]:
                    timer = True
        elif e == "move":
            if not down:
                return None
        elif e == "timer":
            if not timer:
                return None
            if key["repeats"]:
                held = True
                did.append("tap")
            else:
                timer = False
                opened = key["teams"]  # KeyboardModel.hold opens the popup only for a letter with teams
                held = opened if fixed else True  # before the fix, held was set whether or not it opened
                if opened:
                    did.append("popup")
        elif e in ("end", "cancel"):
            if not down:
                return None
            down = False
            if e == "end" and active:
                timer = False
                active = False
                if held and not key["repeats"]:
                    did.append("lift")  # liftFromTray: types the choice if the popup is open
                if not key["repeats"] and not held:
                    did.append("tap")
                held = False
            elif e == "cancel":
                timer = active = held = False
    return did, down


KEYS = {
    "letter with teams (s)": {"holds": True, "teams": True, "repeats": False},
    "letter without teams (b)": {"holds": True, "teams": False, "repeats": False},
    "delete": {"holds": False, "teams": False, "repeats": True},
}


def ok(did):
    """A finished press typed (tap), or opened the popup and lifted into it."""
    if "tap" in did:
        return True
    return "popup" in did and "lift" in did


failures = 0
for fixed in (False, True):
    print("after the fix" if fixed else "before the fix")
    for name, key in KEYS.items():
        bad = None
        for depth in range(1, DEPTH + 1):
            for events in itertools.product(EVENTS, repeat=depth):
                result = run(events, key, fixed)
                if result is None:
                    continue
                did, still_down = result
                # One whole press: down first, end last, never cancelled.
                if events[0] != "down" or events[-1] != "end" or "cancel" in events or still_down:
                    continue
                if events.count("down") != 1:
                    continue
                if not ok(did) and bad is None:
                    bad = events
        verdict = "holds" if bad is None else "counterexample: " + " → ".join(bad)
        print(f"  {name:26} {verdict}")
        if fixed and bad is not None:
            failures += 1

sys.exit(1 if failures else 0)
