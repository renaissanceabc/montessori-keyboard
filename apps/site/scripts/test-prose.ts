import { API } from "typescript/async";
import { getLeadingCommentRanges, isStatement, type Node } from "typescript/ast";

// Only a sentence directly above a statement. Keep directives, examples,
// trailing comments and line positions significant, even inside test files.
const prose = /^ *\/\/ [A-Z][a-z]+ [A-Za-z0-9 ,'.]+\.$/;
const special =
  /\b(?:ignore|skip|disable|enable|coverage|istanbul|c8|example|doctest|expect|prettier|eslint|oxlint)\b/i;

export async function onlyProse(file: string, before: string, after: string) {
  const lines = before.split("\n");
  const next = after.split("\n");
  if (lines.length !== next.length) return false;
  const index = lines.findIndex((line, i) => line !== next[i]);
  if (index < 0 || lines.some((line, i) => i !== index && line !== next[i])) return false;
  if (![lines[index], next[index]].every((line) => line && prose.test(line) && !special.test(line)))
    return false;

  // Both lines contain only plain ASCII prose after //. Verify that the
  // original is actual trivia, not text inside a template, JSX or a block.
  if (lines[index - 1]?.trimStart().startsWith("//")) return false;
  const start = before.indexOf("//", lines.slice(0, index).join("\n").length);
  const end = before.indexOf("\n", start);
  await using api = new API();
  const { sourceFile } = await api.createSourceFile(file, before);
  function visit(node: Node): boolean | undefined {
    if (
      isStatement(node) &&
      node.pos <= start &&
      /^\n *$/.test(before.slice(end, node.getStart(sourceFile))) &&
      getLeadingCommentRanges(before, node.pos)?.some((c) => c.pos === start)
    )
      return true;
    return node.forEachChild(visit);
  }
  return visit(sourceFile) === true;
}
