extends RefCounted

## Deleting remarks (#2831, part 2 of #2802, DEV-7): `RemarkStore.delete_one`
## and `delete_all` leave `remarks.json` and the folder agreeing, no listed file
## missing and no clip or picture left that the list does not name, and the list
## is written through `SafeFileWrite`. A file that cannot be removed stays listed
## on its remark, which then names only what is still there.

const ROOT: String = "user://test_remark_store_delete"


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for sub: String in DirAccess.get_directories_at(folder):
		_clear(folder.path_join(sub))
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _put(folder: String, file: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var handle: FileAccess = FileAccess.open(folder.path_join(file), FileAccess.WRITE)
	handle.store_string(file)
	handle.close()


## A store in its own folder with `count` remarks; each has a clip and a picture
## on disk unless `no_clip` names its index.
func _store(count: int, no_clip: Array[int] = []) -> RemarkStore:
	_clear(ROOT)
	var store: RemarkStore = RemarkStore.new(ROOT)
	for index: int in count:
		var record: RemarkRecord = RemarkRecord.new()
		record.time = "2026-12-21T07:0%d:00Z" % index
		record.place = "base"
		var base: String = store.next_name(record.time)
		if no_clip.has(index):
			record.clip_note = "microphone not allowed"
		else:
			record.clip = base + RemarkStore.CLIP_EXTENSION
			_put(ROOT, record.clip)
		record.picture = base + RemarkStore.PICTURE_EXTENSION
		_put(ROOT, record.picture)
		store.add(record)
	return store


## What is wrong between the list on disk and the folder, or "".
func _disagreement(store: RemarkStore) -> String:
	var saved: RemarkStore = RemarkStore.new(store.folder)
	if saved.load_list() != "":
		return "the saved list is not readable: %s" % saved.error
	var named: PackedStringArray = PackedStringArray()
	for record: RemarkRecord in saved.records:
		for file: String in [record.clip, record.picture]:
			if file == "":
				continue
			if not FileAccess.file_exists(store.folder.path_join(file)):
				return "the list names %s, which is not in the folder" % file
			named.append(file)
	for file: String in store.files_in_folder():
		if not named.has(file):
			return "%s is in the folder but not on the list" % file
	if FileAccess.file_exists(SafeFileWrite.temp_path(store.list_path())):
		return "the list's temporary file was left behind"
	return ""


func _clips(store: RemarkStore) -> Array[String]:
	var times: Array[String] = []
	for record: RemarkRecord in store.records:
		times.append(record.time)
	return times


func test_delete_one_removes_its_files_and_its_line_and_keeps_the_rest() -> String:
	var store: RemarkStore = _store(3)
	var gone: RemarkRecord = store.records[1]
	if store.delete_one(1) != "":
		return "delete one failed: %s" % store.error
	if _clips(store) != ["2026-12-21T07:00:00Z", "2026-12-21T07:02:00Z"]:
		return "the list kept %s" % [_clips(store)]
	for file: String in [gone.clip, gone.picture]:
		if file != "" and FileAccess.file_exists(ROOT.path_join(file)):
			return "%s is still in the folder" % file
	var reloaded: RemarkStore = RemarkStore.new(ROOT)
	reloaded.load_list()
	if _clips(reloaded) != _clips(store):
		return "the saved list has %s" % [_clips(reloaded)]
	var problem: String = _disagreement(store)
	_clear(ROOT)
	return problem


func test_delete_all_empties_the_list_and_the_folder() -> String:
	var store: RemarkStore = _store(3, [1])
	_put(ROOT, "stray.wav")  # A clip no remark names, as a killed app may leave.
	_put(ROOT, "notes.txt")  # Not a clip or a picture: left alone.
	if store.delete_all() != "":
		return "delete all failed: %s" % store.error
	if not store.records.is_empty():
		return "%d remarks are still listed" % store.records.size()
	if not store.files_in_folder().is_empty():
		return "the folder still has %s" % [store.files_in_folder()]
	if not FileAccess.file_exists(ROOT.path_join("notes.txt")):
		return "a file that is not a clip or a picture was removed"
	var reloaded: RemarkStore = RemarkStore.new(ROOT)
	if reloaded.load_list() != "" or not reloaded.records.is_empty():
		return "the saved list still has %d remarks (%s)" % [reloaded.records.size(), reloaded.error]
	var problem: String = _disagreement(store)
	_clear(ROOT)
	return problem


func test_delete_one_also_clears_a_stray_file_and_a_listed_file_that_is_gone() -> String:
	var store: RemarkStore = _store(3)
	_put(ROOT, "remark_009_20261221T000000Z.png")
	DirAccess.remove_absolute(ROOT.path_join(store.records[2].clip))
	if store.delete_one(0) != "":
		return "delete one failed: %s" % store.error
	if store.records[1].clip != "" or store.records[1].clip_note != RemarkStore.MISSING_NOTE:
		return "the remark whose clip was gone still names '%s' (%s)" % [store.records[1].clip,
				store.records[1].clip_note]
	var problem: String = _disagreement(store)
	_clear(ROOT)
	return problem


func test_a_delete_that_fails_half_way_lists_only_what_is_still_there() -> String:
	var store: RemarkStore = _store(3)
	var stuck: String = store.records[1].picture
	var cleared_clip: String = store.records[1].clip
	store.remover = func(path: String) -> Error:
		if path.get_file() == stuck:
			return ERR_FILE_CANT_WRITE  # As a file the system will not let go of.
		return DirAccess.remove_absolute(path)
	var said: String = store.delete_one(1)
	if not said.contains(stuck):
		return "the failure does not name the stuck file: '%s'" % said
	if store.records.size() != 3 or store.records[1].picture != stuck:
		return "the remark with a stuck picture was not kept listed with it"
	if store.records[1].clip != "" or store.records[1].clip_note != RemarkStore.DELETED_NOTE \
			or FileAccess.file_exists(ROOT.path_join(cleared_clip)):
		return "the removed clip is still named: '%s' (%s)" % [store.records[1].clip, store.records[1].clip_note]
	var problem: String = _disagreement(store)
	if problem != "":
		return "after delete one: %s" % problem
	said = store.delete_all()
	if not said.contains(stuck) or store.records.size() != 1 or store.records[0].picture != stuck \
			or store.records[0].clip != "":
		return "delete all with a stuck file left %d remarks: '%s'" % [store.records.size(), said]
	if store.files_in_folder() != PackedStringArray([stuck]):
		return "delete all left %s" % [store.files_in_folder()]
	problem = _disagreement(store)
	_clear(ROOT)
	return "after delete all: %s" % problem if problem != "" else ""


func test_a_remark_being_made_keeps_its_files_through_a_delete() -> String:
	var store: RemarkStore = _store(2)
	var making: String = store.next_name("2026-12-21T08:00:00Z")
	_put(ROOT, making + RemarkStore.PICTURE_EXTENSION)  # Its picture is saved before it is listed.
	if store.delete_all() != "":
		return "delete all failed: %s" % store.error
	if not FileAccess.file_exists(ROOT.path_join(making + RemarkStore.PICTURE_EXTENSION)):
		return "the picture of the remark being made was removed"
	var record: RemarkRecord = RemarkRecord.new()
	record.time = "2026-12-21T08:00:00Z"
	record.picture = making + RemarkStore.PICTURE_EXTENSION
	store.add(record)
	var problem: String = _disagreement(store)
	_clear(ROOT)
	return problem


func test_a_name_reaching_outside_the_folder_is_never_removed() -> String:
	var store: RemarkStore = _store(1)
	var outside: String = ROOT + "_outside.png"
	_put(ROOT.get_base_dir(), outside.get_file())
	store.records[0].picture = "../" + outside.get_file()
	store.delete_all()
	var kept: bool = FileAccess.file_exists(outside)
	DirAccess.remove_absolute(outside)
	if not kept:
		return "a file outside the remarks folder was removed"
	var problem: String = _disagreement(store)
	_clear(ROOT)
	return problem


func test_a_bad_index_deletes_nothing() -> String:
	var store: RemarkStore = _store(2)
	var said: String = store.delete_one(5)
	var count: int = store.records.size()
	var files: int = store.files_in_folder().size()
	_clear(ROOT)
	if said == "" or count != 2 or files != 4:
		return "delete one of a missing remark said '%s' and left %d remarks, %d files" % [said, count, files]
	return ""
