"""Windows test-process setup.

``bash`` on PATH is often the Microsoft Store WSL alias. It exits before it
can parse the manager, so every test that runs ``bash`` by name fails. Put
Git Bash (or MSYS2) first before any test module is imported.
"""

import sys

if sys.platform == "win32":
    from tests.mp_test_bash import prefer_on_path

    prefer_on_path()
