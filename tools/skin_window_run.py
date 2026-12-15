#!/usr/bin/env python3
"""Following a skin workbench Run from the window (#2200, SKN-5, DEV-10).

Split out of tools/skin_window_model.py (#2375) to keep that file under the line limit.
It is separate because it has one job the rest of the model does not: calling
skin_workbench.main with a line sink and reading the lines it says back, so the window
shows the same progress and the same failure line as the terminal. The command line for
a Run is still built by skin_window_model.run_argv, next to the window's other choices,
and skin_window_model re-exports every name here, so callers keep using the model.

Standard library only, and no tkinter, so CI can test it on Linux.
"""

import os
import re
import sys

sys.dont_write_bytecode = True
TOOLS = os.path.dirname(os.path.abspath(__file__))
if TOOLS not in sys.path:
	sys.path.insert(0, TOOLS)
import skin_workbench  # noqa: E402


def run_slots(argv, say):
	"""Runs skin_workbench.main with `argv`, passing each line it says to `say`, in order.

	Returns (exit code, the one line to show when it failed, else ""). Called off the
	window's thread; anything unexpected still ends as one line rather than a trace.
	"""
	lines = []

	def hear(line):
		lines.append(line)
		say(line)

	try:
		code = skin_workbench.main(argv, hear)
	except Exception as error:  # noqa: BLE001 - the window must always get its line back
		hear("Stopped: %s" % error)
		code = 1
	return code, problem_line(lines) if code else ""


def problem_line(lines):
	"""The one line a failed run is shown by: its "Stopped" line, or the pack refusal with its first reason."""
	for index, line in enumerate(lines):
		if line.startswith("Stopped"):
			return line
		if line.startswith("Pack ") and " refused" in line:
			reason = lines[index + 1].strip() if index + 1 < len(lines) else ""
			return ("%s %s" % (line, reason)).strip()
	return lines[-1] if lines else "Stopped: the run said nothing"


_STEP = re.compile(r"^\[([^\]]+)\] (\d/3 [a-z ]+?)(?: \(seed \d+\))? \.\.\.$")
_SAVED = re.compile(r"^\[([^\]]+)\] saved ")


def progress_status(line):
	"""The progress line for a line the run said ("<slot>: 1/3 picture"), or "" when it is not a step."""
	match = _STEP.match(line)
	if match:
		return "%s: %s" % (match.group(1), match.group(2))
	match = _SAVED.match(line)
	if match:
		return "%s: saved" % match.group(1)
	return ""


def saved_slot(line):
	"""The slot whose new picture was just written, or "" for any other line."""
	match = _SAVED.match(line)
	return match.group(1) if match else ""
