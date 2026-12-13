#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///

import argparse
import json
import sys
from typing import Any, TypedDict


class Labels(TypedDict):
    node: str


class TargetGroup(TypedDict):
    targets: list[str]
    labels: Labels


def parse_node(
    *, info: dict[str, Any], tags: frozenset[str], port: int
) -> TargetGroup | None:
    if not tags & set(info.get("Tags") or ()):
        return None

    hostname = info.get("HostName")
    if not hostname:
        print(f"Error: Node {info.get('ID')} missing HostName", file=sys.stderr)
        return None

    return {"targets": [f"{hostname}:{port}"], "labels": {"node": hostname}}


def parse_tailscale_status(
    *, data: dict[str, Any], tags: frozenset[str], port: int
) -> list[TargetGroup]:
    nodes = [*data.get("Peer", {}).values(), data.get("Self", {})]
    return [
        group
        for info in nodes
        if (group := parse_node(info=info, tags=tags, port=port))
    ]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--tag", action="append", required=True)
    args = parser.parse_args()
    targets = parse_tailscale_status(
        data=json.load(sys.stdin), tags=frozenset(args.tag), port=args.port
    )
    json.dump(targets, sys.stdout)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
