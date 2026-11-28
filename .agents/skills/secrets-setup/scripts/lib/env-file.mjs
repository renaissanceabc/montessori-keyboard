// Reads env values for migrate.sh without ever printing one.
//
//   env-file.mjs names FILE              NAME<TAB>state per line, where state is
//                                         set, empty, sensitive (Vercel's
//                                         "[SENSITIVE]" stand-in) or creds (a URL
//                                         with a user or password in it)
//   env-file.mjs value FILE NAME          the value on stdout, no newline. Exits
//                                         1 when empty or missing, 3 for "[SENSITIVE]"
//   env-file.mjs hash FILE KEYFILE        NAME<TAB>HMAC-SHA256 per readable value
//   env-file.mjs hash-json FILE KEYFILE   the same for `infisical ... export --format=json`
//   env-file.mjs hash-raw NAME FILE KEYFILE   one value read raw (an `op read` file)
//   env-file.mjs pick FILE NAME...         copy those NAME= lines to stdout (redirected to a
//                                         private file by migrate.sh, never the terminal)
//
// FILE is what `vercel env pull` writes: NAME="value" with only \n and \r
// escaped and inner quotes left alone, which dotenv parsers misread. The
// HMAC key is random per run (migrate.sh makes it in its private temp folder),
// so a hash is useless outside that run. Hashes only ever go to files in that
// folder; migrate.sh prints same / different, never a hash.
import { createHmac } from "node:crypto";
import { readFileSync } from "node:fs";

const SENSITIVE = "[SENSITIVE]";
const CREDS = /^[a-z][a-z0-9+.-]*:\/\/[^/@\s]*:[^/@\s]*@/iu;

function parse(text) {
  const out = new Map();
  for (const line of text.split("\n")) {
    const match = /^([A-Za-z_][A-Za-z0-9_]*)=(.*)$/u.exec(line);
    if (!match) {
      continue;
    }
    const raw = match[2];
    const quoted = raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"');
    out.set(
      match[1],
      (quoted ? raw.slice(1, -1) : raw).replaceAll(/\\([nr])/gu, (_, ch) =>
        ch === "n" ? "\n" : "\r"
      )
    );
  }
  return out;
}

function state(value) {
  if (value === undefined || value === "") {
    return "empty";
  }
  if (value === SENSITIVE) {
    return "sensitive";
  }
  return CREDS.test(value) ? "creds" : "set";
}

const hmac = (key, value) =>
  createHmac("sha256", key).update(value).digest("hex");

function main(argv) {
  const [mode, ...rest] = argv;
  if (mode === "names") {
    for (const [name, value] of parse(readFileSync(rest[0], "utf-8"))) {
      process.stdout.write(`${name}\t${state(value)}\n`);
    }
    return 0;
  }
  if (mode === "value") {
    const value = parse(readFileSync(rest[0], "utf-8")).get(rest[1]);
    const s = state(value);
    if (s === "empty") {
      return 1;
    }
    if (s === "sensitive") {
      return 3;
    }
    process.stdout.write(value);
    return 0;
  }
  if (mode === "hash") {
    const key = readFileSync(rest[1]);
    for (const [name, value] of parse(readFileSync(rest[0], "utf-8"))) {
      const s = state(value);
      if (s === "set" || s === "creds") {
        process.stdout.write(`${name}\t${hmac(key, value)}\n`);
      }
    }
    return 0;
  }
  if (mode === "hash-json") {
    const key = readFileSync(rest[1]);
    const rows = JSON.parse(readFileSync(rest[0], "utf-8") || "[]");
    for (const row of rows) {
      const name = row.key ?? row.secretKey;
      const value = row.value ?? row.secretValue ?? "";
      if (name && value !== "" && value !== SENSITIVE) {
        process.stdout.write(`${name}\t${hmac(key, value)}\n`);
      } else if (name && value === SENSITIVE) {
        process.stdout.write(`${name}\tplaceholder\n`);
      }
    }
    return 0;
  }
  if (mode === "pick") {
    // Copy the named lines, as written, into another env file (stdout goes to
    // a file in the private temp folder, never the terminal).
    const keep = new Set(rest.slice(1));
    for (const line of readFileSync(rest[0], "utf-8").split("\n")) {
      const name = /^([A-Za-z_][A-Za-z0-9_]*)=/u.exec(line)?.[1];
      if (name && keep.has(name)) {
        process.stdout.write(`${line}\n`);
      }
    }
    return 0;
  }
  if (mode === "hash-raw") {
    const value = readFileSync(rest[1], "utf-8");
    if (value !== "") {
      process.stdout.write(
        `${rest[0]}\t${hmac(readFileSync(rest[2]), value)}\n`
      );
    }
    return 0;
  }
  process.stderr.write(
    "usage: env-file.mjs names|value|hash|hash-json|hash-raw ...\n"
  );
  return 2;
}

process.exit(main(process.argv.slice(2)));
