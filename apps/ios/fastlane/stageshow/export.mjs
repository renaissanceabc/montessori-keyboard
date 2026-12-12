// Renders each App Store screenshot at the store's exact size, as a JPEG with no
// alpha channel (App Store Connect rejects one): stage points times the device scale.
// Run from the Stageshow clone with its preview on port 5199 (README.md here):
//   node examples/mk-appstore/export.mjs <repo>/apps/ios/fastlane/screenshots/en-US
import { launch } from "../../scripts/browser.mjs";

const [out] = process.argv.slice(2);
if (!out) throw new Error("usage: node export.mjs <output folder>");
const shots = [
  ["1-iphone-pad", "iphone-pad", 440, 956, 3],
  ["2-iphone-welcome", "iphone-welcome", 440, 956, 3],
  ["3-iphone-settings", "iphone-settings", 440, 956, 3],
  ["1-ipad-pad", "ipad-pad", 1032, 1376, 2],
  ["2-ipad-welcome", "ipad-welcome", 1032, 1376, 2],
  ["3-ipad-settings", "ipad-settings", 1032, 1376, 2],
];
const browser = await launch();
for (const [file, name, w, h, dpr] of shots) {
  const ctx = await browser.newContext({
    viewport: { width: w + 200, height: h + 200 },
    deviceScaleFactor: dpr,
  });
  const page = await ctx.newPage();
  await page.goto(`http://127.0.0.1:5199/?capture=mk-appstore&shot=${name}`);
  const stage = page.locator("#example .ss-stage").first();
  await stage.waitFor();
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(800);
  const box = await stage.boundingBox();
  if (box.width !== w || box.height !== h)
    throw new Error(`${file}: stage is ${box.width} × ${box.height}, not ${w} × ${h}`);
  await stage.screenshot({
    path: `${out}/${file}.jpg`,
    type: "jpeg",
    quality: 90,
    animations: "disabled",
  });
  console.log(`${file}.jpg ${w * dpr} × ${h * dpr}`);
  await ctx.close();
}
await browser.close();
