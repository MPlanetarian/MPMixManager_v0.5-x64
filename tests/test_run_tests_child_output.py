"""The suite runner must keep going when a child prints non-cp1252 text.

Windows Python decodes ``subprocess`` text as cp1252. A child that prints
UTF-8 box drawing used to kill the reader thread, leave stdout as None, and
abort the rest of the suite with ``TypeError: can only concatenate str (not
"NoneType") to str``.
"""

import os
import unittest


class TestChildPrintsUtf8(unittest.TestCase):
    def test_degree_sign_and_box_drawing(self):
        print("latency \u00b0 \u2502")
        self.assertTrue(True)


class TestRunnerCollectsUtf8(unittest.TestCase):
    def test_parent_does_not_abort_on_the_child_bytes(self):
        os.environ["PYTHONUTF8"] = "1"
        os.environ["PYTHONIOENCODING"] = "utf-8"
        from tests.run_tests import _run_module

        code, summary = _run_module(
            "test_run_tests_child_output.TestChildPrintsUtf8", False, False,
        )
        self.assertEqual(code, 0, summary)
        self.assertEqual(summary["run"], 1)
        self.assertEqual(summary["failures"], [])
        self.assertEqual(summary["errors"], [])
