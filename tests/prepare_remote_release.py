"""Prepare a remote OTA release from immutable Git objects; never execute the candidate."""
import hashlib
import os
import re
import subprocess
import sys
import time
from pathlib import Path

from validate_ota_manifest import (
    check_payload, check_progression, parse_manifest, require,
)

from ota_transitions import read_signed, next_set, set_digest, write_unsigned

PUBLIC_KEY_SHA256 = "536aa1a565affa090a0df1483f1051363bf9c3dcbdecbac517f82bb1dc29eaa9"
REPO = "https://github.com/cleitonguedes88-wq/kindle-smart-display.git"
NAMES = ("ksd-main.lua", "ksd-manifest.txt", "ksd-manifest.sig")


def run(*args):
    return subprocess.check_output(args)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def main():
    base = os.environ["GITHUB_SHA"]
    candidate = os.environ["CANDIDATE_SHA"]
    expected = os.environ["PAYLOAD_SHA256"]
    version = os.environ["RELEASE_VERSION"]
    require(os.environ["GITHUB_REF"] == "refs/heads/main", "only main")
    require(os.environ["GITHUB_REPOSITORY"] == "cleitonguedes88-wq/kindle-smart-display", "repository")
    require(re.fullmatch(r"[0-9a-f]{40}", base) is not None, "base commit")
    require(re.fullmatch(r"[0-9a-f]{40}", candidate) is not None, "candidate commit")
    require(re.fullmatch(r"[0-9a-f]{64}", expected) is not None, "payload digest")
    require(re.fullmatch(r"(0|[1-9][0-9]{0,6})\.(0|[1-9][0-9]{0,6})\.(0|[1-9][0-9]{0,6})", version) is not None, "version")
    require(run("git", "rev-parse", "HEAD").decode().strip() == base, "trusted checkout")
    require(run("git", "remote", "get-url", "origin").decode().strip() == REPO, "remote")
    require(run("git", "ls-remote", "origin", "refs/heads/main").decode().split()[0] == base, "main changed; prepare again")

    der = run("openssl", "pkey", "-pubin", "-in", "ksd_public.pem", "-outform", "DER")
    require(digest(der) == PUBLIC_KEY_SHA256, "public key fingerprint")
    subprocess.run(["openssl", "dgst", "-sha256", "-verify", "ksd_public.pem",
                    "-signature", NAMES[2], NAMES[1]], check=True)
    now = int(time.time())
    baseline_raw = Path(NAMES[1]).read_bytes()
    baseline = parse_manifest(baseline_raw, NAMES[1], now, check_expiry=False)
    check_payload(baseline, Path(NAMES[0]).read_bytes())

    subprocess.run(["git", "fetch", "--no-tags", "origin", candidate], check=True)
    require(run("git", "rev-parse", candidate + "^{commit}").decode().strip() == candidate, "candidate identity")
    subprocess.run(["git", "merge-base", "--is-ancestor", base, candidate], check=True)
    require(run("git", "diff", "--no-renames", "--name-only", "-z", base, candidate) == b"ksd-main.lua\0",
            "candidate must change only ksd-main.lua")
    mode = run("git", "ls-tree", candidate, "--", NAMES[0]).split()[0]
    require(mode == b"100644", "candidate must be a regular non-executable file")
    size = int(run("git", "cat-file", "-s", candidate + ":" + NAMES[0]))
    require(0 < size <= 1024 * 1024, "payload limit")
    payload = run("git", "show", candidate + ":" + NAMES[0])
    require(len(payload) == size and digest(payload) == expected, "candidate digest")
    require(tuple(map(int, version.split("."))) > tuple(map(int, baseline["version"].split("."))),
            "version must advance")
    source = payload.decode("utf-8")
    require(re.search(r"\bV" + re.escape(version) + r"(?![\d.])", source.splitlines()[0]) is not None,
            "header version")
    require('text("V' + version + '",' in source, "display version")
    expires = int(os.environ["RELEASE_EXPIRES"]) if os.environ.get("RELEASE_EXPIRES") else now + 30 * 86400
    manifest = ("\n".join([
        "KSD-OTA-RELEASE-V1",
        "project=kindle-smart-display",
        "channel=stable",
        "sequence=" + str(baseline["sequence"] + 1),
        "version=" + version,
        "expires=" + str(expires),
        "size=" + str(size),
        "sha256=" + expected,
        "base_sha256=" + baseline["sha256"],
        "payload=ksd-main.lua",
    ]) + "\n").encode("ascii")
    fields = check_progression(manifest, baseline_raw, now)
    check_payload(fields, payload)
    manifest_hash = digest(manifest)
    approved = os.environ.get("APPROVED_MANIFEST_SHA256")
    if approved:
        require(manifest_hash == approved, "approved manifest changed")
    prior = read_signed(Path("."), baseline_raw, Path("ksd_public.pem"))
    transitions = next_set(baseline_raw, prior, manifest)
    transition_hash = set_digest(transitions)
    approved_transitions = os.environ.get("APPROVED_TRANSITION_SHA256")
    if approved:
        require(approved_transitions == transition_hash, "approved transition set changed")
    output = Path(os.environ["RUNNER_TEMP"]) / "ksd-package"
    output.mkdir(mode=0o700, exist_ok=False)
    (output / NAMES[0]).write_bytes(payload)
    (output / NAMES[1]).write_bytes(manifest)
    write_unsigned(output, transitions)
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as file:
        file.write(f"expires={expires}\nmanifest_sha256={manifest_hash}\nsequence={fields['sequence']}\ntransition_sha256={transition_hash}\n")
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as file:
        file.write(f"### KSD release preview\n\nVersion: {version}\n\nSequence: {fields['sequence']}\n\n"
                   f"Base: {base}\n\nCandidate: {candidate}\n\nPayload SHA-256: {expected}\n\n"
                   f"Manifest SHA-256: {manifest_hash}\n\nExpiry (UTC epoch): {expires}\n"
                   f"Transition set SHA-256: {transition_hash}\n"
                   + "".join(f"- Compatible base SHA-256: {b}\n" for b in transitions))
    print("OK: immutable candidate, baseline, manifest and payload validated")


if __name__ == "__main__":
    main()
