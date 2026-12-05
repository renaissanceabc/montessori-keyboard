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
  test: (line: string) => boolean;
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

const lineRules: LineRule[] = [
  {
    // NumberMarks.swift drew the seven's rim and the rods from raw hex twice (594a476, 7d94e91).
    name: "palette",
    skip: (path) =>
      path === "apps/ios/Sources/UI/Theme.swift" || path === "apps/ios/Sources/Core/Beads.swift",
    test: (line) =>
      /\b0x[0-9A-Fa-f]{6}\b|\b(UI)?Color\(\s*(red|white|hue|\.sRGB|displayP3)\b|\bColor\.(red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|white|gray|black)\b/.test(
        code(line),
      ),
    message:
      "a color outside Palette: add it to `Palette` in apps/ios/Sources/UI/Theme.swift (maple and walnut) and read it from `@Environment(\\.palette)`, or to `BeadStair` in apps/ios/Sources/Core/Beads.swift for a bead or rod color",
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
  lines.forEach((line, index) => {
    for (const rule of lineRules) {
      if (rule.skip?.(path) || !rule.test(line) || excused(index, rule.name)) continue;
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
    `\nswift-rules: ${findings.length} finding(s). AGENTS.md › Rules says why each rule exists.`,
  );
  process.exit(1);
}
