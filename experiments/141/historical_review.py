"""Host-only historical evidence audit; never a device authorization.

No updater imports, device paths, installation, signing or reactivation.
Uses the pinned production public key and independent OpenSSL verification.
A valid historical signature does NOT prove installation occurred before expiry.
"""
from dataclasses import dataclass
from hashlib import sha256
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests"))
from validate_ota_manifest import (parse_manifest, check_payload, MIN_TIME,
                                   MAX_VALIDITY, MAX_PAYLOAD, require)

KEY_DER_SHA256 = "536aa1a565affa090a0df1483f1051363bf9c3dcbdecbac517f82bb1dc29eaa9"
NAME = "ksd-manifest.txt"


@dataclass(frozen=True)
class Review:
    sequence: int
    version: str
    manifest_time: str
    manifest_sha256: str
    signature_sha256: str
    payload_sha256: str
    write_authorized: bool = False


def openssl(*args, input_bytes=None):
    try:
        result = subprocess.run(
            ["openssl", *args], input=input_bytes, capture_output=True,
            check=True, timeout=10,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        raise ValueError("OpenSSL verification unavailable or rejected") from exc
    return result.stdout


def review(raw, sig, payload, pem, *, now, sequence, version, base, active):
    """Audit exact bytes against an explicitly supplied expected identity.

    Expected identity must come from independent trusted evidence. This is
    intentionally not a callable authorization port in the Lua orchestrator.
    """
    require(type(now) is int and MIN_TIME <= now <= 9_999_999_999,
            "clock outside accepted range")
    require(type(raw) is bytes and 0 < len(raw) <= 2048, "manifest length")
    require(type(sig) is bytes and len(sig) == 384, "signature length")
    require(type(payload) is bytes and 0 < len(payload) <= MAX_PAYLOAD, "payload length")
    require(type(pem) is bytes and 0 < len(pem) <= 4096, "public key length")
    require(type(sequence) is int and 3 <= sequence <= 999_999_999,
            "expected sequence")
    # Parse only; expiry is classified below, not ignored by an installer.
    fields = parse_manifest(raw, NAME, now, check_expiry=False)
    require(fields["sequence"] == sequence and fields["version"] == version
            and fields["base_sha256"] == base and fields["sha256"] == active
            and base != active, "expected release mismatch")
    require(fields["expires"] >= MIN_TIME, "expiry outside accepted range")
    require(fields["expires"] - now <= MAX_VALIDITY, "excess future validity")
    check_payload(fields, payload)
    der = openssl("pkey", "-pubin", "-outform", "DER", input_bytes=pem)
    require(sha256(der).hexdigest() == KEY_DER_SHA256, "public key pin mismatch")
    # Verify the pinned DER bytes converted back to PEM, not a multi-object PEM
    # input that a second parser might interpret differently.
    pinned_pem = openssl("pkey", "-pubin", "-inform", "DER",
                         "-outform", "PEM", input_bytes=der)
    with tempfile.TemporaryDirectory(prefix="ksd-history-") as tmp:
        root = Path(tmp)
        key, signature, manifest = (root / "pub.pem", root / "sig", root / "manifest")
        key.write_bytes(pinned_pem)
        signature.write_bytes(sig)
        manifest.write_bytes(raw)
        openssl("dgst", "-sha256", "-verify", str(key), "-signature",
                str(signature), str(manifest))
    return Review(sequence, version,
                  "expired" if fields["expires"] <= now else "valid",
                  sha256(raw).hexdigest(), sha256(sig).hexdigest(),
                  sha256(payload).hexdigest())
