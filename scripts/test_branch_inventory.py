import unittest
from unittest.mock import patch

import branch_inventory as inv

HEAD, MERGE, BASE = "a" * 40, "b" * 40, "c" * 40


class InventoryTests(unittest.TestCase):
    def setUp(self):
        repo = {"full_name": inv.REPO}
        self.pr = dict(number=1, state="closed", merged_at="2026-01-01T00:00:00Z",
                       merge_commit_sha=MERGE, head=dict(ref="topic", sha=HEAD, repo=repo),
                       base=dict(ref="develop", repo=repo))
        self.pulls = [self.pr]
        self.parents = [dict(sha=BASE), dict(sha=HEAD)]
        self.status = "ahead"

    def get(self, path):
        if not path:
            return dict(full_name=inv.REPO, default_branch="develop")
        if path.endswith("page=2"):
            return []
        if path.startswith("/branches?"):
            return [dict(name="topic", protected=False, commit=dict(sha=HEAD)),
                    dict(name="develop", protected=True, commit=dict(sha=BASE))]
        if path.startswith("/pulls?state=all"):
            return self.pulls
        if path == f"/commits/{MERGE}":
            return dict(sha=MERGE, parents=self.parents)
        if path == f"/compare/{MERGE}...{BASE}?per_page=1":
            return dict(status=self.status, base_commit=dict(sha=MERGE),
                        merge_base_commit=dict(sha=MERGE))
        self.fail(path)

    def topic(self):
        row = inv.remote(self.get)["topic"]
        self.assertIn(inv.OWNER, row["holds"])
        return row["state"]

    def test_exact_merge_requires_parents_and_current_base(self):
        self.assertEqual(self.topic(), "merged")
        self.status = "diverged"
        self.assertEqual(self.topic(), "unknown")
        self.parents.pop()
        self.status = "ahead"
        self.assertEqual(self.topic(), "unknown")
        self.pr["head"]["sha"] = "a" * 39 + "b"
        self.assertEqual(self.topic(), "moved/reused")
        self.pr["head"]["sha"] = "a" * 7
        with self.assertRaises(ValueError):
            self.topic()

    def test_open_closed_absent_fork_and_reuse(self):
        self.pr.update(state="open", merged_at=None)
        self.assertEqual(self.topic(), "open")
        holds = inv.remote(self.get)["develop"]["holds"]
        self.assertIn("protected", holds)
        self.assertIn("base of open PR", holds)
        self.pr["state"] = "closed"
        self.assertEqual(self.topic(), "closed-unmerged")
        self.pr["head"]["repo"] = dict(full_name="fork/example")
        self.assertEqual(self.topic(), "unknown")
        self.pr["head"]["repo"] = dict(full_name=inv.REPO)
        self.pulls.append(dict(self.pr, number=2))
        self.assertEqual(self.topic(), "moved/reused")
        self.pulls.clear()
        self.assertEqual(self.topic(), "absent")

    def test_pagination_and_duplicate_evidence(self):
        batches = iter([[dict(id=i) for i in range(1, 101)], [dict(id=101)], []])
        self.assertEqual(len(inv.pages(lambda _: next(batches), "/test", "id")), 101)
        for batch in (None, {}, [dict(id=1)]):
            with self.assertRaises(ValueError):
                inv.pages(lambda _: batch, "/test", "id")

    def test_moving_snapshot_and_failure(self):
        def moving(path):
            result = self.get(path)
            if path.startswith("/compare"):
                self.pr["head"]["sha"] = BASE
            return result
        with self.assertRaises(ValueError):
            inv.remote(moving)
        with patch.object(inv, "git", side_effect=OSError):
            report = inv.inventory()
        self.assertEqual(report["decision"], "hold")
        self.assertEqual(len(report["errors"]), 3)
        self.assertNotIn("remote", report)

    def test_local_divergence_and_stale_tracking(self):
        line = f"refs/heads/x\t{HEAD}\trefs/remotes/origin/x\torigin\trefs/heads/x\n"
        with patch.object(inv, "git", side_effect=["false", line, BASE, "1 2"]):
            row = inv.local({"x": dict(sha=HEAD)})["refs/heads/x"]
        self.assertEqual((row["ahead"], row["behind"]), (1, 2))
        self.assertIn("stale or unverified tracking ref", row["holds"])
        self.assertTrue(any("unpushed" in reason for reason in row["holds"]))

    def test_locked_detached_dirty_and_inaccessible(self):
        record = f"worktree .\0HEAD {HEAD}\0detached\0locked reason\0\0"
        for status in ("!! ignored\0", "?? new\0", " M tracked\0", OSError()):
            with patch.object(inv, "git", side_effect=[record, ".\n", status]):
                holds = inv.worktrees({})[0]["holds"]
            self.assertIn("locked", holds)
            self.assertIn("detached or bare", holds)
            self.assertIn("ignored" if isinstance(status, str) else "unknown", holds[-1])

    def test_incomplete_page_discards_remote_evidence(self):
        def partial(path):
            if path.startswith("/pulls") and path.endswith("page=2"):
                raise OSError()
            return self.get(path)
        with self.assertRaises(OSError):
            inv.remote(partial)

    def test_missing_base_and_linked_branch(self):
        self.pr["base"]["ref"] = "other"
        row = inv.remote(self.get)["topic"]
        self.assertEqual(row["state"], "unknown")
        self.assertIn("possible stacked PR", row["holds"])
        branches = {"refs/heads/topic": dict(sha=HEAD, holds=[])}
        record = f"worktree .\0HEAD {HEAD}\0branch refs/heads/topic\0\0"
        with patch.object(inv, "git", side_effect=[record, ".\n", ""]):
            inv.worktrees(branches)
        self.assertIn("checked out", branches["refs/heads/topic"]["holds"])
