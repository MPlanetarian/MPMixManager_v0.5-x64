#!/usr/bin/env python3
"""Validate a Traktor SMB source and write the settings in one step.

Used by the manager's "Configure Traktor History Source" screen.  It keeps the
dialog simple: the operator pastes one UNC path (the exact one Explorer shows),
types the login, and this script works out the share and the folder, checks
that the folder really holds ``history_*.nml`` files, and only then saves it.

Exit codes: 0 saved and verified, 1 reachable but no history files, 2 bad
input or unreachable.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from typing import Dict, List

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import traktor_history as th  # noqa: E402


def probe(src: Dict[str, object]) -> Dict[str, object]:
    names, backend, error = th.remote_list(src)  # type: ignore[arg-type]
    return {
        "ok": bool(names) and not error,
        "backend": backend,
        "count": len(names),
        "error": error,
        "names": names[:5],
    }


def main(argv: List[str] = None) -> int:
    parser = argparse.ArgumentParser(description="Validate and save a Traktor SMB source.")
    parser.add_argument("--smb-path", default="", help="Full UNC path to the History folder.")
    parser.add_argument("--host", default="")
    parser.add_argument("--share", default="")
    parser.add_argument("--history-remote-dir", default="")
    parser.add_argument("--user", default="")
    # The password is read from MP_TRAKTOR_SMB_PASSWORD so it is never in argv.
    parser.add_argument("--local-dir", default="")
    parser.add_argument("--save", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv)

    host, share, subpath = th.split_unc_path(args.smb_path)
    if not host:
        host = args.host.strip()
    if not share:
        share = args.share.strip()
    if args.history_remote_dir:
        subpath = args.history_remote_dir
    user = args.user.strip() or os.environ.get("MP_TRAKTOR_SMB_USER", "").strip()
    password = os.environ.get("MP_TRAKTOR_SMB_PASSWORD", "")

    if not host or not share:
        payload = {"ok": False, "error": "A host and share, or a full UNC path, are required."}
        print(json.dumps(payload) if args.json else payload["error"], file=sys.stdout if args.json else sys.stderr)
        return 2

    src = {
        "host": host.strip().strip("/\\"),
        "share": share.strip().strip("/\\"),
        "subpath": subpath.strip("/"),
        "user": user,
        "password": password,
        "configured": True,
    }

    # Nothing typed for the folder: try the usual Traktor locations so the
    # operator does not have to remember the exact version number.
    if not src["subpath"]:
        for candidate in th.DEFAULT_HISTORY_SUBPATHS:
            trial = dict(src, subpath=candidate)
            result = probe(trial)
            if result["ok"]:
                src["subpath"] = candidate
                break
        else:
            result = probe(dict(src, subpath=""))

    result = probe(src)
    payload = {
        "ok": bool(result["ok"]),
        "host": src["host"],
        "share": src["share"],
        "subpath": src["subpath"],
        "count": result["count"],
        "backend": result["backend"],
        "error": result["error"],
        "names": result["names"],
        "saved": False,
    }

    if args.save and result["ok"]:
        updates = {
            "DJ_SMB_HOST": src["host"],
            "DJ_SMB_SHARE": src["share"],
            "DJ_SMB_HISTORY_DIR": src["subpath"],
        }
        if user:
            updates["DJ_SMB_USER"] = user
        if password:
            updates["DJ_SMB_PASSWORD"] = password
        if args.local_dir:
            updates["DJ_HISTORY_DIR"] = args.local_dir
        try:
            target = th.save_config(updates)
            payload["saved"] = True
            payload["config"] = str(target)
        except Exception as exc:  # noqa: BLE001 - surface the reason to the dialog
            payload["ok"] = False
            payload["error"] = "Could not save config.env: {}".format(exc)
            if args.json:
                print(json.dumps(payload, indent=2))
            else:
                print(payload["error"], file=sys.stderr)
            return 2

    if args.json:
        print(json.dumps(payload, indent=2))
    else:
        if payload["ok"]:
            print("Found {} history file(s) at \\\\{}\\{}\\{}".format(
                payload["count"], payload["host"], payload["share"], payload["subpath"]))
        else:
            print("Could not use that source: {}".format(payload["error"] or "no history files"))
    return 0 if payload["ok"] else (1 if payload["error"] == "" else 2)


if __name__ == "__main__":
    sys.exit(main())
