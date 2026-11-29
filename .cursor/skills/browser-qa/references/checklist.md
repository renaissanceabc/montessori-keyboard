# What looks broken or feels off

Read this during the scan. Each line is something a person notices, followed by the usual cause. Fix the cause, not the width it showed at.

## At narrow widths

- **The page scrolls sideways.** A fixed width, a long unbroken string (a URL, an email, a code block), a table, or a negative margin. `report.json` names the outermost element past the edge. Wrap the string (`overflow-wrap: anywhere`), let the table scroll inside its own container, or let the element shrink (`min-width: 0` on a flex or grid child).
- **Text overlaps, clips or runs out of its box.** A fixed height on something holding text, or an absolutely placed label. Let the height follow the content.
- **A row of buttons or tabs is cut off.** Let it wrap, or let it scroll on its own with a visible edge.
- **Something sits under the notch or the home bar.** Fixed elements need `env(safe-area-inset-*)` padding, and the viewport meta needs `viewport-fit=cover` for those values to be non-zero.
- **A full-height section jumps when the address bar hides.** `100vh` is the tallest viewport on a phone. Use `100dvh`, or `100svh` where it must never be cut off.
- **A sticky header and footer leave little room.** Anything fixed covering a quarter of the screen is flagged. Shrink it, or let it scroll away.

## At wide widths

- **Lines of text run across the whole screen.** Cap the measure near 65 to 75 characters.
- **The layout stops at a tablet design and leaves gaps.** Check 1024, where a phone layout and a desktop layout often both apply badly.

## With touch

- **A button or link is hard to hit.** Under 44 by 44 px is flagged, inline links in a sentence excepted. Grow the hit area with padding or a pseudo-element rather than the visible size where the design is tight.
- **Something only appears on hover.** A menu, a tooltip, an action on a card. On touch it can't be reached. Show it, or open it on tap.
- **A hover style sticks after a tap.** Put hover styles inside `@media (hover: hover)`. The script counts unguarded `:hover` rules.
- **A tap gives no feedback.** Give pressed controls an `:active` state, so the person knows the tap landed before the response arrives.
- **The page zooms when an input gets focus.** iOS zooms on inputs under 16 px. Set them to 16 px; never disable zoom with `maximum-scale` or `user-scalable=no`.
- **The keyboard covers the field or the submit button.** Check forms at 375 with the field focused. Use the right `type` and `inputmode` so the right keyboard shows, and `autocomplete` so it can fill.
- **Scrolling a dialog scrolls the page behind it.** Lock the page while the dialog is open, and set `overscroll-behavior: contain` on the dialog's scroll area.
- **A swipe or drag fights the page scroll.** Set `touch-action` on the element to the axis it owns.

## On 3G

- **A blank screen for seconds.** Look at the filmstrip. Nothing at 2 s usually means render-blocking scripts or fonts, or a page that renders only after its data arrives. Render the shell first.
- **Text invisible, then appears.** A font loaded without `font-display: swap` or a fallback. Fonts are `font-diet`'s job when the bytes are the problem.
- **Content jumps as it loads.** Images without `width` and `height` or `aspect-ratio`, ads or embeds without reserved space, and banners inserted above content. Layout shift over 0.1 is flagged.
- **A button does nothing for a while after a tap.** Show pending state at once and disable the control, so a second tap does not submit twice.
- **A double tap submits twice.** Repeat the main form with two fast taps. Disable on submit and make the server action idempotent where it isn't.
- **A request fails and the page stays silent.** Load the flow on `--network slow-3g` and watch for timeouts. Show an error the person can act on, with a retry.
- **A spinner sits where content will be.** Where the layout is known, a placeholder of the same size feels faster and does not shift.
- **The page loads megabytes.** `report.json` gives requests and KB. Oversized images (serve the width the slot needs), video that autoplays, and scripts the page never runs. Code-splitting and bundle work belong to `tune-up` or the summary when they are large.

## Everywhere

- **A console error or a failed request.** Each one is flagged. A 404 on a font or image is a visible bug. A third-party script failing may not be, and the summary says so.
- **Focus is lost or invisible.** Tab through a dialog once at 1280. Focus should move into it, stay there, and return when it closes.
- **Back does the wrong thing.** Open a dialog or a filter, press back, and check the page returns where the person expects.
