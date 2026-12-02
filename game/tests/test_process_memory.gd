extends RefCounted

## The process's memory for PRF-6 (#1617): VmRSS parsed from a /proc status
## text, a missing or malformed file read as NOT_READ (skipped, not passed),
## and the real reading taken from /proc where it exists.

const SAMPLE: String = "Name:\tgodot\nUmask:\t0022\nState:\tR (running)\nVmPeak:\t 4021504 kB\nVmSize:\t 3994880 kB\nVmHWM:\t  2201600 kB\nVmRSS:\t  2097152 kB\nRssAnon:\t 1800000 kB\nThreads:\t42\n"
const SCRATCH: String = "user://test_process_memory_status.txt"


func test_vmrss_is_parsed_in_mib() -> String:
	var mib: float = ProcessMemory.parse_status_mb(SAMPLE)
	if mib != 2048.0:
		return "2097152 kB read as %s MiB" % mib
	if ProcessMemory.parse_status_mb("VmRSS: 3671040 kB") != 3585.0:
		return "a line with spaces: %s" % ProcessMemory.parse_status_mb("VmRSS: 3671040 kB")
	return ""


func test_malformed_status_is_not_read() -> String:
	var cases: Array[String] = [
		"",
		"Name:\tgodot\nVmSize:\t 3994880 kB\n",
		"VmRSS:\t\n",
		"VmRSS:\t 12x4 kB\n",
		"VmRSS:\t 2097152 MB\n",
		"VmRSS:\t 2097152\n",
		"VmRSS:\t 0 kB\n",
		"VmRSS:\t -5 kB\n",
	]
	for text: String in cases:
		if ProcessMemory.parse_status_mb(text) != RenderStats.NOT_READ:
			return "%s read as %s" % [text.c_escape(), ProcessMemory.parse_status_mb(text)]
	return ""


func test_a_missing_or_broken_file_is_not_read() -> String:
	if ProcessMemory.read_status_mb("user://no_such_status_file") != RenderStats.NOT_READ:
		return "a missing file was read"
	var broken: FileAccess = FileAccess.open(SCRATCH, FileAccess.WRITE)
	broken.store_string("Name:\tgodot\nVmRSS:\tlots\n")
	broken.close()
	var from_broken: float = ProcessMemory.read_status_mb(SCRATCH)
	var good: FileAccess = FileAccess.open(SCRATCH, FileAccess.WRITE)
	good.store_string(SAMPLE)
	good.close()
	var from_good: float = ProcessMemory.read_status_mb(SCRATCH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	if from_broken != RenderStats.NOT_READ:
		return "a broken file read as %s" % from_broken
	if from_good != 2048.0:
		return "a written sample read as %s" % from_good
	return ""


func test_the_running_process_is_read_from_proc() -> String:
	var reading: Array = ProcessMemory.read()
	if not FileAccess.file_exists(ProcessMemory.STATUS_PATH):
		# No /proc here: only a debug build's static memory may stand in.
		if reading[1] == ProcessMemory.SOURCE_PROC:
			return "read from a /proc that does not exist: %s" % [reading]
		return ""
	if reading[1] != ProcessMemory.SOURCE_PROC or not float(reading[0]) > 1.0 or not float(reading[0]) < 65536.0:
		return "the process's VmRSS: %s" % [reading]
	return ""
