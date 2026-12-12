/**
 * Repo rules for the Swift that swift-format and SwiftLint don't hold, and that must also run
 * where there is no Swift toolchain (cloud sessions, CI's ubuntu Check job). `bun run lint` runs
 * it over every Swift file; the pre-commit hook runs it over the staged ones.
 *
 *   bun scripts/swift-rules.ts [files...]
 *
 * Each rule names the fix in its message. An exception goes on the offending line, with a reason,
 * an expiry date and the human who approved it:
 *
 *   // swift-rules-allow palette: <reason>; until 2027-03-01; approved by Karel
 *
 * An expired exception fails like the line it excused.
 */
import { readFileSync } from "node:fs";
import { join, relative, resolve } from "node:path";

type Finding = { file: string; line: number; rule: string; message: string };

type LineRule = {
  name: string;
  /** Repo-relative paths the rule skips. */
  skip?: (path: string) => boolean;
  /** The line's code, then the code of the lines before it, nearest first. */
  test: (line: string, before: string[]) => boolean;
  message: string;
};

type FileRule = {
  name: string;
  check: (lines: string[]) => { line: number; message: string }[];
};

const root = join(import.meta.dirname, "..");

/** The line's code: a `//` comment dropped and string literals emptied, so text and notes never match. */
function code(line: string): string {
  let out = "";
  let inString = false;
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (inString && c === "\\") i++;
    else if (c === '"') {
      inString = !inString;
      out += c;
    } else if (!inString && c === "/" && line[i + 1] === "/") break;
    else if (!inString) out += c;
  }
  return out;
}

const systemFont =
  /\bFont\.system\b|\.system\(size:|\bUIFont\.(systemFont|boldSystemFont|preferredFont)\b/;
const textStyle =
  /\.font\(\.(largeTitle|title|title2|title3|headline|subheadline|body|callout|footnote|caption|caption2)\b/;

const lineRules: LineRule[] = [
  {
    // NumberMarks.swift drew the seven's rim and the rods from raw hex twice (594a476, 7d94e91).
    name: "palette",
    skip: (path) =>
      path === "apps/ios/Sources/UI/Theme.swift" || path === "apps/ios/Sources/Core/Beads.swift",
    test: (line) =>
      /\b0x[0-9A-Fa-f]{6}\b|\b(UI)?Color\(\s*(red|white|hue|\.sRGB|displayP3)\b|\bColor\.(red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|white|gray|black)\b/.test(
        line,
      ),
    message:
      "a color outside Palette: add it to `Palette` in apps/ios/Sources/UI/Theme.swift (maple and walnut) and read it from `@Environment(\\.palette)`, or to `BeadStair` in apps/ios/Sources/Core/Beads.swift for a bead or rod color",
  },
  {
    // AGENTS.md said "Nothing leaves the device" in prose only (ENG-3271).
    name: "offline",
    test: (line) =>
      /\b(URLSession|URLRequest|NWConnection|NWPathMonitor|WKWebView|SFSafariViewController)\b|^\s*import\s+(Network|WebKit|SafariServices)\b/.test(
        line,
      ),
    message:
      "a network API: the app and the keyboard make no network requests (no analytics, accounts or downloads). To open a web page, use SwiftUI's `Link`, which hands it to Safari",
  },
  {
    // AGENTS.md said "MontessoriCore stays nonisolated", with no UI, in prose only (ENG-3271).
    name: "core",
    skip: (path) => !path.startsWith("apps/ios/Sources/Core/"),
    test: (line) => /^\s*import\s+(SwiftUI|UIKit)\b|@MainActor\b/.test(line),
    message:
      "MontessoriCore is plain, nonisolated Swift with no UI: move UI code and @MainActor state to MontessoriUI (apps/ios/Sources/UI)",
  },
  {
    // AGENTS.md said "Allo everywhere" in prose only (ENG-3271). SF Symbols may take a text style;
    // a `UIFont(name:) ?? .systemFont` fallback for a missing font file is allowed.
    name: "allo",
    test: (line, before) => {
      if (systemFont.test(line)) return true;
      if (/\.systemFont\(/.test(line)) return !/UIFont\(name:/.test(line);
      if (!textStyle.test(line)) return false;
      return ![line, ...before].some((l) => l.includes("Image(systemName:"));
    },
    message:
      "a system font: text is set in Allo (`TileFont`, apps/ios/Sources/UI/Fonts.swift), which follows Dynamic Type through `relativeTo:`. Only an SF Symbol `Image(systemName:)` may take a text style",
  },
  {
    // AGENTS.md said "Keyboard art is drawn from parts, never a single image" in prose only (ENG-3271).
    name: "parts",
    skip: (path) =>
      !path.startsWith("apps/ios/Sources/UI/") && !path.startsWith("apps/ios/Sources/Keyboard/"),
    test: (line) => /\bImage\("|\bUIImage\(named:|\bImage\(uiImage:/.test(line),
    message:
      "an image in the keyboard: tiles and keys are drawn from parts (face, edge, shadow) as SwiftUI shapes, so they scale and take both palettes. Draw it in code",
  },
];

/**
 * The part of `.swift-format` a grep can hold. swift-format needs Xcode, so a cloud session can't
 * run it, and Swift it would reformat reached develop (27e222f fixed a blank line at the end of
 * NumberMarksTests.swift after #31 merged). CI's iOS job runs swift-format itself.
 */
const layoutFix = "run `bun run format:swift` on a Mac, or fix it by hand (apps/ios/.swift-format)";

const fileRules: FileRule[] = [
  {
    name: "layout",
    check: (lines) => {
      const found: { line: number; message: string }[] = [];
      let blanks = 0;
      lines.forEach((line, index) => {
        const last = index === lines.length - 1;
        if (/[ \t]+$/.test(line))
          found.push({ line: index + 1, message: `trailing whitespace: ${layoutFix}` });
        if (line.includes("\t"))
          found.push({ line: index + 1, message: `a tab: indent with 4 spaces; ${layoutFix}` });
        blanks = line.trim() === "" && !last ? blanks + 1 : 0;
        if (blanks === 2)
          found.push({
            line: index + 1,
            message: `more than one blank line in a row: ${layoutFix}`,
          });
      });
      const end = lines.length;
      if (lines[end - 1] !== "") {
        found.push({ line: end, message: `no newline at the end of the file: ${layoutFix}` });
      } else if (end > 1 && (lines[end - 2] ?? "").trim() === "") {
        found.push({ line: end - 1, message: `a blank line at the end of the file: ${layoutFix}` });
      }
      return found;
    },
  },
];

const allow = /\/\/ swift-rules-allow ([\w-]+): .+; until (\d{4}-\d{2}-\d{2}); approved by \S+/;

function check(path: string, text: string, today: string): Finding[] {
  const findings: Finding[] = [];
  const lines = text.split("\n");
  const excused = (index: number, rule: string) => {
    const match = allow.exec(lines[index] ?? "");
    return match?.[1] === rule && (match[2] ?? "") >= today;
  };
  const codes = lines.map(code);
  lines.forEach((_, index) => {
    const before = codes.slice(Math.max(0, index - 3), index).toReversed();
    for (const rule of lineRules) {
      if (rule.skip?.(path) || !rule.test(codes[index] ?? "", before)) continue;
      if (excused(index, rule.name)) continue;
      findings.push({ file: path, line: index + 1, rule: rule.name, message: rule.message });
    }
  });
  for (const rule of fileRules) {
    for (const { line, message } of rule.check(lines)) {
      if (excused(line - 1, rule.name)) continue;
      findings.push({ file: path, line, rule: rule.name, message });
    }
  }
  return findings;
}

function swiftFiles(): string[] {
  const glob = new Bun.Glob("apps/ios/{Sources,Tests}/**/*.swift");
  const files = [...glob.scanSync({ cwd: root })];
  return [...files, "apps/ios/Project.swift", "apps/ios/Tuist.swift"].toSorted();
}

const args = process.argv.slice(2);
const files = (args.length > 0 ? args : swiftFiles()).filter((file) => file.endsWith(".swift"));
const today = new Date().toISOString().slice(0, 10);
const findings = files.flatMap((file) => {
  const absolute = resolve(process.cwd(), file);
  const path = relative(root, absolute).split("\\").join("/");
  return check(path, readFileSync(absolute, "utf8"), today);
});

for (const f of findings) console.error(`${f.file}:${f.line}: [${f.rule}] ${f.message}`);
if (findings.length > 0) {
  console.error(
    `\nswift-rules: ${findings.length} finding(s). Each message says the fix; the comment above each rule in scripts/swift-rules.ts says why it exists.`,
  );
  process.exit(1);
}
