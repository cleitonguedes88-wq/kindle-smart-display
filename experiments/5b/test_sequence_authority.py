import concurrent.futures
import pathlib
import sqlite3
import tempfile
import unittest

from sequence_authority import Authority, Proof

A, B, C = ("a"*64, "b"*64, "c"*64)
DEVICE = "test-device-a"


def proof(sequence, digest=B, device=DEVICE, authenticated=True):
    return Proof(device, sequence, digest, authenticated)


class AuthorityTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = pathlib.Path(self.tmp.name) / "authority.db"
        with sqlite3.connect(self.path) as db:
            db.execute("CREATE TABLE floor(device TEXT PRIMARY KEY, highest INTEGER NOT NULL, digest TEXT NOT NULL)")
        self.authority = Authority(self.path)
        self.authority.enroll(DEVICE, proof(12, A))

    def test_monotonic_and_idempotent(self):
        self.assertEqual(self.authority.advance(DEVICE, 12, proof(13)), (13, B))
        # A new connection simulates retry after lost reply.
        self.assertEqual(Authority(self.path).advance(DEVICE, 12, proof(13)), (13, B))
        self.assertEqual(self.authority.advance(DEVICE, 13, proof(14, C)), (14, C))
        for p in (proof(12), proof(13), proof(14, B)):
            with self.assertRaises(ValueError):
                self.authority.advance(DEVICE, 12, p)
        self.assertEqual(self.authority.get(DEVICE), (14, C))

    def test_conflict_same_sequence_different_digest(self):
        self.authority.advance(DEVICE, 12, proof(13))
        with self.assertRaises(ValueError):
            self.authority.advance(DEVICE, 12, proof(13, C))
        self.assertEqual(self.authority.get(DEVICE), (13, B))

    def test_requires_authenticated_bound_proof(self):
        for p in (proof(13, authenticated=False), proof(13, authenticated=1),
                  proof(13, device="other"), proof(13, "bad"), proof(True),
                  proof(1000000000)):
            with self.subTest(p=p), self.assertRaises(ValueError):
                self.authority.advance(DEVICE, 12, p)
        self.assertEqual(self.authority.get(DEVICE), (12, A))

    def test_unknown_device_and_reenrollment_blocked(self):
        with self.assertRaises(ValueError):
            self.authority.get("other")
        with self.assertRaises(ValueError):
            self.authority.advance("other", 12, proof(13, device="other"))
        with self.assertRaises(ValueError):
            self.authority.enroll(DEVICE, proof(3))
        self.assertEqual(self.authority.get(DEVICE), (12, A))

    def test_missing_database_fails_closed(self):
        path = self.path.parent / "missing.db"
        with self.assertRaises(sqlite3.Error):
            Authority(path).get(DEVICE)
        self.assertFalse(path.exists())

    def test_corrupt_record_fails_closed(self):
        with sqlite3.connect(self.path) as db:
            db.execute("UPDATE floor SET digest='bad' WHERE device=?", (DEVICE,))
        with self.assertRaises(ValueError):
            self.authority.get(DEVICE)
        with self.assertRaises(ValueError):
            self.authority.advance(DEVICE, 12, proof(13))

    def test_concurrent_conflicting_advances(self):
        def advance(digest):
            try:
                return Authority(self.path).advance(DEVICE, 12, proof(13, digest))
            except ValueError:
                return None
        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(advance, (B, C)))
        self.assertEqual(sum(x is not None for x in results), 1)
        self.assertIn(self.authority.get(DEVICE), [(13, B), (13, C)])

    def test_local_rollback_does_not_reset_external_floor(self):
        self.authority.advance(DEVICE, 12, proof(13))
        local_restored_sequence = 12
        self.assertLess(local_restored_sequence, self.authority.get(DEVICE)[0])
        with self.assertRaises(ValueError):
            self.authority.advance(DEVICE, local_restored_sequence, proof(14))


if __name__ == "__main__":
    unittest.main()
