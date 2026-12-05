# Navigation

A visitor moves around the site from the sidebar (a bar across the top on a phone): Overview, Install, Features, Privacy and FAQ, with Terms and Credits in the footer. On Features the sidebar opens the page's sections beneath it and marks the one being read. A skip link jumps past the sidebar, the old `/guide` address lands on Install, and any other unknown address shows the not-found page.

## Sub-features

- `nav-pages` opens each sidebar page and marks it as the current page.
- `nav-footer` opens Terms and Credits from the footer.
- `nav-sections` lists the Features sections in the sidebar and marks the one scrolled to.
- `nav-skip` moves keyboard focus past the sidebar to the content.
- `nav-redirect` sends `/guide` to `/install`.
- `nav-not-found` shows the not-found page with a 404 for an unknown address.
- `nav-phone` shows the pages as a bar across the top at phone width.

## How to get to it (user POV)

- Choose a page in the sidebar, or in the bar across the top on a phone.
- Choose `Terms` or `Credits` in the footer at the bottom of any page.
- On Features, choose a section under `Features` in the sidebar, or scroll.
- Press Tab once on any page to reach `Skip to content`.
- Type an address: `/guide`, or one the site does not have.

## Driving it with site.sh

Preconditions:

- Baseline preconditions from the index hold.

- **Pages.** Walk the sidebar. Run `$S drive --name nav-pages -- 'goto /' 'scope role=navigation[name="Site"]' 'expect-attr link Overview aria-current page' 'click link Install' 'expect-url /install' 'expect-attr link Install aria-current page' 'click link Features' 'expect-url /features' 'click link Privacy' 'expect-url /privacy' 'click link FAQ' 'expect-url /faq' 'expect-attr link FAQ aria-current page' 'scope' 'expect-title "FAQ"' 'shot faq'`. Each click lands on its path without a full reload, the link reads `aria-current="page"`, and the title names the page.
- **Footer.** Open Terms and Credits. Run `$S drive --name nav-footer -- 'goto /' 'click link Terms' 'expect-url /terms' 'expect heading "Terms of Service"' 'click link Credits' 'expect-url /credits' 'shot credits'`. Both pages open from the footer.
- **Sections.** Jump to a section. Run `$S drive --name nav-sections -- 'goto /features' 'scope role=navigation[name="Site"]' 'expect-attr link "The tiles" aria-current location' 'click link Phonograms' 'expect-attr link Phonograms aria-current location' 'click link "Companion app"' 'expect-attr link "Companion app" aria-current location' 'expect-url /features' 'shot sections'`. The page scrolls to the section and the sidebar marks it; on any other page the sections are folded away.
- **Skip link.** Tab once. Run `$S drive --name nav-skip -- 'goto /features' 'press Tab' 'expect-focus link "Skip to content"' 'shot skip' 'press Enter' 'expect-focus main'`. The link shows on focus and Enter moves focus to the content.
- **Redirect and not found.** Run `$S drive --name nav-not-found -- 'goto /guide' 'expect-url /install' 'goto /nope 404' 'expect-title "Not found"' 'expect-text "no page at this address"' 'scope role=main' 'click link Overview' 'expect-url /' 'shot back'`. `/guide` lands on Install; `/nope` answers 404 with the not-found page, whose link goes back to Overview.
- **Phone.** Run `$S drive --name nav-phone --mobile -- 'goto /' 'shot bar' 'scope role=navigation[name="Site"]' 'tap link Features' 'expect-url /features' 'scope' 'shot features'`. The pages sit in a bar across the top and a tap opens one.

## Gotchas

- The Features sections stay in the DOM on every page but are inert and folded away, so a section link is only clickable on Features.
- The current section updates after the smooth scroll ends. Use `expect-attr`, which polls, not an immediate snapshot.
- `/guide` and the security headers come from `vercel.json`. `serve.mjs` applies them; `next dev` does not, so a redirect check there fails for the wrong reason.
- The not-found page logs a console error for its own 404. `goto /nope 404` excuses exactly that one; do not reach for `--allow-console-errors`.
- `Overview` is a link in the sidebar and in the not-found text. Scope to `role=main` for the one in the text.
