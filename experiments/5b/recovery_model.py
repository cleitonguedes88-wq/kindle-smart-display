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


def valid_state(d):
    s = d.state
    return (isinstance(s, State) and type(s.highest) is int
            and 0 <= s.highest <= 999999999
            and s.slot in (0, 1) and isinstance(s.active, str)
            and bool(s.active) and isinstance(s.backup, str)
            and bool(s.backup)
            and (s.pending is None or isinstance(s.pending, str) and bool(s.pending)))


def backup_ok(d):
    return valid_state(d) and d.slots[d.state.slot] == d.state.backup


def ready(d):
    return (d.marker and valid_state(d) and backup_ok(d)
            and d.state.pending is None and d.target == d.state.active)


def write_slot(d, index, value):
    slots = list(d.slots)
    slots[index] = value
    return replace(d, slots=tuple(slots))


def activate(d, *, trusted_first_activation=False):
    """Never reset existing state; ambiguous marker-only fails closed."""
    if d.marker:
        raise ValueError("already activated or marker without valid state")
    if d.state is not None:
        # Finish the marker only; do not create, reset or lower state.
        if not valid_state(d) or not backup_ok(d) or d.state.pending is not None or d.target != d.state.active:
            raise ValueError("ambiguous state")
        yield replace(d, marker=True)
        return
    # An external trusted provisioning proof is REQUIRED; absence of local
    # files alone cannot distinguish first activation from total state loss.
    if not trusted_first_activation or d.target != d.base or d.base != "factory" or d.slots != (None, None):
        raise ValueError("unproven first activation")
    # Initial backup staged; its presence alone never grants reactivation.
    d = write_slot(d, 0, d.target)
    yield d
    d = replace(d, state=State(0, d.target, 0, d.target))
    yield d
    yield replace(d, marker=True)


def install(d, *, seq, payload, base, verified=False):
    if (not ready(d) or not verified or type(seq) is not int
            or not d.state.highest < seq <= 999999999
            or base != d.state.active or not payload or payload == base):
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


def recover(d, *, use_base=False):
    if not d.marker or not valid_state(d):
        raise ValueError("state unknown: do not reset sequence")
    s = d.state
    if use_base:
        if d.base != "factory":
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
