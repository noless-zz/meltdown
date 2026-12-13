"""Helpers for tools/test_skin_window_run.sh (#2200): a stand-in ComfyUI, settings that point
at it, and skin_workbench.py run as a terminal runs it, so each check can compare the
window's Run with the command line. Imported by the checks with argv [work, tools].
"""

import json, os, re, subprocess, sys, time

sys.dont_write_bytecode = True
WORK = sys.argv[1]
TOOLS = sys.argv[2]
sys.path.insert(0, TOOLS)
SLOTS = os.path.join(TOOLS, "fixtures", "make_skin", "slots.json")

def start(name, *options):
	port_file, log = os.path.join(WORK, name + ".port"), os.path.join(WORK, name + ".log")
	open(log, "w").close()
	server = subprocess.Popen([sys.executable, os.path.join(TOOLS, "fixtures", "skin_workbench", "standin.py"), port_file, log] + list(options))
	for _ in range(200):
		if os.path.isfile(port_file):
			break
		time.sleep(0.05)
	return server, int(open(port_file).read()), log

def settings(name, port):
	data = json.load(open(os.path.join(TOOLS, "skin_workbench.json"), encoding="utf-8"))
	data.update(server="http://127.0.0.1:%d" % port, out_dir=os.path.join(WORK, name), size=64, poll_s=0.01, job_timeout_s=20)
	path = os.path.join(WORK, name + ".settings.json")
	json.dump(data, open(path, "w", encoding="utf-8"))
	return path

def terminal(argv):
	result = subprocess.run([sys.executable, os.path.join(TOOLS, "skin_workbench.py")] + argv, capture_output=True, text=True)
	return result.returncode, result.stdout.splitlines()

def timeless(lines):
	"""The lines with their seconds taken out, the one part two runs may not share."""
	return [re.sub(r"\(\d+ s\)", "(_ s)", line) for line in lines]
