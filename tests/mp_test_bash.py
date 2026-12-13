"""Bash interpreter discovery shared by the test suite.

The manager needs bash 4+ (`declare -A`, `mapfile`, `[[ =~ ]]` with quoting
rules bash 3.2 gets wrong). On macOS `/bin/bash` is still 3.2.57, so a test
that runs `["bash", ...]` gets a shell that cannot even parse
`Mix_Archive_Manager.sh`:

    ./scripts/Mix_Archive_Manager.sh: line 777: syntax error near unexpected token `}'

`Mix_Archive_Manager.sh` line 2 upgrades a *run* of the manager to a
Homebrew/usr-local bash 5, but that re-exec happens in the child, not in the
test process, and `source`-based tests need the interpreter itself to be bash 5
before they start.

This module gives every test the same answer:

    from tests.mp_test_bash import BASH

    subprocess.run([BASH, "-c", "source ./scripts/Mix_Archive_Manager.sh; ..."])

`MP_TEST_BASH` overrides it outright, which is how a CI job pins a specific
interpreter.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys

# Known-good locations, most specific first. The manager's own line-2 upgrade
# looks at the same two macOS paths, so a machine that can run the app can also
# run its tests.
_CANDIDATES = (
    "/opt/homebrew/bin/bash",      # Apple Silicon Homebrew
    "/usr/local/bin/bash",         # Intel Homebrew
    "/home/linuxbrew/.linuxbrew/bin/bash",
    "/bin/bash",
    "/usr/bin/bash",
    "/usr/local/bin/bash5",
)


def _major(interp: str) -> int:
    """Return the bash major version, or 0 when it cannot be run."""
    try:
        proc = subprocess.run(
            [interp, "-c", "printf %s \"${BASH_VERSINFO[0]}\""],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            timeout=20, check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return 0
    try:
        return int(proc.stdout.decode("ascii", "replace").strip() or 0)
    except ValueError:
        return 0


def _is_store_stub(path: str) -> bool:
    """The WindowsApps bash.exe is a WSL alias, not a shell."""
    return "windowsapps" in path.replace("/", "\\").lower()


def _windows_bash() -> str:
    """Git for Windows or MSYS2, when this machine has one."""
    if os.name != "nt":
        return ""
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    scripts = os.path.join(root, "scripts")
    if scripts not in sys.path:
        sys.path.insert(0, scripts)
    from windows_bash import find_bash as find_windows_bash

    found = find_windows_bash()
    if found and found != "bash" and os.path.isfile(found) and not _is_store_stub(found):
        return found
    return ""


def find_bash(min_major: int = 4) -> str:
    """Absolute path to a bash of at least `min_major`, or "bash" as a last resort.

    Returning the bare name keeps the old behaviour on a machine where nothing
    qualifies, so a test fails with the same message it always did rather than
    exploding at import time.

    On Windows the name ``bash`` is often the Microsoft Store WSL alias, which
    exits before it can parse the manager. Git for Windows is preferred, and
    the Store alias is never returned.
    """
    override = os.environ.get("MP_TEST_BASH", "").strip()
    if override:
        return override

    windows = _windows_bash()
    if windows:
        return windows

    seen = set()
    for cand in _CANDIDATES:
        if cand in seen:
            continue
        seen.add(cand)
        if os.path.isfile(cand) and os.access(cand, os.X_OK):
            if _major(cand) >= min_major:
                return cand

    # Fall back to whatever is on PATH, then to the first candidate that at
    # least runs, so the failure is a normal test failure.
    found = shutil.which("bash")
    if found and not _is_store_stub(found) and _major(found) >= min_major:
        return found
    for cand in _CANDIDATES:
        if os.path.isfile(cand) and os.access(cand, os.X_OK):
            return cand
    if found and not _is_store_stub(found):
        return found
    return "bash"


def prefer_on_path(interp: str | None = None) -> str:
    """Put a real Bash's directory first on PATH. Windows only.

    ``Git\\bin`` contains bash.exe, git.exe and sh.exe. Prepending that
    directory makes ``bash`` mean Git Bash. It does not pull in ``usr\\bin``,
    so Unix tools such as ``find`` do not shadow the Windows ones.
    """
    if os.name != "nt":
        return interp or find_bash()
    bash = interp or find_bash()
    if not bash or bash == "bash" or not os.path.isfile(bash) or _is_store_stub(bash):
        return bash
    bindir = os.path.dirname(os.path.abspath(bash))
    parts = [p for p in os.environ.get("PATH", "").split(os.pathsep) if p]
    norm = os.path.normcase(os.path.normpath(bindir))
    parts = [bindir] + [
        p for p in parts if os.path.normcase(os.path.normpath(p)) != norm
    ]
    os.environ["PATH"] = os.pathsep.join(parts)
    os.environ.setdefault("MP_TEST_BASH", os.path.abspath(bash))
    return os.path.abspath(bash)


def bash_major(interp: str | None = None) -> int:
    """Major version of the interpreter the tests will use."""
    return _major(interp or BASH)


#: The interpreter every test that sources the manager should use.
BASH = find_bash()

#: Absolute path to the repository root.
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
