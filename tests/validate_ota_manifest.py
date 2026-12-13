"""CI-only OTA metadata checks; not the Kindle installer or a signing tool."""
import argparse
import hashlib
import re
import time
from pathlib import Path

MAX_INT = (1 << 53) - 1
COMMON = {"project", "channel", "sequence", "expires", "size", "sha256", "payload"}
PACKAGES = {
    "ksd-manifest.txt": ("KSD-OTA-RELEASE-V1", "stable", "ksd-main.lua", {"version", "base_sha256"}),
    "ota-4b-manifest.txt": ("KSD-OTA-TEST-V1", "test-only", "ota-4b-payload.txt", set()),
    "ota-4d-manifest.txt": ("KSD-OTA-INSTALL-TRIAL-V1", "install-trial", "ota-4d-main.lua", {"base_sha256"}),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def number(value, field):
    require(re.fullmatch(r"[1-9][0-9]{0,15}", value) is not None, f"{field}: integer")
    n = int(value)
    require(n <= MAX_INT, f"{field}: range")
    return n


def parse_manifest(raw, name, now, *, check_expiry=True):
    header, channel, payload, extra = PACKAGES[name]
    require(0 < len(raw) <= 4096, "manifest length")
    require(raw.endswith(b"\n") and b"\r" not in raw, "manifest line endings")
    try:
        lines = raw.decode("ascii").split("\n")[:-1]
    except UnicodeDecodeError as exc:
        raise ValueError("manifest ASCII") from exc
    require(lines[0] == header, "manifest header")
    fields = {}
    for line in lines[1:]:
        require(line.count("=") == 1, "malformed field")
        key, value = line.split("=")
        require(key in COMMON | extra, "unknown field")
        require(key not in fields, "duplicate field")
        require(value != "", "empty field")
        fields[key] = value
    require(set(fields) == COMMON | extra, "missing field")
    require(fields["project"] == "kindle-smart-display", "project")
    require(fields["channel"] == channel, "channel")
    require(fields["payload"] == payload, "payload name")
    for key in ("sequence", "expires", "size"):
        fields[key] = number(fields[key], key)
    for key in ("sha256", "base_sha256"):
        if key in fields:
            require(re.fullmatch(r"[0-9a-f]{64}", fields[key]) is not None, key)
    if "version" in fields:
        require(re.fullmatch(r"(0|[1-9][0-9]{0,8})(\.(0|[1-9][0-9]{0,8})){2}", fields["version"]) is not None, "version")
    if check_expiry:
        require(fields["expires"] > now, "expired")
    return fields


def check_payload(fields, content):
    require(len(content) == fields["size"], "payload size")
    require(hashlib.sha256(content).hexdigest() == fields["sha256"], "payload digest")


def check_progression(candidate_raw, baseline_raw, now):
    name = "ksd-manifest.txt"
    candidate = parse_manifest(candidate_raw, name, now)
    baseline = parse_manifest(baseline_raw, name, now, check_expiry=False)
    # An unchanged release is valid in infrastructure-only PRs. Any changed
    # manifest must advance the published sequence (including expiry renewals).
    if candidate_raw != baseline_raw:
        require(candidate["sequence"] > baseline["sequence"], "sequence must advance")
    # base_sha256 syntax is checked above. Its compatibility with an installed
    # payload is a device policy, deliberately NOT inferred from main.
    return candidate


def validate(root, baseline, now):
    for name, (_, channel, payload, _) in PACKAGES.items():
        raw = (root / name).read_bytes()
        # Historical test fixtures are not installable stable releases.
        fields = parse_manifest(raw, name, now, check_expiry=(channel == "stable"))
        check_payload(fields, (root / payload).read_bytes())
        if channel == "stable":
            check_progression(raw, baseline, now)
        print(f"OK - {name}: schema, size, digest")
    print("OK - stable expiry and progression against published baseline")
    print("NOTE - device base compatibility and rollback require separate verification")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--baseline", type=Path, required=True)
    args = parser.parse_args()
    try:
        validate(args.root, args.baseline.read_bytes(), int(time.time()))
    except (ValueError, OSError) as exc:
        parser.exit(1, f"Manifest validation failed: {exc}\n")


if __name__ == "__main__":
    main()
