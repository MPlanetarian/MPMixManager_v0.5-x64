"""Windows test-process setup.

``bash`` on PATH is often the Microsoft Store WSL alias. It exits before it
can parse the manager, so every test that runs ``bash`` by name fails. Put
Git Bash (or MSYS2) first before any test module is imported.
"""

import sys
from pathlib import Path

_SCRIPTS = Path(__file__).resolve().parent.parent / "scripts"
if str(_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS))

if sys.platform == "win32":
    from tests.mp_test_bash import prefer_on_path

    prefer_on_path()
