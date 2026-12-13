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
        steps = list(activate(Disk(), trusted_first_activation=True))
        self.assertEqual([ready(d) for d in steps], [False, False, True])
        # Slot-only crash is ambiguous: fail closed; no automatic reset.
        with self.assertRaises(ValueError):
            list(activate(steps[0], trusted_first_activation=True))
        self.assertEqual(finish(activate(steps[1])), steps[2])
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
        final = finish(activate(d))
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


if __name__ == "__main__":
    unittest.main()
