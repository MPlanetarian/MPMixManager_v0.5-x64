"""mp_flock is an exclusive lock on Windows and POSIX.

A second handle in the same process is not a second locker on Windows:
range locks belong to the process. The contention check is a child process.
"""

import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import mp_flock


CHILD = textwrap.dedent(
    """
    import sys
    sys.path.insert(0, sys.argv[1])
    from mp_flock import LOCK_EX, LOCK_NB, flock
    path = sys.argv[2]
    fh = open(path, "a+")
    try:
        flock(fh, LOCK_EX | LOCK_NB)
    except OSError:
        sys.exit(2)
    sys.exit(0)
    """
)


class FlockTest(unittest.TestCase):
    def test_empty_file_locks_and_unlocks(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "lock"
            path.write_bytes(b"")
            fh = open(path, "a+")
            try:
                mp_flock.flock(fh, mp_flock.LOCK_EX | mp_flock.LOCK_NB)
                mp_flock.flock(fh, mp_flock.LOCK_UN)
            finally:
                fh.close()
            self.assertEqual(path.read_bytes(), b"")

    def test_a_second_process_is_refused_while_held(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "lock"
            path.write_bytes(b"")
            fh = open(path, "a+")
            try:
                mp_flock.flock(fh, mp_flock.LOCK_EX | mp_flock.LOCK_NB)
                proc = subprocess.run(
                    [sys.executable, "-c", CHILD, str(ROOT / "scripts"), str(path)],
                    capture_output=True, text=True, timeout=20,
                )
                self.assertEqual(proc.returncode, 2, proc.stderr)
            finally:
                mp_flock.flock(fh, mp_flock.LOCK_UN)
                fh.close()

    def test_the_lock_is_free_after_unlock(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "lock"
            fh = open(path, "a+")
            try:
                mp_flock.flock(fh, mp_flock.LOCK_EX | mp_flock.LOCK_NB)
                mp_flock.flock(fh, mp_flock.LOCK_UN)
                proc = subprocess.run(
                    [sys.executable, "-c", CHILD, str(ROOT / "scripts"), str(path)],
                    capture_output=True, text=True, timeout=20,
                )
                self.assertEqual(proc.returncode, 0, proc.stderr)
            finally:
                fh.close()


if __name__ == "__main__":
    unittest.main()
