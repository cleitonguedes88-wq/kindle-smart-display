"""Experimental state machine, NOT a replacement for service.lua.
Each yielded checkpoint assumes a completed atomic, durable write.
Hashes are symbolic identities; signatures and provisioning are trusted inputs.
No filesystem access, network, or device migration.
"""
from dataclasses import dataclass, replace


@dataclass(frozen=True)
class State:
    highest: int
    active: str
    slot: int
    backup: str
    pending: str | None = None


@dataclass(frozen=True)
class Disk:
    state: State | None = None
    marker: bool = False
    target: str = "factory"
    slots: tuple = (None, None)
    base: str = "factory"


def valid_sequence(value):
    return type(value) is int and 0 <= value <= 999999999


def identity(value):
    # Symbolic identity in this model; real implementation requires SHA-256.
    return type(value) is str and bool(value)


def valid_storage(d):
    return (type(d.marker) is bool and type(d.slots) is tuple
            and len(d.slots) == 2
            and all(v is None or identity(v) for v in d.slots)
            and identity(d.target) and identity(d.base))


def valid_state(d):
    s = d.state
    return (valid_storage(d) and isinstance(s, State)
            and valid_sequence(s.highest)
            and type(s.slot) is int and s.slot in (0, 1)
            and identity(s.active) and identity(s.backup)
            and (s.pending is None or identity(s.pending)))


def backup_ok(d):
    return valid_state(d) and d.slots[d.state.slot] == d.state.backup


def ready(d):
    return (d.marker and valid_state(d) and backup_ok(d)
            and d.state.pending is None and d.target == d.state.active)


def write_slot(d, index, value):
    slots = list(d.slots)
    slots[index] = value
    return replace(d, slots=tuple(slots))


def activate(d, *, trusted_first_activation=False, trusted_min_sequence=None):
    """Never reset existing state; marker repair requires external trust.

    The trusted floor is an abstract authenticated input, not a local file.
    A structurally valid older state is not sufficient proof of freshness.
    """
    if not valid_storage(d) or d.marker:
        raise ValueError("already activated or ambiguous storage")
    if d.state is not None:
        if (not valid_state(d) or not backup_ok(d) or d.state.pending is not None
                or d.target != d.state.active or not valid_sequence(trusted_min_sequence)
                or d.state.highest < trusted_min_sequence):
            raise ValueError("ambiguous or stale state")
        # Only write the missing marker; retain the exact existing state.
        yield replace(d, marker=True)
        return
    # An external trusted provisioning proof is REQUIRED; absence of local
    # files alone cannot distinguish first activation from total state loss.
    if (trusted_first_activation is not True or trusted_min_sequence != 0
            or not valid_sequence(trusted_min_sequence) or d.target != d.base
            or d.base != "factory" or d.slots != (None, None)):
        raise ValueError("unproven first activation")
    # Initial backup staged; its presence alone never grants reactivation.
    d = write_slot(d, 0, d.target)
    yield d
    d = replace(d, state=State(0, d.target, 0, d.target))
    yield d
    yield replace(d, marker=True)


def install(d, *, seq, payload, base, verified=False):
    if (not ready(d) or verified is not True or not valid_sequence(seq)
            or seq <= d.state.highest
            or base != d.state.active or not identity(payload) or payload == base):
        raise ValueError("candidate rejected")
    old = d.state
    free = 1 - old.slot
    # Write inactive slot only. Existing reference remains valid.
    d = write_slot(d, free, d.target)
    yield d
    if d.slots[free] != old.active:
        raise ValueError("staged backup mismatch")
    d = replace(d, state=State(seq, old.active, free, old.active, payload))
    yield d
    d = replace(d, target=payload)
    yield d
    yield replace(d, state=replace(d.state, active=payload, pending=None))


def recover(d, *, use_base=False, expected_base="factory"):
    if not d.marker or not valid_state(d):
        raise ValueError("state unknown: do not reset sequence")
    s = d.state
    if use_base:
        if not identity(expected_base) or d.base != expected_base:
            raise ValueError("base mismatch")
        selected = d.base
        # Rebuild a valid reference only if necessary; stage in inactive slot.
        if not backup_ok(d):
            free = 1 - s.slot
            d = write_slot(d, free, selected)
            yield d
            s = replace(s, slot=free, backup=selected)
    else:
        if not backup_ok(d):
            raise ValueError("backup mismatch")
        selected = s.backup
    d = replace(d, state=replace(s, pending=selected))
    yield d
    d = replace(d, target=selected)
    yield d
    yield replace(d, state=replace(d.state, active=selected, pending=None))
