"""Print a read-only snapshot. No row grants permission to remove anything."""
import json
import os
import re
import subprocess
import sys
from datetime import datetime, timezone

REPO = "renaissanceabc/montessori-keyboard"
OWNER = "owner and activity unverified; separate authorization required"
ERRORS = (AttributeError, OSError, ValueError, TypeError, KeyError, IndexError, subprocess.SubprocessError)


def require(condition):
    if not condition:
        raise ValueError("incomplete or inconsistent evidence")


def sha(value):
    require(isinstance(value, str) and re.fullmatch("[0-9a-f]{40}", value))
    return value


def run(*args):
    return subprocess.check_output(args, env={**os.environ, "GH_REPO": REPO},
                                   stderr=subprocess.PIPE, timeout=90).decode()


def git(*args):
    return run("git", "--no-optional-locks", "--no-lazy-fetch", "-c",
               "core.fsmonitor=false", *args)


def api(path):
    return json.loads(run("gh", "api", "--hostname", "github.com", f"repos/{REPO}{path}"))


def pages(get, path, key):
    # Request the empty terminal page even for exact multiples of 100.
    rows = {}
    separator = "&" if "?" in path else "?"
    for page in range(1, 10001):
        batch = get(f"{path}{separator}per_page=100&page={page}")
        require(isinstance(batch, list) and len(batch) <= 100)
        if not batch:
            return rows
        for item in batch:
            require(item[key] and item[key] not in rows)
            rows[item[key]] = item
    raise ValueError("pagination incomplete")


def snapshot(get):
    repo = get("")
    require(repo["full_name"] == REPO)
    branches = pages(get, "/branches", "name")
    require(repo["default_branch"] in branches)
    tips = {}
    for name, branch in branches.items():
        require(isinstance(name, str) and isinstance(branch["protected"], bool))
        tips[name] = (sha(branch["commit"]["sha"]), branch["protected"])
    pulls = pages(get, "/pulls?state=all&sort=created&direction=asc", "number")
    evidence = []
    for number, pr in pulls.items():
        head, base = pr["head"], pr["base"]
        require(type(number) is int and number > 0)
        require(base["repo"]["full_name"] == REPO)
        require(all(isinstance(ref, str) and ref for ref in (head["ref"], base["ref"])))
        require(pr["state"] in ("open", "closed"))
        if pr["merged_at"] is not None:
            require(pr["state"] == "closed" and isinstance(pr["merged_at"], str))
            datetime.fromisoformat(pr["merged_at"].replace("Z", "+00:00"))
        evidence.append(dict(number=number, head=head["ref"], sha=sha(head["sha"]),
                             source=head["repo"]["full_name"] if head["repo"] else None,
                             base=base["ref"], state=pr["state"], merged=pr["merged_at"],
                             merge=pr["merge_commit_sha"]))
    return repo["default_branch"], tips, evidence


def verify_merge(get, pr, tips, holds):
    if pr["base"] not in tips:
        holds.append("base missing")
        return "unknown"
    merge = sha(pr["merge"])
    base = tips[pr["base"]][0]
    commit = get(f"/commits/{merge}")
    require(commit["sha"] == merge)
    parents = [sha(p["sha"]) for p in commit["parents"]]
    if len(parents) != 2 or parents[1] != pr["sha"]:
        holds.append("ambiguous squash, rebase or merge parents")
        return "unknown"
    comparison = get(f"/compare/{merge}...{base}?per_page=1")
    if (comparison["base_commit"]["sha"] != merge or
            comparison["merge_base_commit"]["sha"] != merge or
            comparison["status"] not in ("ahead", "identical")):
        holds.append("merge not verified on current base")
        return "unknown"
    return "merged"


def remote(get=api):
    default, tips, pulls = snapshot(get)
    rows = {}
    for name, (tip, protected) in tips.items():
        holds = [OWNER]
        matches = [p for p in pulls if p["head"] == name]
        rows[name] = row = dict(sha=tip, pulls=matches, holds=holds)
        if name in ("main", "develop", "master", "staging", "production", default):
            holds.append("shared or default branch")
        if protected:
            holds.append("protected")
        if any(p["base"] == name and p["state"] == "open" for p in pulls):
            holds.append("base of open PR")
        if any(p["base"] not in ("main", "develop", default) for p in matches):
            holds.append("possible stacked PR")
        if any(p["source"] != REPO for p in matches):
            holds.append("fork or unknown source")
        if any(p["state"] == "open" for p in matches):
            holds.append("open PR")
        if not matches:
            state = "absent"
            holds.append("no recorded PR")
        elif all(p["source"] != REPO for p in matches):
            state = "unknown"
        elif len(matches) != 1 or matches[0]["sha"] != tip:
            state = "moved/reused"
            holds.append("multiple PRs or current SHA differs")
        elif matches[0]["state"] == "open":
            state = "open"
        elif matches[0]["merged"] is None:
            state = "closed-unmerged"
            holds.append("closed without merge")
        else:
            row["base_sha"] = tips.get(matches[0]["base"], (None,))[0]
            state = verify_merge(get, matches[0], tips, holds)
        row["state"] = state
    require(snapshot(get) == (default, tips, pulls))
    return rows


def local(remotes):
    branches = {}
    shallow = git("rev-parse", "--is-shallow-repository").strip() != "false"
    fields = "%(refname)%09%(objectname)%09%(upstream)%09%(upstream:remotename)%09%(upstream:remoteref)"
    for line in git("for-each-ref", "--format=" + fields, "refs/heads").splitlines():
        ref, tip, upstream, origin, target = line.split("\t")
        holds = [OWNER]
        branches[ref] = row = dict(sha=sha(tip), upstream=upstream or None, holds=holds)
        if ref in ("refs/heads/develop", "refs/heads/main"):
            holds.append("shared branch")
        if not upstream:
            holds.append("no upstream; possibly unpushed")
            continue
        try:
            require(not shallow)
            tracked = sha(git("rev-parse", "--verify", upstream).strip())
            ahead, behind = map(int, git("rev-list", "--left-right", "--count",
                                         f"{tip}...{tracked}").split())
            row.update(tracked=tracked, ahead=ahead, behind=behind)
            if ahead:
                holds.append("unpushed commits relative to tracking ref")
            if behind:
                holds.append("behind tracking ref")
            live = remotes.get(target.removeprefix("refs/heads/"))
            if origin != "origin" or not live or live["sha"] != tracked:
                holds.append("stale or unverified tracking ref")
            else:
                holds.extend(live["holds"][1:])
        except ERRORS:
            holds.append("upstream or divergence unknown")
    return branches


def worktrees(branches):
    rows = []
    records = git("worktree", "list", "--porcelain", "-z")
    require(records.endswith("\0\0"))
    for record in records[:-2].split("\0\0"):
        data = {field.partition(" ")[0]: field.partition(" ")[2] for field in record.split("\0")}
        path, ref = data["worktree"], data.get("branch")
        holds = [OWNER, "linked checkout"]
        rows.append(dict(path=path, branch=ref, sha=data.get("HEAD"), holds=holds))
        if ref in branches:
            branches[ref]["holds"].append("checked out")
        if not ref:
            holds.append("detached or bare")
        elif ref not in branches or branches[ref]["sha"] != data.get("HEAD"):
            holds.append("branch missing or changed")
        for flag in ("locked", "prunable"):
            if flag in data:
                holds.append(flag)
        try:
            root = git("-C", path, "rev-parse", "--show-toplevel").removesuffix("\n")
            require(os.path.samefile(root, path))
            if git("-C", path, "status", "--porcelain=v1", "-z", "--ignored",
                   "--untracked-files=normal", "--ignore-submodules=none"):
                holds.append("tracked changes, untracked or ignored files")
        except ERRORS:
            holds.append("checkout status unknown")
    return rows


def origin_report():
    url = git("remote", "get-url", "origin").strip().removesuffix(".git")
    require(url in (f"https://github.com/{REPO}", f"git@github.com:{REPO}",
                    f"ssh://git@github.com/{REPO}"))
    return remote()


def inventory():
    report = dict(started=datetime.now(timezone.utc).isoformat(), decision="hold", errors=[])
    for section, collect in [("remote", origin_report), ("local", lambda: local(report.get("remote", {}))),
                             ("worktrees", lambda: worktrees(report.get("local", {})))]:
        try:
            report[section] = collect()
        except ERRORS:
            report["errors"].append(f"{section} unknown: failed, incomplete or changed during read")
    return report


if __name__ == "__main__":
    result = inventory()
    print(json.dumps(result, indent=2))
    sys.exit(bool(result["errors"]))
