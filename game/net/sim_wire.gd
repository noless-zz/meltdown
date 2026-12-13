class_name SimWire
extends RefCounted

## The whole state of a `Sim` as bytes, for a client that rejoins mid-run
## (#2303, MP-8): the host encodes its agreed sim and the client decodes it onto
## a sim it built the same way (same seed, level, rules and ships), then carries
## on in lockstep from that tick.
##
## It walks the same script variables `SimSnapshot` copies, so new core state
## travels without a change here. Objects become numbered entries and a second
## reference to one becomes its number, so shared links survive (a projectile
## and the robot that fired it). What `SimSnapshot` shares rather than copies
## is not all sent: the run's rules and phase marks are the receiver's own,
## and an object without a script stays whatever the receiver has in its place.
## Robot and weapon definitions are sent, because a level can scale them so two
## with one name differ; they are read-only, so a copy serves as well.
##
## The bytes hold no objects: `bytes_to_var` reads plain data only, and a
## script is created only from `res://core/`, so a bad packet cannot run code.
## No nodes, clock or randomness (ARC-1).

const _ALLOWED_SCRIPTS: String = "res://core/"
## Largest uncompressed state accepted, so a bad size field cannot make the
## receiver allocate gigabytes; a whole mine's state is far below it.
const MAX_RAW_BYTES: int = 16 * 1024 * 1024
## Tags of the wrapped values; a plain Dictionary never appears unwrapped.
const _ARRAY: String = "a"
const _DICTIONARY: String = "d"
const _OBJECT: String = "o"
const _REFERENCE: String = "r"
const _KEEP: String = "k"


## `sim` as compressed bytes.
static func encode(sim: Sim) -> PackedByteArray:
	var ids: Dictionary = {sim: 0}
	var values: Dictionary = {}
	for property: String in _properties(sim):
		values[property] = _encode(sim.get(property), ids)
	var raw: PackedByteArray = var_to_bytes(values)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(4)
	bytes.encode_u32(0, raw.size())
	bytes.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return bytes


## Puts the state in `bytes` on `into`, which must have been built like the
## sender's sim. Returns "" or what was wrong; on an error `into` may be half
## written and should be thrown away.
static func decode(bytes: PackedByteArray, into: Sim) -> String:
	if bytes.size() < 4:
		return "sim state is %d bytes, too short" % bytes.size()
	var size: int = bytes.decode_u32(0)
	if size > MAX_RAW_BYTES:
		return "sim state claims %d bytes, more than %d" % [size, MAX_RAW_BYTES]
	var raw: PackedByteArray = bytes.slice(4).decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		return "sim state did not decompress to %d bytes" % size
	var values: Variant = bytes_to_var(raw)
	if typeof(values) != TYPE_DICTIONARY:
		return "sim state is not a dictionary"
	var reader: _Reader = _Reader.new(into)
	for property: String in _properties(into):
		if not (values as Dictionary).has(property):
			return "sim state has no %s" % property
	for property: String in _properties(into):
		var value: Variant = reader.read(values[property], into.get(property))
		if not reader.error.is_empty():
			return "%s: %s" % [property, reader.error]
		into.set(property, value)
	return ""


static func _properties(sim: Sim) -> Array[String]:
	var names: Array[String] = []
	for entry: Dictionary in sim.get_property_list():
		if int(entry["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var property: String = entry["name"]
		if not SimSnapshot._DERIVED.has(property):
			names.append(property)
	return names


static func _encode(value: Variant, ids: Dictionary) -> Variant:
	match typeof(value):
		TYPE_OBJECT:
			return _encode_object(value as Object, ids)
		TYPE_ARRAY:
			var items: Array = []
			for item: Variant in value:
				items.append(_encode(item, ids))
			return {_ARRAY: items}
		TYPE_DICTIONARY:
			var pairs: Array = []
			var source: Dictionary = value
			for key: Variant in source:
				pairs.append([_encode(key, ids), _encode(source[key], ids)])
			return {_DICTIONARY: pairs}
		_:
			return value


static func _encode_object(source: Object, ids: Dictionary) -> Variant:
	if source == null:
		return null
	if ids.has(source):
		return {_REFERENCE: ids[source]}
	if source is SimRules:
		return {_KEEP: "rules"}
	if source is SimPhaseMarks:
		return {_KEEP: "phase_marks"}
	if source.get_script() == null:
		return {_KEEP: ""}
	var id: int = ids.size()
	ids[source] = id
	var fields: Dictionary = {}
	for property: String in SessionSnapshots.script_variables(source):
		fields[property] = _encode(source.get(property), ids)
	return {_OBJECT: id, "script": (source.get_script() as Script).resource_path, "fields": fields}


## Rebuilds values against templates from the receiving sim: a template gives
## an array or dictionary its element types and a shared object its stand-in.
class _Reader:
	extends RefCounted
	var error: String = ""
	var _objects: Dictionary[int, Object] = {}

	func _init(into: Sim) -> void:
		_objects[0] = into

	func read(value: Variant, template: Variant) -> Variant:
		if not error.is_empty():
			return null
		if typeof(value) != TYPE_DICTIONARY:
			return value
		var wrapped: Dictionary = value
		if wrapped.has(_ARRAY):
			return _read_array(wrapped[_ARRAY], template)
		if wrapped.has(_DICTIONARY):
			return _read_dictionary(wrapped[_DICTIONARY], template)
		if wrapped.has(_REFERENCE):
			var id: int = wrapped[_REFERENCE]
			if not _objects.has(id):
				error = "reference to object %d before it was sent" % id
				return null
			return _objects[id]
		if wrapped.has(_KEEP):
			# The run's rules and phase marks are the receiver's own; an
			# object without a script stays whatever the receiver has there.
			var kept: String = wrapped[_KEEP]
			return _objects[0].get(kept) if not kept.is_empty() else template
		if wrapped.has(_OBJECT):
			return _read_object(wrapped)
		error = "unknown entry %s" % str(wrapped.keys())
		return null

	func _read_array(items: Array, template: Variant) -> Array:
		var array: Array = (template as Array).duplicate(false) if template is Array else []
		var old: Array = template if template is Array else []
		array.clear()
		for i: int in items.size():
			array.append(read(items[i], old[i] if i < old.size() else null))
		return array

	func _read_dictionary(pairs: Array, template: Variant) -> Dictionary:
		var dictionary: Dictionary = (template as Dictionary).duplicate(false) \
				if template is Dictionary else {}
		var old: Dictionary = template if template is Dictionary else {}
		dictionary.clear()
		for pair: Array in pairs:
			var key: Variant = read(pair[0], null)
			dictionary[key] = read(pair[1], old.get(key) if typeof(key) != TYPE_OBJECT else null)
		return dictionary

	func _read_object(wrapped: Dictionary) -> Object:
		if _objects.has(int(wrapped[_OBJECT])):
			error = "object %d sent twice" % int(wrapped[_OBJECT])
			return null
		var path: String = wrapped.get("script", "")
		# `load` simplifies the path, so `res://core/../x.gd` would leave core/.
		if not path.begins_with(SimWire._ALLOWED_SCRIPTS) or not path.ends_with(".gd") \
				or path.contains("..") or path.simplify_path() != path:
			error = "object of script %s is not core state" % path
			return null
		var script: Script = load(path) as Script
		if script == null:
			error = "script %s did not load" % path
			return null
		var fields: Dictionary = wrapped["fields"]
		var object: Object = null
		if script == RobotState:
			# Its constructor needs its definition.
			object = RobotState.new(read(fields.get("def"), null) as RobotDef)
		else:
			object = script.new()
		if not object is RefCounted:
			error = "object of script %s is not RefCounted" % path
			return null
		_objects[int(wrapped[_OBJECT])] = object
		for property: String in fields:
			if object is RobotState and property == "def":
				continue
			if not property in object:
				error = "%s has no %s" % [path, property]
				return null
			object.set(property, read(fields[property], object.get(property)))
		return object
