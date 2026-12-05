# FAQ

The FAQ page lists short questions about the keyboard. Each opens its answer beneath it and closes again, without JavaScript, and some answers link on to Privacy, the support email and GitHub.

## Sub-features

- `faq-open` opens a question to show its answer.
- `faq-close` closes it again.
- `faq-links` follows the Privacy link inside an answer.

## How to get to it (user POV)

- Choose `FAQ` in the sidebar, or open `/faq`.
- Click a question, or focus it with Tab and press Enter or Space.

## Driving it with site.sh

Preconditions:

- Baseline preconditions from the index hold.

- **Open.** Choose "What does it cost?". Run `$S drive --name faq-open -- 'goto /faq' 'aria closed' 'click-text "What does it cost?"' 'expect-text "1.99, once"' 'aria open' 'shot open'`. The answer shows the price and that there are no ads, in-app purchases or subscriptions; the snapshot after the click lists the answer under its question.
- **Close.** Choose it again. Run `$S drive --name faq-close -- 'goto /faq' 'click-text "What does it cost?"' 'expect-text "1.99, once"' 'click-text "What does it cost?"' 'aria closed' 'shot closed'`. The answer is gone from the snapshot.
- **Keyboard.** Focus the first question and press Enter, then Space on it again. Run `$S drive --name faq-keyboard -- 'goto /faq' 'focus-text "What is it, and who is it for?"' 'shot focused' 'press Enter' 'expect-text "moveable alphabet, for"' 'press Space' 'aria closed-again'`. The focused question shows the focus ring, Enter opens it, and Space closes it.
- **Link on.** Open the Full Access answer and follow Privacy. Run `$S drive --name faq-links -- 'goto /faq' 'click-text "Why does it ask for Full Access?"' 'scope role=main' 'click link Privacy' 'expect-url /privacy' 'scope' 'expect heading "In short"' 'shot privacy'`. The answer says Full Access is only for letter sounds and key clicks, and its link opens Privacy.

## Gotchas

- Questions are `<details>` with a `<summary>`, which is not a button to the accessibility tree (each shows as a `group`). Use `click-text` with the exact question.
- The `$1.99` in the answer comes from `site.config.ts`. Assert `1.99, once` so a shell never sees a bare `$1`.
- `Privacy` is also a sidebar link. Scope to `role=main` before following the one in the answer.
- Tab order runs through the skip link, the wordmark, the sidebar pages and the appearance switch before the first question, so counting Tabs is brittle. `focus-text` puts focus on the question; the Enter and Space after it are the real keyboard path.
