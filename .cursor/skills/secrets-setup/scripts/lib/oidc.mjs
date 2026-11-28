// Checks the four shared Infisical machine identities against this repo, for
// `migrate.sh doctor`. Reads what doctor fetched from the Infisical API under
// Karel's own login (OIDC settings and project memberships), never a value.
//
//   oidc.mjs check FACTS.json      one line per check: STATUS<TAB>LABEL<TAB>DETAIL
//                                  (and fix<TAB>-<TAB>TEXT after a failure)
//   oidc.mjs match PATTERN SUBJECT exit 0 when SUBJECT matches PATTERN
//
// Infisical matches subject, audience and claims as globs: `*` matches any
// characters (including `:` and `/`), `?` one, and `{a,b}` either. A group
// with one item, `{production}`, is literal text, so a subject ending in
// `environment:{production}` never matches a real token. That locked prod
// out of education-supply's first rollout, and only the prod build noticed.
import { readFileSync } from "node:fs";

// ---------- glob ----------

// Index of the brace that closes the one at `open`, or -1.
function closing(pattern, open) {
  let depth = 0;
  for (let i = open; i < pattern.length; i += 1) {
    if (pattern[i] === "{") {
      depth += 1;
    } else if (pattern[i] === "}") {
      depth -= 1;
      if (depth === 0) {
        return i;
      }
    }
  }
  return -1;
}

// Top-level comma split of a brace group's body.
function alternatives(body) {
  const parts = [];
  let depth = 0;
  let current = "";
  for (const ch of body) {
    if (ch === "{") {
      depth += 1;
    } else if (ch === "}") {
      depth -= 1;
    }
    if (ch === "," && depth === 0) {
      parts.push(current);
      current = "";
    } else {
      current += ch;
    }
  }
  parts.push(current);
  return parts;
}

const escape = (s) => s.replaceAll(/[.+^$()|[\]\\/]/gu, "\\$&");

function toRegex(pattern) {
  let out = "";
  for (let i = 0; i < pattern.length; i += 1) {
    const ch = pattern[i];
    if (ch === "*") {
      out += ".*";
    } else if (ch === "?") {
      out += ".";
    } else if (ch === "{") {
      const end = closing(pattern, i);
      const parts = end === -1 ? [] : alternatives(pattern.slice(i + 1, end));
      if (parts.length < 2) {
        out += "\\{";
        continue;
      }
      out += `(?:${parts.map(toRegex).join("|")})`;
      i = end;
    } else if (ch === "}") {
      out += "\\}";
    } else {
      out += escape(ch);
    }
  }
  return out;
}

export const matches = (pattern, value) =>
  new RegExp(`^${toRegex(pattern)}$`, "u").test(value);

// Every `{x}` group with a single item, outermost first.
function singletons(pattern) {
  const found = [];
  for (let i = 0; i < pattern.length; i += 1) {
    if (pattern[i] !== "{") {
      continue;
    }
    const end = closing(pattern, i);
    if (end === -1) {
      continue;
    }
    const group = pattern.slice(i, end + 1);
    if (alternatives(pattern.slice(i + 1, end)).length === 1) {
      found.push(group);
    }
  }
  return found;
}

// Drop the braces around each one-item group, innermost first.
function unbrace(pattern) {
  let p = pattern;
  for (;;) {
    const one = singletons(p).at(-1);
    if (!one) {
      return p;
    }
    p = p.replace(one, one.slice(1, -1));
  }
}

// A list as Infisical needs it: bare for one name, braces for more.
const list = (names) =>
  names.length === 1 ? names[0] : `{${[...new Set(names)].join(",")}}`;

// The names a list segment holds: `a`, `{a,b}`, or `{a}` read as a list.
const namesIn = (segment) =>
  segment.startsWith("{") && segment.endsWith("}")
    ? alternatives(segment.slice(1, -1)).filter(Boolean)
    : [segment];

// ---------- what each identity must accept ----------

function expectations(f) {
  const team = f.vercelTeam;
  const project = f.vercelProject;
  const [owner, repo] = (f.ghRepo || "/").split("/");
  const gh = (ctx) =>
    f.ghNewFormat
      ? `repo:${owner}@${f.ghOwnerId}/${repo}@${f.ghRepoId}:${ctx}`
      : `repo:${owner}/${repo}:${ctx}`;
  const prodEnv = f.ghProdEnv || "production";
  return {
    "vercel-prod": {
      kind: "vercel",
      issuer: `https://oidc.vercel.com/${team}`,
      audience: `https://vercel.com/${team}`,
      subjects: [`owner:${team}:project:${project}:environment:production`],
      envs: ["production"],
      project: "prod",
    },
    "vercel-preview": {
      kind: "vercel",
      issuer: `https://oidc.vercel.com/${team}`,
      audience: `https://vercel.com/${team}`,
      subjects: ["preview", ...f.customEnvs].map(
        (e) => `owner:${team}:project:${project}:environment:${e}`
      ),
      envs: ["preview", ...f.customEnvs],
      project: "main",
    },
    "github-ci": {
      kind: "github",
      issuer: "https://token.actions.githubusercontent.com",
      audience: `https://github.com/${owner}`,
      subjects: [gh("pull_request"), gh("ref:refs/heads/develop")],
      context: "*",
      project: "main",
    },
    "github-prod": {
      kind: "github",
      issuer: "https://token.actions.githubusercontent.com",
      audience: `https://github.com/${owner}`,
      subjects: [gh(`environment:${prodEnv}`)],
      context:
        prodEnv === "production"
          ? "environment:production"
          : `environment:{production,${prodEnv}}`,
      project: "prod",
    },
  };
}

// The subject pattern to paste: single-item braces dropped, and this repo's
// name added to the list of onboarded repos or projects when it is missing.
function corrected(pattern, want, f) {
  const fixed = unbrace(pattern || "");
  if (want.subjects.every((s) => matches(fixed, s))) {
    return fixed;
  }
  const [owner, repo] = (f.ghRepo || "/").split("/");
  if (want.kind === "vercel") {
    const m = /^owner:[^:]*:project:(\{[^}]*\}|[^:]*):environment:/u.exec(
      pattern || ""
    );
    const projects = m ? namesIn(m[1]).filter((n) => n && n !== "*") : [];
    return `owner:${f.vercelTeam}:project:${list([...projects, f.vercelProject])}:environment:${list(want.envs)}`;
  }
  const m = /^repo:[^/]*\/(\{[^}]*\}|[^{:]*)/u.exec(pattern || "");
  const repos = m ? namesIn(m[1]).filter((n) => n && n !== "*") : [];
  return `repo:${owner}{,@${f.ghOwnerId || "<owner-id>"}}/${list([...repos, repo])}{,@*}:${want.context}`;
}

// ---------- checks ----------

function check(file) {
  const f = JSON.parse(readFileSync(file, "utf-8"));
  const lines = [];
  const say = (status, label, detail) => lines.push([status, label, detail]);
  const fix = (text) => lines.push(["fix", "-", text]);
  const want = expectations(f);
  const projectId = { main: f.projectId, prod: f.prodProjectId };

  for (const ident of f.identities) {
    const w = want[ident.name];
    const label = `identity:${ident.name}`;
    if (!w) {
      say("warn", label, "not one of the four shared identities; skipped");
      continue;
    }
    const o = ident.oidc;
    if (!o) {
      say(
        "fail",
        label,
        `no OIDC auth readable for ${ident.id} (wrong ID, or not admin in the org?)`
      );
      fix(
        `Infisical > Organization > Access Control > Identities > ${ident.name}: add OIDC Auth`
      );
      continue;
    }
    const subject = (o.boundSubject ?? "").trim();
    const audiences = (o.boundAudiences ?? "")
      .split(",")
      .map((a) => a.trim())
      .filter(Boolean);
    const claims = o.boundClaims ?? {};
    const issuer = (o.boundIssuer ?? "").trim();
    let bad = false;

    if (subject) {
      for (const group of singletons(subject)) {
        say(
          "fail",
          label,
          `subject has ${group}, one item in braces, which Infisical reads as literal text: no token matches`
        );
        bad = true;
      }
      const missed = w.subjects.filter((s) => !matches(subject, s));
      for (const s of missed) {
        say("fail", label, `subject does not match ${s}`);
        bad = true;
      }
      if (!bad) {
        say("ok", label, `subject matches ${w.subjects.join(" and ")}`);
      }
    } else {
      say(
        "fail",
        label,
        "subject is empty: Infisical skips an empty field, so any token from the issuer gets in"
      );
      bad = true;
    }
    if (bad) {
      fix(`set ${ident.name}'s subject to: ${corrected(subject, w, f)}`);
    }

    if (audiences.length === 0) {
      say("fail", label, "audience is empty: Infisical skips an empty field");
      fix(`set ${ident.name}'s audience to: ${w.audience}`);
    } else if (audiences.some((a) => singletons(a).length > 0)) {
      say(
        "fail",
        label,
        "audience has one item in braces, which Infisical reads as literal text"
      );
      fix(`set ${ident.name}'s audience to: ${w.audience}`);
    } else if (audiences.some((a) => matches(a, w.audience))) {
      say("ok", label, `audience accepts ${w.audience}`);
    } else {
      say("fail", label, `audience does not accept ${w.audience}`);
      fix(`set ${ident.name}'s audience to: ${w.audience}`);
    }

    if (issuer === w.issuer) {
      say("ok", label, `issuer ${issuer}`);
    } else {
      say(
        "fail",
        label,
        `issuer is ${issuer || "empty"}, expected ${w.issuer}${w.kind === "vercel" ? " (the project's OIDC must be in team mode)" : ""}`
      );
      fix(`set ${ident.name}'s issuer and discovery URL to: ${w.issuer}`);
    }

    const claimValues = Object.values(claims).flatMap((v) =>
      String(v).split(",")
    );
    if (claimValues.some((c) => singletons(c.trim()).length > 0)) {
      say(
        "fail",
        label,
        "a bound claim has one item in braces, which Infisical reads as literal text"
      );
      fix(`drop the braces around single names in ${ident.name}'s claims`);
    } else if (Object.keys(claims).length === 0) {
      say(
        "warn",
        label,
        "no bound claims: subject and audience carry the whole check"
      );
    }

    if (ident.universalAuth === true) {
      say(
        "fail",
        label,
        "Universal Auth is still attached: OIDC must be the only way in"
      );
      fix(`remove Universal Auth from ${ident.name}`);
    }

    for (const which of ["main", "prod"]) {
      const members = f.members?.[which];
      if (!members) {
        continue;
      }
      const slug = which === "prod" ? f.prodSlug : f.slug;
      const role = members.find((m) => m.id === ident.id)?.roles ?? [];
      if (w.project === which) {
        if (role.length === 0) {
          say("fail", label, `no role on ${slug}: its builds cannot read`);
          fix(`add ${ident.name} to ${slug} as Viewer`);
        } else if (role.every((r) => r === "viewer")) {
          say("ok", label, `Viewer on ${slug}`);
        } else {
          say(
            "warn",
            label,
            `role ${role.join(",")} on ${slug}: Viewer is all it needs`
          );
        }
      } else if (role.length > 0) {
        say(
          "fail",
          label,
          `has ${role.join(",")} on ${slug}, which it must never read`
        );
        fix(`remove ${ident.name} from ${slug}`);
      }
    }
    if (projectId[w.project] && !f.members?.[w.project]) {
      say(
        "warn",
        label,
        "project memberships not readable; check the roles in the dashboard"
      );
    }
  }
  for (const [status, label, detail] of lines) {
    process.stdout.write(`${status}\t${label}\t${detail}\n`);
  }
}

const [mode, ...args] = process.argv.slice(2);
if (mode === "check") {
  check(args[0]);
} else if (mode === "match") {
  process.exit(matches(args[0], args[1]) ? 0 : 1);
} else {
  process.stderr.write(
    "usage: oidc.mjs check FACTS.json | match PATTERN SUBJECT\n"
  );
  process.exit(2);
}
