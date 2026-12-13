import unittest
from dataclasses import replace
from recovery_model import Disk, State, activate, install, recover, ready, backup_ok


def finish(iterator):
    return list(iterator)[-1]


def stable():
    return Disk(State(12, "current", 0, "older"), True, "current", ("older", None))


def candidate(d, seq=13):
    return install(d, seq=seq, payload="new", base=d.target, verified=True)


class RecoveryTests(unittest.TestCase):
    def test_install_checkpoints(self):
        initial = stable()
        steps = [initial, *candidate(initial)]
        self.assertEqual([d.state.highest for d in steps], [12, 12, 13, 13, 13])
        self.assertEqual([ready(d) for d in steps], [True, True, False, False, True])
        for d in steps:
            self.assertTrue(backup_ok(d))
        self.assertEqual(steps[1].slots[0], "older")
        self.assertEqual(steps[2].state.backup, "current")

    def test_recovery_interruption_and_repeat(self):
        for i, d in enumerate([stable(), *candidate(stable())]):
            for use_base in (False, True):
                for j, partial in enumerate([d, *recover(d, use_base=use_base)]):
                    with self.subTest(install=i, base=use_base, recovery=j):
                        restored = finish(recover(partial, use_base=use_base))
                        self.assertTrue(ready(restored))
                        self.assertEqual(restored.state.highest, d.state.highest)
                        self.assertEqual(restored.target, d.base if use_base else d.state.backup)

    def test_two_successive_installs_reuse_only_inactive_slot(self):
        d = finish(candidate(stable()))
        steps = list(install(d, seq=14, payload="next", base="new", verified=True))
        self.assertEqual(steps[0].slots[d.state.slot], d.state.backup)
        self.assertTrue(all(backup_ok(x) for x in steps))
        self.assertEqual(steps[-1].state.highest, 14)
        self.assertEqual(steps[-1].state.backup, "new")

    def test_reject_replay_after_rollback(self):
        d = finish(recover(finish(candidate(stable()))))
        self.assertEqual(d.state.highest, 13)
        for seq in (0, 12, 13):
            with self.assertRaises(ValueError):
                list(candidate(d, seq))
        self.assertTrue(ready(finish(candidate(d, 14))))

    def test_unverified_and_wrong_base_rejected(self):
        for opts in (dict(seq=13, payload="new", base="current", verified=False),
                     dict(seq=13, payload="new", base="older", verified=True)):
            with self.assertRaises(ValueError):
                list(install(stable(), **opts))

    def test_activation_checkpoints(self):
        steps = list(activate(Disk(), trusted_first_activation=True, trusted_min_sequence=0))
        self.assertEqual([ready(d) for d in steps], [False, False, True])
        # Slot-only crash is ambiguous: fail closed; no automatic reset.
        with self.assertRaises(ValueError):
            list(activate(steps[0], trusted_first_activation=True, trusted_min_sequence=0))
        self.assertEqual(finish(activate(steps[1], trusted_min_sequence=0)), steps[2])
        with self.assertRaises(ValueError):
            list(activate(steps[2]))

    def test_marker_only_and_total_loss(self):
        for d in (Disk(marker=True), Disk()):
            with self.assertRaises(ValueError):
                list(activate(d))
            with self.assertRaises(ValueError):
                list(recover(d, use_base=True))

    def test_finish_marker_preserves_existing_highest(self):
        d = replace(stable(), marker=False)
        final = finish(activate(d, trusted_min_sequence=12))
        self.assertTrue(ready(final))
        self.assertEqual(final.state, d.state)

    def test_corrupt_state_blocks_recovery(self):
        for d in (replace(stable(), state="corrupt"), replace(stable(), state=None),
                  replace(stable(), state=replace(stable().state, highest=-1))):
            self.assertFalse(ready(d))
            with self.assertRaises(ValueError):
                list(recover(d, use_base=True))
            with self.assertRaises(ValueError):
                list(candidate(d))

    def test_corrupt_backup_base_recovery_checkpoints(self):
        d = replace(stable(), slots=("corrupt", None))
        self.assertFalse(ready(d))
        with self.assertRaises(ValueError):
            list(recover(d))
        for partial in [d, *recover(d, use_base=True)]:
            recovered = finish(recover(partial, use_base=True))
            self.assertTrue(ready(recovered))
            self.assertEqual(recovered.state.highest, 12)
        with self.assertRaises(ValueError):
            list(recover(replace(d, base="corrupt"), use_base=True))

    def test_missing_marker_requires_trusted_floor(self):
        d = replace(stable(), marker=False)
        for floor in (None, True, -1, 13, 12.0, "12"):
            with self.subTest(floor=floor), self.assertRaises(ValueError):
                list(activate(d, trusted_min_sequence=floor))
        self.assertEqual(finish(activate(d, trusted_min_sequence=12)).state, d.state)

    def test_stale_restored_state_cannot_repair_marker(self):
        d = replace(stable(), marker=False, state=State(11, "current", 0, "older"))
        with self.assertRaises(ValueError):
            list(activate(d, trusted_min_sequence=12))

    def test_first_activation_requires_explicit_trust_and_zero_floor(self):
        for opts in ({}, {"trusted_first_activation": True},
                     {"trusted_first_activation": True, "trusted_min_sequence": 12},
                     {"trusted_first_activation": 1, "trusted_min_sequence": 0},
                     {"trusted_first_activation": True, "trusted_min_sequence": False}):
            with self.subTest(opts=opts), self.assertRaises(ValueError):
                list(activate(Disk(), **opts))
        self.assertTrue(ready(finish(activate(Disk(), trusted_first_activation=True,
                                             trusted_min_sequence=0))))

    def test_invalid_shapes_fail_closed(self):
        d = stable()
        for broken in (replace(d, marker=1), replace(d, slots=()),
                       replace(d, slots=("older",)), replace(d, slots=["older", None]),
                       replace(d, slots=("older", False)), replace(d, target=None),
                       replace(d, state=replace(d.state, slot=True)),
                       replace(d, state=replace(d.state, slot=0.0)),
                       replace(d, state=replace(d.state, highest=True)),
                       replace(d, state=replace(d.state, pending=1))):
            with self.subTest(broken=broken):
                self.assertFalse(ready(broken))
                self.assertFalse(backup_ok(broken))
                with self.assertRaises(ValueError):
                    list(candidate(broken))
                with self.assertRaises(ValueError):
                    list(recover(broken, use_base=True))

    def test_candidate_rejects_non_boolean_verification_and_invalid_id(self):
        for verified, payload in ((1, "new"), ("yes", "new"), (True, 12), (True, "")):
            with self.subTest(verified=verified, payload=payload), self.assertRaises(ValueError):
                list(install(stable(), seq=13, payload=payload, base="current", verified=verified))

    def test_pending_or_mismatched_target_cannot_repair_marker(self):
        d = replace(stable(), marker=False)
        for broken in (replace(d, target="other"),
                       replace(d, state=replace(d.state, pending="new")),
                       replace(d, slots=("corrupt", None))):
            with self.assertRaises(ValueError):
                list(activate(broken, trusted_min_sequence=12))


if __name__ == "__main__":
    unittest.main()
