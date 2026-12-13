#!/usr/bin/env -S uv run
# /// script
# requires-python = ">=3.15"
# dependencies = []
# ///

import json
import sys
from typing import NotRequired, TypedDict


class Node(TypedDict):
    ID: NotRequired[str]
    HostName: NotRequired[str]
    Tags: NotRequired[list[str]]


class TailscaleStatus(TypedDict):
    Self: NotRequired[Node]
    Peer: NotRequired[dict[str, Node]]


class Labels(TypedDict):
    node: str


class Target(TypedDict):
    targets: list[str]
    labels: Labels


def parse_node(info: Node) -> Target | None:
    if not {"tag:homelab", "tag:server"} & set(info.get("Tags", [])):
        return None

    hostname = info.get("HostName")
    if not hostname:
        print(f"Error: Node {info.get('ID')} missing HostName", file=sys.stderr)
        return None

    return {"targets": [f"{hostname}:9100"], "labels": {"node": hostname}}


def parse_tailscale_status(data: TailscaleStatus) -> list[Target]:
    nodes = [*data.get("Peer", {}).values(), data.get("Self", {})]
    return [target for node in nodes if (target := parse_node(node)) is not None]


def main() -> None:
    tailscale_status: TailscaleStatus = json.loads(sys.stdin.read())
    json.dump(parse_tailscale_status(tailscale_status), sys.stdout)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
