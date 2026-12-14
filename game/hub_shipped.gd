class_name HubShipped
extends RefCounted

## The home base's shipped data, read once and kept (#2262, PRF-2, CRW-2): the
## hub file, the part and weapon facts with where each component comes from,
## and the upgrade tree and component list of a `res://` folder. Reading and
## parsing them took about 5 ms of the hub opening's first frame headless
## (about 10 ms on the headset), every time the base opened. They are the
## game's own files, which never change while it runs, so `warm` reads them
## when the scene is put together and every opening after that takes them
## from here.
##
## What is kept is shared by every opening and must be read only: the hub's
## model reads them and changes the profile and the fitting, never these. A
## folder outside `res://` (a test's scratch files) is read afresh each time.
## Nothing here touches nodes (MP-2) or comfort settings (ARC-3).

## How many times each kind was read from its files, so a test can show that
## a second opening reads nothing.
static var reads: Dictionary[String, int] = {}

static var _config: HubConfig
static var _parts: HubPartInfo
static var _trees: Dictionary[String, UpgradeTree] = {}
static var _components: Dictionary[String, ComponentList] = {}


## Reads everything the hub opening needs from the shipped folders, so the
## first opening reads nothing either. Called once the scene is built.
static func warm() -> void:
	config()
	parts()
	tree(UpgradeTree.UPGRADES_DIR)
	components(ComponentList.COMPONENTS_DIR)


## The shipped hub file (`HubConfig.load_shipped`), with its error if it is rejected.
static func config() -> HubConfig:
	if _config == null:
		_config = HubConfig.load_shipped()
		_count("config")
	return _config


## The part and weapon facts (`HubPartInfo.load_shipped`) with the components'
## sources (`ComponentSourcesFiles.load_shipped`).
static func parts() -> HubPartInfo:
	if _parts == null:
		_parts = HubPartInfo.load_shipped()
		_parts.sources = ComponentSourcesFiles.load_shipped().sources
		_count("parts")
	return _parts


## The upgrade tree of the files in `dir`; kept only for a `res://` folder.
static func tree(dir: String) -> UpgradeTree:
	if _trees.has(dir):
		return _trees[dir]
	var read: UpgradeTree = UpgradeTree.parse(RunShip.upgrade_texts(dir))
	_count("tree")
	if _keeps(dir):
		_trees[dir] = read
	return read


## The component list of the files in `dir`; kept only for a `res://` folder.
static func components(dir: String) -> ComponentList:
	if _components.has(dir):
		return _components[dir]
	var read: ComponentList = ComponentList.parse(RunShip.upgrade_texts(dir))
	_count("components")
	if _keeps(dir):
		_components[dir] = read
	return read


## Drops everything kept, so the next call reads the files again (for tests).
static func forget() -> void:
	_config = null
	_parts = null
	_trees.clear()
	_components.clear()


static func _keeps(dir: String) -> bool:
	return dir.begins_with("res://")


static func _count(kind: String) -> void:
	reads[kind] = reads.get(kind, 0) + 1
