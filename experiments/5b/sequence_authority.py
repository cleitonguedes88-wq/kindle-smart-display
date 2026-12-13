"""Host-only reference for an independent monotonic sequence authority.

No server, authentication implementation, production credentials, or device
data. The caller must authenticate a device and verify the signed release
(or trusted enrollment snapshot) independently before constructing a proof.
SQLite transactions serialize cooperating writers; storage must be operated
outside the Kindle's rollback domain. Restoring this database itself defeats
the guarantee; an operational backup/anti-rollback policy is still required.
"""
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path
import re
import sqlite3


def valid_device(value):
    return type(value) is str and re.fullmatch(r"[a-z0-9-]{1,64}", value) is not None


def valid_sequence(value):
    return type(value) is int and 3 <= value <= 999999999


def valid_digest(value):
    return type(value) is str and re.fullmatch(r"[0-9a-f]{64}", value) is not None


@dataclass(frozen=True)
class Proof:
    device: str
    sequence: int
    digest: str
    authenticated: bool


class Authority:
    def __init__(self, path):
        self.path = Path(path).resolve()

    @contextmanager
    def transaction(self):
        # Never implicitly create a lost authority database.
        db = sqlite3.connect(self.path.as_uri() + "?mode=rw", uri=True, timeout=5)
        try:
            db.execute("PRAGMA synchronous=FULL")
            db.execute("BEGIN IMMEDIATE")
            yield db
            db.commit()
        except BaseException:
            db.rollback()
            raise
        finally:
            db.close()

    def get(self, device):
        if not valid_device(device):
            raise ValueError("invalid device")
        with self.transaction() as db:
            return self._read(db, device)

    @staticmethod
    def _read(db, device):
        row = db.execute("SELECT highest,digest FROM floor WHERE device=?",
                         (device,)).fetchone()
        if row is None or not valid_sequence(row[0]) or not valid_digest(row[1]):
            raise ValueError("unknown or invalid floor")
        return row

    @staticmethod
    def _check(proof, device):
        if (type(proof) is not Proof or proof.authenticated is not True
                or not valid_device(device) or proof.device != device
                or not valid_sequence(proof.sequence) or not valid_digest(proof.digest)):
            raise ValueError("unverified or invalid proof")

    def enroll(self, device, proof):
        # Explicit trusted enrollment only, never inferred from missing state.
        self._check(proof, device)
        with self.transaction() as db:
            if db.execute("SELECT 1 FROM floor WHERE device=?", (device,)).fetchone():
                raise ValueError("device already enrolled")
            db.execute("INSERT INTO floor(device,highest,digest) VALUES (?,?,?)",
                       (device, proof.sequence, proof.digest))
            return self._read(db, device)

    def advance(self, device, expected, proof):
        self._check(proof, device)
        if not valid_sequence(expected) or proof.sequence <= expected:
            raise ValueError("invalid progression")
        with self.transaction() as db:
            current = self._read(db, device)
            proposed = (proof.sequence, proof.digest)
            # Idempotent retry after committed advance and lost response.
            if current == proposed:
                return current
            if current[0] != expected:
                raise ValueError("stale floor or conflicting reservation")
            db.execute("UPDATE floor SET highest=?,digest=? WHERE device=?",
                       (*proposed, device))
            if self._read(db, device) != proposed:
                raise ValueError("write verification failed")
            return proposed
