#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.15"
# dependencies = []
# ///

import argparse
import sys
from dataclasses import dataclass
from pathlib import Path
from subprocess import PIPE, run
from typing import Literal

REMOTE = "origin"


@dataclass(frozen=True)
class Worktree:
    path: Path
    branch: str | None
    locked: bool
    main: bool


@dataclass(frozen=True)
class Decision:
    branch: str
    action: Literal["remove", "keep"]
    reason: str
    worktree: Worktree | None

    def __str__(self) -> str:
        location = f" [{self.worktree.path}]" if self.worktree else ""
        return f"  {self.branch}{location}: {self.reason}"


def default_branch() -> str:
    remote = run(
        ["git", "ls-remote", "--symref", REMOTE, "HEAD"],
        stdout=PIPE,
        text=True,
        check=True,
    )
    for line in remote.stdout.splitlines():
        if line.startswith("ref: refs/heads/"):
            return line.removeprefix("ref: refs/heads/").split("\t")[0]
    sys.exit(f"cannot determine default branch of {REMOTE}")


def parse_worktrees(porcelain: str) -> list[Worktree]:
    blocks = (block.splitlines() for block in porcelain.strip().split("\n\n"))
    return [
        Worktree(
            path=Path(block[0].removeprefix("worktree ")),
            branch=next(
                (
                    line.removeprefix("branch refs/heads/")
                    for line in block
                    if line.startswith("branch refs/heads/")
                ),
                None,
            ),
            locked=any(line.startswith("locked") for line in block),
            main=index == 0,
        )
        for index, block in enumerate(blocks)
    ]


def patch_ids(*args: str) -> set[str]:
    patch = run(["git", *args], stdout=PIPE, check=True).stdout
    ids = run(["git", "patch-id"], input=patch, stdout=PIPE, check=True).stdout
    return {line.split()[0] for line in ids.decode().splitlines()}


def merged_reason(*, branch: str, target: str) -> str | None:
    ancestor = run(["git", "merge-base", "--is-ancestor", branch, target], check=False)
    if ancestor.returncode == 0:
        return "already part of default branch"
    merge = run(
        ["git", "merge-tree", target, branch], stdout=PIPE, text=True, check=False
    )
    tree = run(
        ["git", "rev-parse", f"{target}^{{tree}}"], stdout=PIPE, text=True, check=True
    )
    if merge.returncode == 0 and merge.stdout.split()[0] == tree.stdout.strip():
        return "merging it would change nothing"
    cherry = run(
        ["git", "cherry", target, branch], stdout=PIPE, text=True, check=True
    ).stdout.splitlines()
    if cherry and all(line.startswith("-") for line in cherry):
        return "every commit has an identical copy on default branch"
    base = run(
        ["git", "merge-base", target, branch], stdout=PIPE, text=True, check=True
    ).stdout.strip()
    squashed = patch_ids("diff", "--binary", base, branch)
    if squashed and squashed <= patch_ids("log", "-p", "--binary", f"{base}..{target}"):
        return "whole branch matches a single commit on default branch"
    return None


def decide(*, branch: str, target: str, worktree: Worktree | None) -> Decision:
    tips = run(
        ["git", "rev-parse", branch, target], stdout=PIPE, text=True, check=True
    ).stdout.split()
    if tips[0] == tips[1]:
        return Decision(
            branch=branch, action="keep", reason="no work yet", worktree=worktree
        )
    reason = merged_reason(branch=branch, target=target)
    if reason is None:
        return Decision(
            branch=branch, action="keep", reason="not merged", worktree=worktree
        )
    if worktree is None:
        return Decision(branch=branch, action="remove", reason=reason, worktree=None)
    if worktree.main:
        return Decision(
            branch=branch,
            action="keep",
            reason="checked out in main worktree",
            worktree=worktree,
        )
    if worktree.locked:
        return Decision(
            branch=branch, action="keep", reason="worktree is locked", worktree=worktree
        )
    status = run(
        ["git", "-C", str(worktree.path), "status", "--porcelain"],
        stdout=PIPE,
        text=True,
        check=True,
    )
    if status.stdout:
        return Decision(
            branch=branch,
            action="keep",
            reason="worktree has uncommitted files",
            worktree=worktree,
        )
    return Decision(branch=branch, action="remove", reason=reason, worktree=worktree)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Remove merged branches and their worktrees"
    )
    parser.add_argument(
        "--yes", action="store_true", help="do not ask for confirmation"
    )
    args = parser.parse_args()

    run(["git", "fetch", REMOTE], check=True)
    run(["git", "worktree", "prune"], check=True)
    default = default_branch()
    target = f"refs/remotes/{REMOTE}/{default}"
    top = Path(
        run(
            ["git", "rev-parse", "--show-toplevel"], stdout=PIPE, text=True, check=True
        ).stdout.strip()
    )
    worktrees = parse_worktrees(
        run(
            ["git", "worktree", "list", "--porcelain"],
            stdout=PIPE,
            text=True,
            check=True,
        ).stdout
    )
    by_branch = {wt.branch: wt for wt in worktrees if wt.branch}
    current = next((wt.branch for wt in worktrees if wt.path == top), None)
    branches = run(
        ["git", "branch", "--format=%(refname:short)"],
        stdout=PIPE,
        text=True,
        check=True,
    ).stdout.split()

    decisions = [
        decide(branch=branch, target=target, worktree=by_branch.get(branch))
        for branch in branches
        if branch not in (default, current)
    ]
    removals = [v for v in decisions if v.action == "remove"]
    kept = [v for v in decisions if v.action == "keep"]

    if kept:
        print("Keeping:")
        print("\n".join(map(str, kept)))
    if not removals:
        print("Nothing to remove")
        return
    print("Removing:")
    print("\n".join(map(str, removals)))
    if not (args.yes or input("Remove these? [y/N] ").strip().lower() == "y"):
        return
    for decision in removals:
        if decision.worktree:
            run(["git", "worktree", "remove", str(decision.worktree.path)], check=True)
        run(["git", "branch", "-D", decision.branch], check=True)


if __name__ == "__main__":
    main()
