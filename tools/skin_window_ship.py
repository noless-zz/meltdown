#!/usr/bin/env python3
"""The PowerShell side of the skin workbench window's Preview and Push (#2201, SKN-5, DEV-10).

Split out of tools/skin_window_model.py (#2375) to keep that file under the line limit.
It is separate because it is the only part of the window that starts another program:
it builds the tools/skin_preview.ps1 and tools/push_skin.ps1 command lines with the
arguments docs/skins.md tells the owner to type, shows them as typed (display_command),
and runs them to their end. Which pack they mean is still skin_window_model.ship_pack,
and skin_window_model re-exports every name here, so callers keep using the model.

Standard library only, and no tkinter, so CI can test it on Linux.
"""

import os

TOOLS = os.path.dirname(os.path.abspath(__file__))
POWERSHELL = ["powershell", "-ExecutionPolicy", "Bypass", "-File"]
REPO = os.path.dirname(TOOLS)


def preview_argv(pack, folder):
	return POWERSHELL + ["tools\\skin_preview.ps1", pack, "-Root", folder]


def push_argv(pack, folder):
	return POWERSHELL + ["tools\\push_skin.ps1", os.path.join(folder, pack)]


def display_command(argv, home=None):
	"""`argv` as typed in PowerShell: the home folder as $HOME, Windows separators, spaces quoted."""
	home, parts = os.path.expanduser("~") if home is None else home, []
	for part in argv:
		if home and (part == home or part.startswith(home + os.sep)):
			part = "$HOME" + part[len(home):]
		part = part.replace("/", "\\")
		parts.append('"%s"' % part if " " in part else part)
	return " ".join(parts)


def run_command(argv, cwd=REPO, ok_prefix=""):
	"""Runs a script to its end; (exit code, one line): its own last line when it failed, never a trace."""
	import subprocess  # only a Preview or Push needs it
	try:
		done = subprocess.run(argv, cwd=cwd, capture_output=True, text=True, errors="replace",
			creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
	except OSError as error:
		return 1, "Stopped: cannot start %s: %s" % (argv[0], error.strerror or error)
	# The scripts say their reason on stdout; stderr holds PowerShell's error records.
	said = [line.strip() for line in done.stdout.splitlines() if line.strip()]
	if done.returncode == 0:
		return 0, next((line for line in said if ok_prefix and line.startswith(ok_prefix)), "Done.")
	return done.returncode, said[-1] if said else "Stopped: %s ended with code %d" % (argv[0], done.returncode)
