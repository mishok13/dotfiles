#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.14"
# dependencies = []
# ///

import argparse
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Literal

REMOTE = "origin"


@dataclass(frozen=True)
class Worktree:
    path: Path
    branch: str | None
    locked: bool
    main: bool


@dataclass(frozen=True)
class Verdict:
    branch: str
    action: Literal["remove", "keep"]
    reason: str
    worktree: Worktree | None


def git(*args: str, cwd: Path | None = None, stdin: str | None = None) -> str:
    return subprocess.run(
        ["git", *args], cwd=cwd, input=stdin, capture_output=True, text=True, check=True
    ).stdout


def git_ok(*args: str) -> bool:
    return (
        subprocess.run(["git", *args], check=False, capture_output=True).returncode == 0
    )


def default_branch() -> str:
    for line in git("ls-remote", "--symref", REMOTE, "HEAD").splitlines():
        if line.startswith("ref: refs/heads/"):
            return line.removeprefix("ref: refs/heads/").split("\t")[0]
    sys.exit(f"cannot determine default branch of {REMOTE}")


def parse_worktrees(porcelain: str) -> list[Worktree]:
    blocks = [block.splitlines() for block in porcelain.strip().split("\n\n")]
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


def patch_ids(patch: str) -> set[str]:
    output = git("patch-id", "--stable", stdin=patch)
    return {line.split()[0] for line in output.splitlines()}


def merged_reason(*, branch: str, target: str) -> str | None:
    if git_ok("merge-base", "--is-ancestor", branch, target):
        return "already part of default branch"
    merge = subprocess.run(
        ["git", "merge-tree", "--write-tree", target, branch],
        check=False,
        capture_output=True,
        text=True,
    )
    if (
        merge.returncode == 0
        and merge.stdout.split()[0] == git("rev-parse", f"{target}^{{tree}}").strip()
    ):
        return "merging it would change nothing"
    cherry = git("cherry", target, branch).splitlines()
    if cherry and all(line.startswith("-") for line in cherry):
        return "every commit has an identical copy on default branch"
    base = git("merge-base", target, branch).strip()
    squashed = patch_ids(git("diff", "--binary", base, branch))
    if squashed and squashed <= patch_ids(
        git("log", "-p", "--binary", f"{base}..{target}")
    ):
        return "whole branch matches a single commit on default branch"
    return None


def judge(*, branch: str, target: str, worktree: Worktree | None) -> Verdict:
    if git("rev-parse", branch) == git("rev-parse", target):
        return Verdict(
            branch=branch, action="keep", reason="no work yet", worktree=worktree
        )
    reason = merged_reason(branch=branch, target=target)
    if reason is None:
        return Verdict(
            branch=branch, action="keep", reason="not merged", worktree=worktree
        )
    if worktree is None:
        return Verdict(branch=branch, action="remove", reason=reason, worktree=None)
    if worktree.main:
        return Verdict(
            branch=branch,
            action="keep",
            reason="checked out in main worktree",
            worktree=worktree,
        )
    if worktree.locked:
        return Verdict(
            branch=branch, action="keep", reason="worktree is locked", worktree=worktree
        )
    if git("status", "--porcelain", cwd=worktree.path).strip():
        return Verdict(
            branch=branch,
            action="keep",
            reason="worktree has uncommitted files",
            worktree=worktree,
        )
    return Verdict(branch=branch, action="remove", reason=reason, worktree=worktree)


def describe(verdict: Verdict) -> str:
    location = f" [{verdict.worktree.path}]" if verdict.worktree else ""
    return f"  {verdict.branch}{location}: {verdict.reason}"


def confirm() -> bool:
    try:
        return input("Remove these? [y/N] ").strip().lower() == "y"
    except EOFError:
        return False


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Remove merged branches and their worktrees"
    )
    parser.add_argument(
        "--yes", action="store_true", help="do not ask for confirmation"
    )
    args = parser.parse_args()

    git("fetch", "--prune", REMOTE)
    git("worktree", "prune")
    default = default_branch()
    target = f"refs/remotes/{REMOTE}/{default}"
    top = Path(git("rev-parse", "--show-toplevel").strip())
    worktrees = parse_worktrees(git("worktree", "list", "--porcelain"))
    by_branch = {wt.branch: wt for wt in worktrees if wt.branch}
    current = next((wt.branch for wt in worktrees if wt.path == top), None)
    branches = git("for-each-ref", "--format=%(refname:short)", "refs/heads/").split()

    verdicts = [
        judge(branch=branch, target=target, worktree=by_branch.get(branch))
        for branch in branches
        if branch not in (default, current)
    ]
    removals = [v for v in verdicts if v.action == "remove"]
    kept = [v for v in verdicts if v.action == "keep"]

    if kept:
        print("Keeping:")
        print("\n".join(describe(v) for v in kept))
    if not removals:
        print("Nothing to remove")
        return
    print("Removing:")
    print("\n".join(describe(v) for v in removals))
    if not (args.yes or confirm()):
        return
    for verdict in removals:
        if verdict.worktree:
            git("worktree", "remove", str(verdict.worktree.path))
        git("branch", "-D", verdict.branch)
        print(f"removed {verdict.branch}")


if __name__ == "__main__":
    main()
