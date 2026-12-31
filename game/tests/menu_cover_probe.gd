extends SceneTree

## Run by `test_dev_menu_cover_shaft.gd` in a process of its own, since the unit tests
## have no scene tree and only a running one tells the cover of new nodes (#3302). Over
## a co-op shaft panel with the menu open, frames pass and then two votes come in.
## Prints `COVER_LINE` and "" or what is wrong.

const COVER_LINE: String = "menu cover:"
const RUN_SEED: int = 12345
const FRAME: float = 1.0 / 60.0

var _rig: Node3D = Node3D.new()
var _menu: DevMenu = DevMenu.new()
var _choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
var _host: CoopRun = CoopRun.new(RUN_SEED, true)


func _initialize() -> void:
	await process_frame  # Only then is the root itself in the tree, as it is in the game.
	root.add_child(_rig)
	var camera: Node3D = Node3D.new()
	camera.name = "Camera"
	_rig.add_child(camera)
	_rig.add_child(_menu)
	_choice.attach(_rig)
	_choice.dig = null
	_choice.sounds.enabled = false
	_choice.open(_host, {})
	_panel_frame()
	_menu.model.place = DevMenuPlaces.SHAFT
	_menu.place(Transform3D.IDENTITY)
	_menu.open("")
	for frame: int in 3:
		_frame()
		await process_frame
	print("%s %s" % [COVER_LINE, await _problem()])
	_menu.close()
	_rig.free()
	quit()


func _problem() -> String:
	var early: String = AcceptanceMenuCovers.problem(_menu)
	if early != "":
		return "before any vote %s" % early
	var kinds: Array[String] = _choice.model.kinds
	if not _choice.panel.votes().chips_on(1).is_empty():
		return "a vote stands before one was cast"
	for ship: int in [1, 2] as Array[int]:
		_host.take_vote(ship, _host.state.level_index, kinds[1])
	_host.count_votes([0, 1, 2], 1000)
	_frame()
	await process_frame
	if _choice.panel.votes().chips_on(1).size() != 2:
		return "%d votes stand on the middle card, not 2" % _choice.panel.votes().chips_on(1).size()
	return AcceptanceMenuCovers.problem(_menu)


## A frame in the scene's order: menu, panel, cover.
func _frame() -> void:
	_menu.update({})
	_panel_frame()
	_menu.cover_behind()


func _panel_frame() -> void:
	_choice.update(_host, false, Transform3D.IDENTITY, true, FRAME)
