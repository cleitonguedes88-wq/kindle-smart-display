"""Bounded per-base authorizations for the same signed stable release.

No private keys here. A transition is an ordinary stable manifest differing
ONLY in base_sha256. The canonical manifest stays backward-compatible.
"""
import hashlib
import re
import subprocess
import tempfile
from pathlib import Path

from validate_ota_manifest import parse_manifest, require

NAME = "ksd-manifest.txt"
DIRECTORY = "ksd-transitions"
MAX_BASES = 16
DIGEST = re.compile(r"[0-9a-f]{64}")


def metadata(raw):
    return parse_manifest(raw, NAME, 0, check_expiry=False)


def alternate(canonical, base):
    m = metadata(canonical)
    require(DIGEST.fullmatch(base) is not None, "transition base")
    require(base not in (m["base_sha256"], m["sha256"]), "redundant transition base")
    line = ("base_sha256=" + m["base_sha256"] + "\n").encode()
    require(canonical.count(line) == 1, "canonical base line")
    return canonical.replace(line, ("base_sha256=" + base + "\n").encode(), 1)


def verify(public, manifest, sig):
    require(len(sig) == 384, "transition signature size")
    with tempfile.TemporaryDirectory() as tmp:
        msg, signature = Path(tmp)/"manifest", Path(tmp)/"signature"
        msg.write_bytes(manifest)
        signature.write_bytes(sig)
        subprocess.run(["openssl", "dgst", "-sha256", "-verify", str(Path(public).resolve()),
                        "-signature", str(signature), str(msg)], check=True, capture_output=True)


def read_signed(root, canonical, public):
    """Validate every published transition; reject stray files and symlinks."""
    folder = Path(root)/DIRECTORY
    if not folder.exists() and not folder.is_symlink():
        return {}
    require(folder.is_dir() and not folder.is_symlink(), "invalid transition directory")
    entries = list(folder.iterdir())
    require(len(entries) <= MAX_BASES*2, "transition count")
    manifests, signatures = {}, {}
    for p in entries:
        require(p.is_file() and not p.is_symlink(), "invalid transition file")
        match = re.fullmatch(r"([0-9a-f]{64})\.(txt|sig)", p.name)
        require(match is not None, "invalid transition filename")
        base, ext = match.groups()
        require(0 < p.stat().st_size <= (2048 if ext == "txt" else 384), "transition file size")
        (manifests if ext == "txt" else signatures)[base] = p.read_bytes()
    require(manifests.keys() == signatures.keys(), "transition signature set")
    for base, raw in manifests.items():
        require(raw == alternate(canonical, base), "transition differs from canonical release")
        verify(public, raw, signatures[base])
    return manifests


def next_set(baseline, prior, candidate):
    """Only previously signed base authorizations, never arbitrary request input."""
    old, new = metadata(baseline), metadata(candidate)
    require(new["sequence"] == old["sequence"]+1 and new["base_sha256"] == old["sha256"],
            "transition progression")
    require(new["sha256"] != old["sha256"], "transition payload must change")
    bases = set(prior) | {old["base_sha256"]}
    bases -= {new["base_sha256"], new["sha256"]}
    # Refuse silently dropping compatible bases; review/pruning must be explicit.
    require(len(bases) <= MAX_BASES, "transition history full; review compatible bases")
    return {base: alternate(candidate, base) for base in sorted(bases)}


def set_digest(manifests):
    h = hashlib.sha256(b"KSD-TRANSITION-SET-V1\n")
    for base, manifest in sorted(manifests.items()):
        require(DIGEST.fullmatch(base) is not None, "transition base")
        h.update((base + " " + hashlib.sha256(manifest).hexdigest() + "\n").encode())
    return h.hexdigest()


def write_unsigned(root, manifests):
    folder = Path(root)/DIRECTORY
    folder.mkdir(mode=0o700)
    for base, raw in manifests.items():
        (folder/(base+".txt")).write_bytes(raw)


def validate_checkout(root, baseline_root):
    root, baseline_root = Path(root), Path(baseline_root)
    public = root/"ksd_public.pem"
    prior_raw = (baseline_root/NAME).read_bytes()
    canonical = (root/NAME).read_bytes()
    verify(public, prior_raw, (baseline_root/"ksd-manifest.sig").read_bytes())
    verify(public, canonical, (root/"ksd-manifest.sig").read_bytes())
    prior = read_signed(baseline_root, prior_raw, public)
    current = read_signed(root, canonical, public)
    expected = prior if canonical == prior_raw else next_set(prior_raw, prior, canonical)
    require(current == expected, "transition authorization set does not match progression")
    print("OK: verified transition set, exact bases and signed canonical release:", len(current))


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--baseline-root", required=True, type=Path)
    args = parser.parse_args()
    validate_checkout(Path("."), args.baseline_root)
