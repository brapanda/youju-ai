"""Manage only the temporary Youju test UPnP port mappings.

No credentials are read or written. Mappings point to this host's LAN address
and only cover the test handoff download (8123), test API (5011), and the
test-only HTTPS media server (5443) required by the contract's ``https://``
photo URL pattern.
"""
from __future__ import annotations

import argparse
import sys

import miniupnpc

MAPPINGS = [
    (8123, 8123, "youju-ai-test-handoff"),
    (5011, 5011, "youju-ai-test-api"),
    (5443, 5443, "youju-ai-test-media-https"),
]
PROTOCOL = "TCP"


def connect() -> miniupnpc.UPnP:
    upnp = miniupnpc.UPnP()
    upnp.discoverdelay = 2000
    devices = upnp.discover()
    if devices <= 0:
        raise RuntimeError("no UPnP gateway discovered")
    upnp.selectigd()
    return upnp


def succeeded(result: object) -> bool:
    """miniupnpc returns True on success in this build, not 0."""
    return result is True or result == 0


def describe(external: int, mapping: tuple | None) -> str:
    if mapping is None:
        return f"port={external} state=absent"
    internal_addr, internal_port, desc, enabled, lease = mapping[:5]
    return (
        f"port={external} state=present internal={internal_addr}:{internal_port} "
        f"description={desc!r} enabled={enabled} lease={lease}"
    )


def main() -> int:
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--add", action="store_true")
    group.add_argument("--delete", action="store_true")
    group.add_argument("--status", action="store_true")
    args = parser.parse_args()

    upnp = connect()
    external_ip = upnp.externalipaddress()
    internal_ip = upnp.lanaddr
    print(f"gateway_external_ip={external_ip}")
    print(f"server_lan_ip={internal_ip}")

    ok = True
    for external, internal, description in MAPPINGS:
        existing = upnp.getspecificportmapping(external, PROTOCOL)
        if args.status:
            print(describe(external, existing))
            continue

        if args.add:
            if existing is None:
                result = upnp.addportmapping(
                    external, PROTOCOL, internal_ip, internal, description, "0"
                )
                if not succeeded(result):
                    print(f"port={external} add_failed code={result}")
                    ok = False
                    continue
            elif existing[0] != internal_ip or existing[1] != internal:
                print(f"port={external} conflict={existing[:3]}")
                ok = False
                continue
            current = upnp.getspecificportmapping(external, PROTOCOL)
            print(describe(external, current))
        else:
            if existing is None:
                print(describe(external, None))
                continue
            if existing[:3] != (internal_ip, internal, description):
                print(f"port={external} unrelated mapping; leaving it in place")
                ok = False
                continue
            result = upnp.deleteportmapping(external, PROTOCOL)
            if not succeeded(result):
                print(f"port={external} delete_failed code={result}")
                ok = False
                continue
            print(describe(external, None))

    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
