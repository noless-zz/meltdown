class_name SoundFile
extends RefCounted

## Reads the sound files of the looping players (#3161, PRF-1) and of the short
## sounds and robots' voices (#3205) and the low-hull tone (#3249): a file that does not load is tried once,
## named in one log line and silent from then on. Without this a player that asks
## every frame loads a damaged file every frame, about 20 ms each time, for as
## long as it should be heard.
##
## What failed is remembered for the whole game, not for each player: the files
## come with the build and cannot mend while it runs, and in co-op every ship's
## engine asks for the same ones.
##
## No other script loads a sound of the game; `test_sound_file_only_reader` holds
## them to it.

## The paths that failed, each with how often it was tried: once, or a test fails.
static var tries: Dictionary[String, int] = {}


## The sound at `path`, or null when there is none or it cannot be read.
static func read(path: String) -> AudioStream:
	if path == "" or tries.has(path):
		return null
	var stream: AudioStream = load(path) as AudioStream if ResourceLoader.exists(path) else null
	if stream == null:
		tries[path] = tries.get(path, 0) + 1
		print("Meltdown: sound off, it does not load: %s" % path)
	return stream
