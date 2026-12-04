"""Turn user input (domain, IP, CIDR, URL, host:port) into validated targets."""

from __future__ import annotations

import ipaddress
import re
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlsplit

HOST_RE = re.compile(r"^(?=.{1,253}$)([a-z0-9_]([a-z0-9_-]{0,61}[a-z0-9_])?\.)+[a-z]{2,63}$")
MAX_CIDR_HOSTS = 1024


@dataclass(frozen=True)
class Target:
    kind: str   # "domain" or "ip"
    value: str
    port: int | None = None   # set when the input named one, e.g. 10.0.0.5:8080


def is_ip(value: str) -> bool:
    try:
        ipaddress.ip_address(value)
        return True
    except ValueError:
        return False


def is_hostname(value: str) -> bool:
    return bool(HOST_RE.match(value)) and not is_ip(value)


def hostname_of(target: str) -> str:
    """Bare lowercase host from a host, host:port or URL. Empty string if none."""
    target = target.strip().lower()
    if is_ip(target):
        return target
    if "://" not in target:
        target = "//" + target
    try:
        host = urlsplit(target).hostname or ""
    except ValueError:
        return ""
    return host.rstrip(".")


def parse_target(raw: str) -> list[Target]:
    """Parse one line of input. A CIDR expands to its host addresses."""
    text = raw.strip().lower()
    if not text:
        return []
    if "/" in text and "://" not in text:
        try:
            net = ipaddress.ip_network(text, strict=False)
        except ValueError:
            pass
        else:
            if net.num_addresses > MAX_CIDR_HOSTS:
                raise ValueError(f"{raw}: network too large (max {MAX_CIDR_HOSTS} addresses)")
            hosts = list(net.hosts()) or [net.network_address]
            return [Target("ip", str(h)) for h in hosts]
    host = hostname_of(text)
    port = None
    if not is_ip(text):
        try:
            port = urlsplit(text if "://" in text else "//" + text).port
        except ValueError:
            raise ValueError(f"{raw.strip()}: invalid port") from None
    if is_ip(host):
        return [Target("ip", host, port)]
    if is_hostname(host):
        return [Target("domain", host, port)]
    raise ValueError(f"{raw.strip()}: not a domain, IP address or CIDR")


def read_lines(path: Path) -> list[str]:
    """Non-empty, non-comment lines of a file; empty list if it does not exist."""
    if not path.exists():
        return []
    out = []
    for raw in path.read_text(errors="replace").splitlines():
        line = raw.strip()
        if line and not line.startswith("#"):
            out.append(line)
    return out


def load_targets(values: list[str], list_file: str | None) -> list[Target]:
    raw = list(values)
    if list_file:
        raw += read_lines(Path(list_file))
    seen: dict[Target, None] = {}
    for item in raw:
        for t in parse_target(item):
            seen.setdefault(t)
    return list(seen)
