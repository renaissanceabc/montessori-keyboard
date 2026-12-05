#!/usr/bin/env node
// Drives the site with Playwright, one browser per journey, and writes the evidence.
// Run it through `site.sh drive`, which passes VERIFY_SITE_URL and VERIFY_SITE_EVIDENCE.
//
// site.sh drive --name <journey> [--width 1440] [--height 900] [--scheme light|dark]
//               [--mobile] [--reduced-motion] [--allow-console-errors] -- <step> <step> ...
//
// Each step is one argument; quote names with spaces: 'click button "Skip to content"'.
//   goto <path> [status]              open a page and wait for the network to settle; status asserts it (404)
//   reload                            reload the page (state kept in localStorage survives)
//   scope [<selector>]                limit later role lookups (e.g. css=.mk-live, role=group[name="Order"]); bare resets
//   click <role> <name>               click the element with that ARIA role and exact accessible name
//   click-text <text>                 click the element whose own text is exactly that (FAQ summaries have no role)
//   focus-text <text>                 move keyboard focus to that element, for a press that follows
//   tap <role> <name>                 touch tap (needs --mobile)
//   hold <role> <name> [ms]           press and hold with the mouse (default 700ms), then release
//   press <key>                       keyboard key, e.g. Tab, Enter, Escape
//   scroll <role> <name>              scroll the element into view
//   expect <role> <name>              the element is visible
//   expect-none <role> <name>         no such element is visible
//   expect-attr <role> <name> <attr> <value>
//   expect-focus <role> [<name>]      the element has keyboard focus (bare `main` for the main region)
//   expect-text <text>                visible text (substring) inside the scope
//   expect-url <path>                 the current path
//   expect-title <text>               document title contains text
//   wait <ms>                         last resort; prefer an expect
//   shot <name> [full]                screenshot <name>.png (viewport, or full page)
//   aria <name>                       ARIA snapshot of the scope (or <main>) to <name>.aria.txt
//
// Writes to $VERIFY_SITE_EVIDENCE/<journey>/: steps.log, *.png, *.aria.txt, network.json,
// console.log, summary.json. Exit 1 when a step fails, 2 when the steps pass but the page
// requested another host, threw, or logged a console error (CSP violations included).

import { appendFileSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const { chromium, devices } = require("playwright");

const base = process.env.VERIFY_SITE_URL;
const evidenceRoot = process.env.VERIFY_SITE_EVIDENCE;

if (!base || !evidenceRoot) {
  console.error("run through site.sh drive (VERIFY_SITE_URL and VERIFY_SITE_EVIDENCE unset)");
  process.exit(64);
}

const argv = process.argv.slice(2);
const split = argv.indexOf("--");
const opts = split === -1 ? argv : argv.slice(0, split);
const steps = split === -1 ? [] : argv.slice(split + 1);
const opt = (name, fallback) => {
  const i = opts.indexOf(`--${name}`);

  return i === -1 ? fallback : opts[i + 1];
};
const flag = (name) => opts.includes(`--${name}`);

const name = opt("name");

if (!name || !steps.length) {
  console.error("usage: site.sh drive --name <journey> [options] -- <step> ...");
  process.exit(64);
}

// A journey's folder holds one drive: driving the same name again in a run replaces it.
const dir = join(evidenceRoot, name);
rmSync(dir, { recursive: true, force: true });
mkdirSync(dir, { recursive: true });
const log = (line) => {
  console.log(line);
  appendFileSync(join(dir, "steps.log"), `${line}\n`);
};

/** Splits a step on spaces, keeping "double quoted" words together. */
const tokens = (step) => [...step.matchAll(/"([^"]*)"|(\S+)/g)].map((m) => m[1] ?? m[2]);

const mobile = flag("mobile");
const context = {
  ...(mobile ? devices["iPhone 13"] : {}),
  viewport: mobile
    ? { width: 390, height: 844 }
    : { width: Number(opt("width", 1440)), height: Number(opt("height", 900)) },
  colorScheme: opt("scheme", "light"),
  reducedMotion: flag("reduced-motion") ? "reduce" : "no-preference",
};

const origin = new URL(base).origin;
const network = [];
const consoleLines = [];
const problems = [];
const excused = [];

const browser = await chromium.launch();
const page = await (await browser.newContext(context)).newPage();

page.on("request", (r) => {
  const sameOrigin = r.url().startsWith(origin) || r.url().startsWith("data:");
  network.push({ url: r.url(), method: r.method(), type: r.resourceType(), sameOrigin });
  if (!sameOrigin) problems.push(`request to another host: ${r.url()}`);
});
page.on("response", (r) => {
  const entry = network.findLast((n) => n.url === r.url() && n.status === undefined);
  if (entry) entry.status = r.status();
});
page.on("console", (m) => {
  consoleLines.push(`[${m.type()}] ${m.text()}`);
  if (m.type() !== "error") return;
  const i = excused.findIndex((e) => m.text().includes(e));
  if (i === -1) problems.push(`console error: ${m.text()}`);
  else excused.splice(i, 1);
});
page.on("pageerror", (e) => problems.push(`page error: ${e.message}`));

let scope = null;
const root = () => scope ?? page;
const byRole = (role, label) => root().getByRole(role, { name: label, exact: true });
const T = 5000;

const actions = {
  goto: async (path, status) => {
    // A goto that expects an error status (the 404 page) excuses the console error the browser logs for it.
    if (status) excused.push(`status of ${status}`);
    const res = await page.goto(new URL(path, base).href, { waitUntil: "networkidle" });
    if (status && String(res?.status()) !== status) throw new Error(`HTTP ${res?.status()}, wanted ${status}`);
    return `HTTP ${res?.status()} ${page.url()}`;
  },
  reload: async () => {
    const res = await page.reload({ waitUntil: "networkidle" });
    return `HTTP ${res?.status()} ${page.url()}`;
  },
  scope: async (selector) => {
    scope = selector ? page.locator(selector).first() : null;
    if (scope) await scope.waitFor({ state: "visible", timeout: T });
    return selector ? `scope ${selector}` : "scope reset";
  },
  click: async (role, label) => byRole(role, label).click({ timeout: T }),
  "click-text": async (text) => root().getByText(text, { exact: true }).first().click({ timeout: T }),
  "focus-text": async (text) => {
    // The text often sits in a span; focus the control around it (a <summary>, link or button).
    const el = root().getByText(text, { exact: true }).first();
    await el.waitFor({ state: "visible", timeout: T });
    await el.evaluate((n) => (n.closest("summary, a, button, [tabindex]") ?? n).focus());
  },
  tap: async (role, label) => byRole(role, label).tap({ timeout: T }),
  hold: async (role, label, ms = "700") => {
    const el = byRole(role, label);
    await el.scrollIntoViewIfNeeded({ timeout: T });
    const box = await el.boundingBox();
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
    await page.mouse.down();
    await page.waitForTimeout(Number(ms));
    await page.mouse.up();
  },
  press: async (key) => page.keyboard.press(key),
  scroll: async (role, label) => byRole(role, label).scrollIntoViewIfNeeded({ timeout: T }),
  expect: async (role, label) => byRole(role, label).waitFor({ state: "visible", timeout: T }),
  "expect-none": async (role, label) => {
    const n = await byRole(role, label)
      .filter({ visible: true })
      .count();
    if (n) throw new Error(`${n} visible ${role} "${label}"`);
  },
  "expect-attr": async (role, label, attr, value) => {
    const el = byRole(role, label);
    await el.waitFor({ state: "attached", timeout: T });
    let got;
    // Polls, because some state lands after an animation (a smooth scroll, a transition).
    for (const until = Date.now() + T; Date.now() < until; await page.waitForTimeout(100)) {
      got = await el.getAttribute(attr);
      if (got === value) return;
    }
    throw new Error(`${attr}="${got}", wanted "${value}"`);
  },
  "expect-focus": async (role, label) => {
    const el = role === "main" && !label ? page.locator("main") : byRole(role, label);
    for (const until = Date.now() + T; Date.now() < until; await page.waitForTimeout(100)) {
      if (await el.evaluate((n) => n === document.activeElement).catch(() => false)) return;
    }
    const active = await page.evaluate(() => document.activeElement?.outerHTML.slice(0, 80));
    throw new Error(`focus is on ${active}`);
  },
  "expect-text": async (text) =>
    root().getByText(text, { exact: false }).first().waitFor({ state: "visible", timeout: T }),
  "expect-url": async (path) => {
    // Client-side navigation lands after the click returns, so wait for it.
    await page
      .waitForURL((u) => u.pathname === path, { timeout: T, waitUntil: "commit" })
      .catch(() => {
        throw new Error(`at ${new URL(page.url()).pathname}, wanted ${path}`);
      });
  },
  "expect-title": async (text) => {
    const got = await page.title();
    if (!got.includes(text)) throw new Error(`title "${got}"`);
  },
  wait: async (ms) => page.waitForTimeout(Number(ms)),
  shot: async (file, full) => {
    // Let finite animations land (a page settling in after a navigation, a sidebar folding);
    // looping ones, like the caret and the demos, never finish, so they are left alone.
    await page
      .evaluate(() =>
        Promise.race([
          Promise.all(
            document
              .getAnimations()
              .filter((a) => a.playState === "running" && a.effect?.getComputedTiming().endTime !== Infinity)
              .map((a) => a.finished.catch(() => {})),
          ),
          new Promise((r) => setTimeout(r, 2000)),
        ]),
      )
      .catch(() => {});
    await page.screenshot({ path: join(dir, `${file}.png`), fullPage: full === "full" });
    return `${file}.png`;
  },
  aria: async (file) => {
    const target = scope ?? page.locator("main");
    writeFileSync(join(dir, `${file}.aria.txt`), await target.ariaSnapshot());
    return `${file}.aria.txt`;
  },
};

log(`# ${name} at ${base} ${JSON.stringify(context.viewport)} ${context.colorScheme} ${new Date().toISOString()}`);
let failed = null;

for (const [i, step] of steps.entries()) {
  const [verb, ...args] = tokens(step);
  const action = actions[verb];
  const started = Date.now();

  try {
    if (!action) throw new Error(`unknown step "${verb}"`);
    const note = await action(...args);
    log(`ok   ${i + 1}. ${step}${typeof note === "string" ? `  -> ${note}` : ""}  (${Date.now() - started}ms)`);
  } catch (e) {
    failed = { step: i + 1, text: step, error: e.message.split("\n")[0] };
    log(`FAIL ${i + 1}. ${step}  -> ${failed.error}`);
    await page.screenshot({ path: join(dir, "failure.png") }).catch(() => {});
    await page
      .locator("body")
      .ariaSnapshot()
      .then((s) => writeFileSync(join(dir, "failure.aria.txt"), s))
      .catch(() => {});
    break;
  }
}

await browser.close();

const counted = flag("allow-console-errors")
  ? problems.filter((p) => !p.startsWith("console error"))
  : problems;
writeFileSync(join(dir, "network.json"), JSON.stringify(network, null, 2));
writeFileSync(join(dir, "console.log"), consoleLines.join("\n"));
const summary = {
  journey: name,
  url: base,
  context,
  steps: steps.length,
  failed,
  problems,
  offOriginRequests: network.filter((n) => !n.sameOrigin).length,
  requests: network.length,
  finished: new Date().toISOString(),
};
writeFileSync(join(dir, "summary.json"), JSON.stringify(summary, null, 2));

for (const p of problems) log(`problem: ${p}`);
log(failed ? `RESULT FAIL at step ${failed.step}` : counted.length ? "RESULT FAIL (problems above)" : "RESULT PASS");
log(`evidence: ${dir}`);
process.exit(failed ? 1 : counted.length ? 2 : 0);
