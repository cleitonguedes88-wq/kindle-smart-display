"""Migration model for OTA 5 state V1, not runnable device migration.

File hashes stand for independently verified bytes; each checkpoint assumes
atomic durable writes. Exclusive control of the updater and a trusted minimum
sequence are explicit preconditions, not mechanisms implemented here.
Legacy files remain intact; never fall back to V1 after V2 activation.
"""
from dataclasses import dataclass, replace
import re

from recovery_model import Disk, State, ready, valid_sequence, valid_state, install, recover

BASE_HASH = "ec054a70f26dac9fb1e6ef7e86607c5de4f612f85dc69cd0ebf6701f80cb5287"
MARKER = "KSD-OTA-ACTIVATED-V1\n"
HASH = r"[0-9a-f]{64}"
STATE_V1 = re.compile(
    rf"KSD-STATE-V1\nhighest=([1-9][0-9]{{0,8}})\nactive=({HASH})\n"
    rf"backup=({HASH}|-)\npending=({HASH}|-)\n"
)


@dataclass(frozen=True)
class MigrationDisk:
    legacy_state: str
    legacy_marker: str = MARKER
    target_hash: str = BASE_HASH
    legacy_backup_hash: str | None = None
    base_hash: str = BASE_HASH
    slots: tuple = (None, None)
    phase: str | None = None
    v2_state: State | None = None


def legacy_snapshot(d, minimum):
    if not valid_sequence(minimum) or minimum < 3:
        raise ValueError("missing trusted sequence floor")
    match = STATE_V1.fullmatch(d.legacy_state) if type(d.legacy_state) is str else None
    if not match or d.legacy_marker != MARKER or d.base_hash != BASE_HASH:
        raise ValueError("invalid legacy metadata or recovery base")
    seq, active, backup, pending = match.groups()
    highest = int(seq)
    if highest < minimum or pending != "-" or d.target_hash != active:
        raise ValueError("stale, pending or mismatched legacy state")
    if backup == "-":
        # OTA 5 first activation has no previous backup.
        # Do not infer an unreferenced file is trustworthy.
        if active != BASE_HASH or d.legacy_backup_hash is not None:
            raise ValueError("ambiguous missing backup")
        backup = BASE_HASH
    elif d.legacy_backup_hash != backup:
        raise ValueError("legacy backup mismatch")
    return State(highest, active, 0, backup)


def migrate(d, *, exclusive_updater=False, trusted_min_sequence=None):
    if exclusive_updater is not True:
        raise ValueError("old updater must be disabled")
    if d.phase not in (None, "intent"):
        raise ValueError("migration committed or invalid marker; no legacy fallback")
    expected = legacy_snapshot(d, trusted_min_sequence)
    if type(d.slots) is not tuple or len(d.slots) != 2:
        raise ValueError("invalid slot structure")
    if d.phase is None:
        if d.slots != (None, None) or d.v2_state is not None:
            raise ValueError("V2 artifacts without marker")
        d = replace(d, phase="intent")
        yield d
    if d.slots not in ((None, None), (expected.backup, None)):
        raise ValueError("unexpected staged backup")
    if d.v2_state is not None and (d.v2_state != expected or d.slots[0] != expected.backup):
        raise ValueError("unexpected V2 state")
    if d.slots[0] is None:
        d = replace(d, slots=(expected.backup, None))
        yield d
    if d.v2_state is None:
        d = replace(d, v2_state=expected)
        yield d
    # Revalidate snapshot before the commit. Model assumes no concurrent writer.
    if d.v2_state != legacy_snapshot(d, trusted_min_sequence):
        raise ValueError("legacy state changed")
    candidate = replace(d, phase="committed")
    if not ready(open_v2(candidate, exclusive_updater=True,
                         trusted_min_sequence=trusted_min_sequence)):
        raise ValueError("V2 is not ready")
    yield candidate


def open_v2(d, *, exclusive_updater=False, trusted_min_sequence=None):
    # Never consult legacy state as fallback. Pending V2 may require recovery.
    if (exclusive_updater is not True or d.phase != "committed"
            or not valid_sequence(trusted_min_sequence) or trusted_min_sequence < 3
            or not isinstance(d.v2_state, State)
            or not valid_sequence(d.v2_state.highest)
            or d.v2_state.highest < trusted_min_sequence
            or d.base_hash != BASE_HASH):
        raise ValueError("V2 unavailable; stop without resetting sequence")
    disk = Disk(d.v2_state, True, d.target_hash, d.slots, d.base_hash)
    if not valid_state(disk):
        raise ValueError("invalid V2 state")
    identities = (disk.target, disk.state.active, disk.state.backup)
    optional = (*disk.slots, disk.state.pending)
    if not all(is_hash(v) for v in identities) or not all(
            v is None or is_hash(v) for v in optional):
        raise ValueError("invalid V2 hash")
    return disk


def is_hash(value):
    return type(value) is str and re.fullmatch(HASH, value) is not None


def save_checkpoint(d, checkpoint):
    # Keep legacy metadata unchanged and V2 committed.
    return replace(d, v2_state=checkpoint.state, slots=checkpoint.slots,
                   target_hash=checkpoint.target)


def install_v2(d, *, seq, payload, base, verified=False,
               exclusive_updater=False, trusted_min_sequence=None):
    disk = open_v2(d, exclusive_updater=exclusive_updater,
                   trusted_min_sequence=trusted_min_sequence)
    if not is_hash(payload) or not is_hash(base):
        raise ValueError("invalid candidate hash")
    for checkpoint in install(disk, seq=seq, payload=payload, base=base,
                              verified=verified):
        yield save_checkpoint(d, checkpoint)


def recover_v2(d, *, use_base=False, exclusive_updater=False,
               trusted_min_sequence=None):
    disk = open_v2(d, exclusive_updater=exclusive_updater,
                   trusted_min_sequence=trusted_min_sequence)
    # The trusted base is pinned in this bridge; never trust an arbitrary
    # caller-supplied expected hash or a value copied from the state.
    for checkpoint in recover(disk, use_base=use_base,
                              expected_base=BASE_HASH):
        yield save_checkpoint(d, checkpoint)
