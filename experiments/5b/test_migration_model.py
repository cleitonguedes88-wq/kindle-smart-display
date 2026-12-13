import unittest
from dataclasses import replace

from migration_model import BASE_HASH, MigrationDisk, migrate, open_v2, legacy_snapshot
from recovery_model import ready, install, backup_ok

ACTIVE = "a" * 64
BACKUP = "b" * 64
NEXT = "c" * 64


def legacy(highest=12, active=ACTIVE, backup=BACKUP, pending="-"):
    return f"KSD-STATE-V1\nhighest={highest}\nactive={active}\nbackup={backup}\npending={pending}\n"


def initial():
    return MigrationDisk(legacy(), target_hash=ACTIVE, legacy_backup_hash=BACKUP)


def steps(d, floor=12):
    return list(migrate(d, exclusive_updater=True, trusted_min_sequence=floor))


def open_disk(d, floor=12):
    return open_v2(d, exclusive_updater=True, trusted_min_sequence=floor)


class MigrationTests(unittest.TestCase):
    def test_migration_at_every_checkpoint(self):
        d = initial()
        chain = steps(d)
        self.assertEqual(len(chain), 4)
        for partial in [d, *chain[:-1]]:
            with self.subTest(phase=partial.phase, slots=partial.slots):
                with self.assertRaises(ValueError):
                    open_disk(partial)
                done = steps(partial)[-1]
                self.assertEqual(done, chain[-1])
                self.assertTrue(ready(open_disk(done)))
                self.assertEqual(done.legacy_state, d.legacy_state)
                self.assertEqual(done.legacy_backup_hash, BACKUP)
                self.assertEqual(done.target_hash, ACTIVE)
                self.assertEqual(done.v2_state.highest, 12)

    def test_first_activated_base_has_no_backup(self):
        d = MigrationDisk(legacy(3, BASE_HASH, "-"))
        done = steps(d, 3)[-1]
        self.assertTrue(ready(open_disk(done, 3)))
        self.assertEqual(done.v2_state.highest, 3)
        self.assertEqual(done.slots, (BASE_HASH, None))

    def test_pending_or_corrupt_legacy_blocks(self):
        d = initial()
        for broken in (replace(d, legacy_state=legacy(pending=NEXT)),
                       replace(d, legacy_state=legacy(11)),
                       replace(d, legacy_state=legacy(2)),
                       replace(d, legacy_state=legacy("012")),
                       replace(d, legacy_state=legacy()+"extra"),
                       replace(d, legacy_state=legacy(active="A"*64)),
                       replace(d, target_hash=NEXT),
                       replace(d, legacy_marker=""),
                       replace(d, base_hash=NEXT),
                       replace(d, legacy_backup_hash=NEXT),
                       replace(d, legacy_backup_hash=None),
                       replace(d, legacy_state=legacy(backup="-"))):
            with self.subTest(broken=broken), self.assertRaises(ValueError):
                steps(broken)

    def test_exclusive_control_and_floor_required(self):
        for opts in ({}, {"exclusive_updater": True},
                     {"exclusive_updater": 1, "trusted_min_sequence": 12},
                     {"exclusive_updater": True, "trusted_min_sequence": 13}):
            with self.assertRaises(ValueError):
                list(migrate(initial(), **opts))

    def test_incomplete_unexpected_artifacts_block(self):
        chain = steps(initial())
        for d in (replace(chain[1], phase=None),
                  replace(chain[2], phase=None),
                  replace(chain[1], slots=(NEXT, None)),
                  replace(chain[2], v2_state=replace(chain[2].v2_state, highest=11)),
                  replace(chain[2], slots=(None, None))):
            with self.subTest(d=d), self.assertRaises(ValueError):
                steps(d)

    def test_committed_state_never_falls_back_to_legacy(self):
        done = steps(initial())[-1]
        updated = list(install(open_disk(done), seq=13, payload=NEXT,
                               base=ACTIVE, verified=True))[-1]
        current = replace(done, v2_state=updated.state, slots=updated.slots,
                          target_hash=updated.target)
        self.assertTrue(ready(open_disk(current, 13)))
        self.assertEqual(open_disk(current, 13).state.highest, 13)
        for broken in (current, replace(current, v2_state=None),
                       replace(current, phase=None), replace(current, phase="intent")):
            with self.assertRaises(ValueError):
                steps(broken, 13)
        with self.assertRaises(ValueError):
            open_disk(replace(current, v2_state=None), 13)
        with self.assertRaises(ValueError):
            open_disk(done, 13)

    def test_pending_v2_preserves_sequence_for_recovery(self):
        done = steps(initial())[-1]
        reserved = list(install(open_disk(done), seq=13, payload=NEXT,
                                base=ACTIVE, verified=True))[1]
        current = replace(done, v2_state=reserved.state, slots=reserved.slots,
                          target_hash=reserved.target)
        disk = open_disk(current, 13)
        self.assertFalse(ready(disk))
        self.assertTrue(backup_ok(disk))
        self.assertEqual(disk.state.highest, 13)


if __name__ == "__main__":
    unittest.main()
