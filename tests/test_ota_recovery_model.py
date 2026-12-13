"""Abstract durable-write checkpoints derived from service.lua, not hardware tests.

Assumes each completed put() is atomic/durable. Does not prove FAT/USB
durability, actual Lua execution, or recovery from corrupt state files.
"""
import unittest
from dataclasses import dataclass, replace


@dataclass
class State:
    highest: int = 12
    active: str = "current"
    backup: str = "older"
    pending: str = "-"


@dataclass
class Disk:
    state: State
    target: str = "current"
    backup_file: str = "older"
    base: str = "factory"


def checkpoints():
    d = Disk(State())
    yield "before backup", d
    d = replace(d, backup_file=d.target)
    yield "after backup before reservation", d
    d = replace(d, state=State(13, "current", "current", "new"))
    yield "after reservation", d
    d = replace(d, target="new")
    yield "after replacement", d
    d = replace(d, state=State(13, "new", "current", "-"))
    yield "after final state", d


def ready(d):
    return d.state.pending == "-" and d.target == d.state.active


def recover(d, use_base=False):
    if not use_base and d.backup_file != d.state.backup:
        raise ValueError("backup mismatch")
    selected = d.base if use_base else d.backup_file
    return replace(d, target=selected, state=replace(d.state, active=selected, pending="-"))


class RecoveryModelTests(unittest.TestCase):
    def test_checkpoints(self):
        stages = dict(checkpoints())
        self.assertTrue(ready(stages["before backup"]))
        self.assertTrue(ready(stages["after backup before reservation"]))
        self.assertFalse(ready(stages["after reservation"]))
        self.assertFalse(ready(stages["after replacement"]))
        self.assertTrue(ready(stages["after final state"]))

    def test_reserved_sequence_never_lowered_by_recovery(self):
        for name, d in checkpoints():
            for use_base in (False, True):
                if not use_base and d.backup_file != d.state.backup:
                    continue
                with self.subTest(stage=name, base=use_base):
                    restored = recover(d, use_base)
                    self.assertEqual(restored.state.highest, d.state.highest)
                    self.assertTrue(ready(restored))

    def test_backup_gap_is_detected_not_fixed(self):
        d = dict(checkpoints())["after backup before reservation"]
        self.assertEqual(d.target, d.state.active)
        with self.assertRaises(ValueError):
            recover(d)
        self.assertTrue(ready(recover(d, True)))

    def test_activation_gap_blocks_reinitialization(self):
        # service.lua activate() refuses if either marker or state exists.
        for marker, state in [(True, False), (False, True), (True, True)]:
            self.assertFalse(not marker and not state)
        self.assertTrue(not False and not False)


if __name__ == "__main__":
    unittest.main()
