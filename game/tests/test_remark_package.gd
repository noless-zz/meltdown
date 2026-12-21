extends RefCounted

## The remark package (#2832, part 3 of #2802, DEV-7, ARC-3): one zip holding
## `remarks.json` and every clip and picture it lists, byte for byte and nothing
## else, in its own folder, named with the date and build, only the newest kept;
## packing reads the remarks folder and changes nothing in it.

const ROOT: String = "user://test_remark_package"
const REMARKS: String = ROOT + "/remarks"
const PACKAGES: String = ROOT + "/packages"
const BUILD: String = "0123abcdef4567890123abcdef4567890123abcd"
const TIME: Dictionary = {"year": 2026, "month": 12, "day": 21, "hour": 7, "minute": 5, "second": 9}


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for sub: String in DirAccess.get_directories_at(folder):
		_clear(folder.path_join(sub))
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _bytes(seed_value: int, size: int) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size)
	for index: int in size:
		bytes[index] = (seed_value * 31 + index * 7) % 256
	return bytes


func _put(file: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(REMARKS)
	var handle: FileAccess = FileAccess.open(REMARKS.path_join(file), FileAccess.WRITE)
	handle.store_buffer(bytes)
	handle.close()


## A store with `count` remarks, each with a clip and a picture on disk.
func _store(count: int) -> RemarkStore:
	_clear(ROOT)
	var store: RemarkStore = RemarkStore.new(REMARKS)
	for index: int in count:
		var record: RemarkRecord = RemarkRecord.new()
		record.time = "2026-12-21T07:0%d:00Z" % index
		var base: String = store.next_name(record.time)
		record.clip = base + RemarkStore.CLIP_EXTENSION
		record.picture = base + RemarkStore.PICTURE_EXTENSION
		record.place = "mine"
		record.build = BUILD
		_put(record.clip, _bytes(index * 2, 3000 + index))
		_put(record.picture, _bytes(index * 2 + 1, 1200 + index))
		store.add(record)
	return store


## Every file in `folder` and its bytes.
func _snapshot(folder: String) -> Dictionary:
	var files: Dictionary = {}
	for file: String in DirAccess.get_files_at(folder):
		files[file] = FileAccess.get_file_as_bytes(folder.path_join(file))
	return files


## The zip's files and their bytes, or a String saying why it could not be read.
func _unpack(zip_path: String) -> Variant:
	var reader: ZIPReader = ZIPReader.new()
	if reader.open(zip_path) != OK:
		return "cannot open %s" % zip_path
	var files: Dictionary = {}
	for file: String in reader.get_files():
		files[file] = reader.read_file(file)
	reader.close()
	return files


func test_the_zip_holds_the_list_and_every_listed_file_byte_for_byte_and_nothing_else() -> String:
	var store: RemarkStore = _store(2)
	_put("stray.txt", _bytes(99, 50))
	var expected: Dictionary = _snapshot(REMARKS)
	expected.erase("stray.txt")
	var package: RemarkPackage = RemarkPackage.new(PACKAGES)
	var made: String = package.make(store, BUILD, TIME)
	if made == "" or package.reason != "":
		return "no package: %s" % package.reason
	var unpacked: Variant = _unpack(made)
	_clear(ROOT)
	if unpacked is String:
		return unpacked
	if expected.size() != 5:
		return "the test store has %d files, expected 5" % expected.size()
	if (unpacked as Dictionary).keys().size() != expected.size():
		return "packed %s, expected %s" % [(unpacked as Dictionary).keys(), expected.keys()]
	for file: String in expected:
		if not (unpacked as Dictionary).has(file):
			return "%s is not in the package" % file
		if unpacked[file] != expected[file]:
			return "%s differs from the remarks folder's copy" % file
	if package.packed[0] != RemarkStore.LIST_FILE or package.packed.size() != 5 or not package.missing.is_empty():
		return "packed %s, missing %s" % [package.packed, package.missing]
	return ""


func test_the_name_has_the_date_and_the_build_and_the_folder_is_its_own() -> String:
	var name: String = RemarkPackage.file_name(TIME, BUILD)
	if name != "meltdown-remarks-20261221-0705-0123abc.zip":
		return "named %s" % name
	if RemarkPackage.file_name(TIME, "") != "meltdown-remarks-20261221-0705-unknown.zip":
		return "an unknown build is named %s" % RemarkPackage.file_name(TIME, "")
	if RemarkPackage.short_build("ab/..\\cd") != "ab----c":
		return "a build with path characters gives %s" % RemarkPackage.short_build("ab/..\\cd")
	var remarks_folder: String = RemarkRules.FALLBACK["folder"]
	var folder: String = RemarkPackage.DEFAULT_FOLDER
	if not folder.begins_with("user://") or folder.begins_with(remarks_folder + "/") \
			or folder == remarks_folder or remarks_folder.begins_with(folder + "/"):
		return "the package folder %s is not apart from the remarks folder %s" % [folder, remarks_folder]
	if RemarkRules.new().folder != remarks_folder:
		return "the shipped remarks folder moved; check the package folder is still apart"
	var store: RemarkStore = _store(1)
	var package: RemarkPackage = RemarkPackage.new(PACKAGES)
	var made: String = package.make(store, BUILD, TIME)
	var in_remarks: bool = DirAccess.get_files_at(REMARKS).has(name)
	_clear(ROOT)
	if made != PACKAGES.path_join(name):
		return "made %s" % made
	if in_remarks:
		return "the package was written into the remarks folder"
	return ""


func test_a_missing_file_is_left_out_and_named_and_the_package_is_still_made() -> String:
	var store: RemarkStore = _store(2)
	var gone: String = store.records[1].clip
	DirAccess.remove_absolute(REMARKS.path_join(gone))
	var package: RemarkPackage = RemarkPackage.new(PACKAGES)
	var made: String = package.make(store, BUILD, TIME)
	var unpacked: Variant = _unpack(made) if made != "" else "no package: %s" % package.reason
	_clear(ROOT)
	if unpacked is String:
		return unpacked
	if package.missing != PackedStringArray([gone]):
		return "missing %s, expected %s" % [package.missing, gone]
	if (unpacked as Dictionary).has(gone) or (unpacked as Dictionary).size() != 4:
		return "packed %s" % [(unpacked as Dictionary).keys()]
	return ""


func test_a_name_reaching_outside_the_remarks_folder_is_never_packed() -> String:
	var store: RemarkStore = _store(1)
	var outside: FileAccess = FileAccess.open(ROOT.path_join("secret.txt"), FileAccess.WRITE)
	outside.store_string("not a remark")
	outside.close()
	var record: RemarkRecord = RemarkRecord.new()
	record.time = "2026-12-21T07:09:00Z"
	record.clip = "../secret.txt"
	store.add(record)
	var package: RemarkPackage = RemarkPackage.new(PACKAGES)
	var made: String = package.make(store, BUILD, TIME)
	var unpacked: Variant = _unpack(made) if made != "" else "no package: %s" % package.reason
	_clear(ROOT)
	if unpacked is String:
		return unpacked
	if not package.missing.has("../secret.txt") or (unpacked as Dictionary).size() != 3:
		return "packed %s, missing %s" % [(unpacked as Dictionary).keys(), package.missing]
	return ""


func test_no_remarks_makes_no_package_and_gives_a_reason() -> String:
	_clear(ROOT)
	var package: RemarkPackage = RemarkPackage.new(PACKAGES)
	if package.make(RemarkStore.new(REMARKS), BUILD, TIME) != "" or package.reason == "":
		return "a package was made with no remark list"
	DirAccess.make_dir_recursive_absolute(REMARKS)
	var list: FileAccess = FileAccess.open(REMARKS.path_join(RemarkStore.LIST_FILE), FileAccess.WRITE)
	list.store_string(JSON.stringify({"version": RemarkStore.VERSION, "remarks": []}))
	list.close()
	var made: String = package.make(RemarkStore.new(REMARKS), BUILD, TIME)
	var packages: bool = DirAccess.dir_exists_absolute(PACKAGES) and not DirAccess.get_files_at(PACKAGES).is_empty()
	_clear(ROOT)
	if made != "" or package.reason != RemarkPackage.NO_REMARKS or packages:
		return "an empty list made '%s' (%s)" % [made, package.reason]
	return ""


func test_a_new_package_removes_the_older_one() -> String:
	var store: RemarkStore = _store(1)
	var package: RemarkPackage = RemarkPackage.new(PACKAGES)
	var first: String = package.make(store, BUILD, TIME)
	var later: Dictionary = TIME.duplicate()
	later["minute"] = 40
	var other: FileAccess = FileAccess.open(PACKAGES.path_join("notes.txt"), FileAccess.WRITE)
	other.store_string("not a package")
	other.close()
	var second: String = package.make(store, BUILD, later)
	var left: PackedStringArray = DirAccess.get_files_at(PACKAGES)
	_clear(ROOT)
	if first == "" or second == "" or first == second:
		return "made %s then %s" % [first, second]
	if left != PackedStringArray(["meltdown-remarks-20261221-0740-0123abc.zip", "notes.txt"]):
		return "the package folder holds %s" % [left]
	return ""


func test_packing_changes_nothing_in_the_store_or_its_folder() -> String:
	var store: RemarkStore = _store(3)
	var before: Dictionary = _snapshot(REMARKS)
	var records_before: Array = []
	for record: RemarkRecord in store.records:
		records_before.append(record.to_dict())
	var package: RemarkPackage = RemarkPackage.new(PACKAGES)
	var made: String = package.make(store, BUILD, TIME)
	var after: Dictionary = _snapshot(REMARKS)
	var records_after: Array = []
	for record: RemarkRecord in store.records:
		records_after.append(record.to_dict())
	_clear(ROOT)
	if made == "":
		return "no package: %s" % package.reason
	if before != after:
		return "the remarks folder changed: %s then %s" % [before.keys(), after.keys()]
	if records_before != records_after or store.folder != REMARKS or store.error != "":
		return "the store changed"
	return ""


func test_the_package_touches_no_simulation_and_no_network() -> String:
	var source: String = FileAccess.get_file_as_string("res://xr/remark_package.gd")
	for word: String in ["Sim.", "Simulation", "HTTPRequest", "HTTPClient", "StreamPeer", "PacketPeer",
			"ENet", "WebSocket", "OS.shell_open", "OS.execute"]:
		if source.contains(word):
			return "remark_package.gd uses %s" % word
	return ""
