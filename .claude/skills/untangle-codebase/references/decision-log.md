# Decision log

The decision log is the untangle's memory. It holds the answer from step 1, every problem from step 2, the fixes from step 3 with the problems under each, and which pull request landed each fix.

## Where it lives

Write it to `untangle-log.md` at the repo root while you work, and keep it out of git with `echo untangle-log.md >> .git/info/exclude`. It is working notes, not a repo document.

Copy it into the ENG ticket after step 2, after step 3, and whenever a round of step 6 ends, under an `Agent notes` section. A cloud session's files disappear with the session; the ticket does not. A new session starts by reading the ticket's copy back into `untangle-log.md`.

## Shape

```md
# Untangle <repo> (ENG-xxxx)

Additions: Comments, Tests | Comments | Tests | none
Started at: <commit sha>
Special cases: <count at start> -> <count after each round>

## Fixes

- [ ] <fix> (#PR when landed)
  - <problem with file:line>
  - <problem with file:line>

## Not yet placed

- <problem with no fix yet>

## Kept

- <special case the system still needs, and why>
```

Quote a `file:line` for every problem, from the commit in `Started at`. A problem with a wrong line costs the reader more than a missing one.

## Example

The list of problems:

```md
- `ui/LogoutDialog.tsx:30` waits 100ms after closing and hopes the message input can take focus by then.
- `ui/Toolbar.tsx:40` and `ui/Menu.tsx:22` call the same actions, each with its own check for when they're disabled.
- `checkout/submit.ts:9` depends directly on `payments/stripe.ts`.
- `shortcuts/keymap.ts:18` has a switch with one case per action, separate from the menu's list.
- `ui/CommandPalette.tsx:55` keeps its own list of actions, and it's missing the newer ones.
- `ui/SettingsDialog.tsx:61` sets a global `skipRefocus` flag to stop the logout dialog it opens from sending focus to the message input.
- `history/undo.ts:30` has a special case for every action that can be undone.
- `refunds/refund.ts:22` wraps every Stripe call in `if (order.provider === "paypal")`.
- Every action handler has to call `track()` by hand, and some don't.
- `ui/Toolbar.test.tsx` and `ui/Menu.test.tsx` test the same actions separately.
```

Then with the fixes:

```md
- Make the general `Dialog` give focus back to whatever had it before it opened, so the wait and the flag can both go.
  - `ui/LogoutDialog.tsx:30` waits 100ms after closing and hopes the message input can take focus by then.
  - `ui/SettingsDialog.tsx:61` sets a global `skipRefocus` flag to stop the logout dialog it opens from sending focus to the message input.
- Define a `PaymentProvider` interface that Stripe and PayPal both implement, so checkout and refunds no longer know which one they're using.
  - `checkout/submit.ts:9` depends directly on `payments/stripe.ts`.
  - `refunds/refund.ts:22` wraps every Stripe call in `if (order.provider === "paypal")`.
- Make every user action a command with a name, a handler and an undo, so the toolbar, menu, shortcuts, palette and undo history all run from one list.
  - `ui/Toolbar.tsx:40` and `ui/Menu.tsx:22` call the same actions, each with its own check for when they're disabled.
  - `shortcuts/keymap.ts:18` has a switch with one case per action, separate from the menu's list.
  - `ui/CommandPalette.tsx:55` keeps its own list of actions, and it's missing the newer ones.
  - `history/undo.ts:30` has a special case for every action that can be undone.
  - Every action handler has to call `track()` by hand, and some don't.
  - `ui/Toolbar.test.tsx` and `ui/Menu.test.tsx` test the same actions separately.
```

Each top-level fix becomes one pull request, labeled `needs-human`.
