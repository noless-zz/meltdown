class_name DevMenuRemarksPage
extends DevMenuText

## The dev menu's Remarks page (#2831, part 2 of #2802, DEV-7): the owner sees
## his remarks in the headset, plays one, looks at its picture and deletes one
## or all. `DevMenu` hangs it under itself and, while it shows, hands it the
## menu's named actions instead of its own rows; Back on the list returns to the
## menu. It draws on a plate of its own in the menu's look, at the menu's place.
##
## What it shows and what a press does is `DevMenuRemarksModel`. A remark shown
## large has its picture on a quad beside the words and its clip played once
## through a plain `AudioStreamPlayer`, not placed in space. The remarks are the
## scene's own `RemarkStore` (`store_of`), so a remark made while the page is
## open shows on it, and one deleted here is never written back by the next
## remark. The WhatsApp row packs every remark and hands the zip to another app
## (`DevMenuRemarksShare`, #2904). "Send to phone" offers every remark as one zip on the home Wi-Fi
## (`RemarkSend`, #2833) while the page shows it: Back, or the page closing,
## stops it. The row the aiming hand points at is highlighted by the menu's own
## pointing (`DevMenuPointing`, #2871). View only: nothing here touches the simulation (ARC-3, MP-2).

const NODE_NAME: String = "RemarksPage"
const LINE_PREFIX: String = "RemarkLine"
const PICTURE_NAME: String = "RemarkPicture"
const PLAYER_NAME: String = "RemarkClip"
## Where the words start, left of the menu's origin, and the picture's width beside them.
const TEXT_X_M: float = -0.34
const PICTURE_W_M: float = 0.42
## Lines above the rows: the title and up to two notes on the remark shown.
const HEAD_LINES: int = 3

var model: DevMenuRemarksModel
## Returns the scene's `RemarkStore`; unset, the page keeps one of its own on
## `RemarkRules`' folder.
var store_of: Callable = Callable()
## The picture shown and the clip played last, by path, for tests and the acceptance step.
var picture_path: String = ""
var clip_path: String = ""
## Sends the package to the phone; its rules name the Send row.
var send: RemarkSend = RemarkSend.new()
## Seconds on a steady clock, for the send's time limit; unset, the engine's ticks. A test sets it.
var clock: Callable = Callable()

## How far across a row reaches (left, right), for pointing at it: the words and
## their margin, never a remark's picture.
var rows_span: Vector2 = Vector2.ZERO

var _lines: Array[Label3D] = []
## The shown line that is the first row; those above it are the head.
var _head: int = 0
var _plate: MeshInstance3D
var _picture: MeshInstance3D
var _player: AudioStreamPlayer
var _own_store: RemarkStore = null


func _init(spec: DevMenuSpec) -> void:
	name = NODE_NAME
	model = DevMenuRemarksModel.new(spec)
	model.send_text = send.rules.text("send_text")
	_plate = DevMenuLook.rect(Vector2.ONE, Vector3(0.0, 0.0, DevMenuLook.PLATE_Z_M),
		DevMenuLook.PLATE_COLOR, 0, LAYERS)
	_plate.material_override = DevMenuLook.material(DevMenuLook.PLATE_COLOR, DevMenuLook.PLATE_PRIORITY)
	add_child(_plate)
	for index: int in HEAD_LINES + spec.max_rows_visible:
		var line: Label3D = make_label("%s%d" % [LINE_PREFIX, index])
		add_child(line)
		_lines.append(line)
	_picture = MeshInstance3D.new()
	_picture.name = PICTURE_NAME
	_picture.mesh = QuadMesh.new()
	_picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_picture.layers = LAYERS
	_picture.visible = false
	add_child(_picture)
	_player = AudioStreamPlayer.new()
	_player.name = PLAYER_NAME
	add_child(_player)
	visible = false


## Shows the list. `held` is what is held as it opens (the confirm that chose it).
func open(held: Dictionary = {}) -> void:
	model.open(store(), held)
	_show_remark(null)
	visible = true
	refresh()


## Hides the page, stops a clip still playing and stops sending.
func close() -> void:
	visible = false
	_show_remark(null)
	send.stop("the page closed")


## The remarks the page shows: the scene's, or its own once loaded.
func store() -> RemarkStore:
	if store_of.is_valid():
		var given: RemarkStore = store_of.call() as RemarkStore
		if given != null:
			return given
	if _own_store == null:
		_own_store = RemarkStore.new(RemarkRules.new().folder)
		_own_store.load_list()
	return _own_store


## One frame of the menu's named actions while open. Returns true when Back
## on the list leaves the page for the menu.
func update(held: Dictionary) -> bool:
	if not visible:
		return false
	var now: RemarkStore = store()
	if now != model.store:
		send.stop("the remarks were swapped")
		model.open(now, held)  # The scene's store was swapped: start over on its list.
	var result: String = model.press(held)
	match result:
		DevMenuRemarksModel.SEND:
			send.start(model.store, _build(), _now())
		DevMenuRemarksModel.SHARE:
			model.share.press(model.store, _build(), send.package)
		DevMenuRemarksModel.STOP:
			send.stop("Back")
		DevMenuRemarksModel.SHOW:
			_show_remark(model.shown_record())
		DevMenuRemarksModel.DELETED:
			_show_remark(null)
			if model.error != "":
				push_warning("Meltdown: remarks page: %s" % model.error)
		DevMenuRemarksModel.LEAVE:
			close()
			return true
	if model.showing < 0 and _picture.visible:
		_show_remark(null)  # Back from a remark to the list.
	if model.sending:
		send.update(_now())
	refresh()
	return false


func _now() -> float:
	return float(clock.call()) if clock.is_valid() else Time.get_ticks_msec() / 1000.0


## The build of the newest remark, which names the package; "" without one.
func _build() -> String:
	return model.store.records.back().build if model.count() > 0 else ""


## The text of each shown line, top to bottom, for tests and logs.
func texts() -> Array[String]:
	var shown: Array[String] = []
	for line: Label3D in _lines:
		if line.visible:
			shown.append(line.text)
	return shown


## The clip loaded to play, or null, for tests: played once where the page is in the tree.
func clip() -> AudioStreamWAV:
	return _player.stream as AudioStreamWAV


## The height of each row on screen in the page's space, top to bottom.
func row_heights() -> Array[float]:
	var heights: Array[float] = []
	for index: int in range(_head, _lines.size()):
		if _lines[index].visible:
			heights.append(_lines[index].position.y)
	return heights


## Draws what the model shows now.
func refresh() -> void:
	var words: Array[String] = [model.title()]
	words.append_array(send.lines(_now()) if model.sending else model.detail_lines())
	_head = words.size()
	var rows: Array[int] = model.visible_rows(_lines.size() - HEAD_LINES)
	for row_id: int in rows:
		var chosen: bool = row_id == model.row()
		words.append(("> %s" if chosen else "%s") % model.row_text(row_id))
	# Lines that come under the list's title push the title up, not the rows down: a
	# still hand would then point at another row than the one it just pressed (#2904).
	var lift: float = (_head - 1) * LINE_PITCH * 0.5 if model.showing < 0 and not model.sending else 0.0
	var top: float = (words.size() - 1) * LINE_PITCH * 0.5 + lift
	var right: float = TEXT_X_M
	for index: int in _lines.size():
		var line: Label3D = _lines[index]
		line.visible = index < words.size()
		if not line.visible:
			continue
		line.position = Vector3(TEXT_X_M, top - index * LINE_PITCH, DevMenuLook.TEXT_Z_M)
		if line.text != words[index]:
			line.text = words[index]  # Label3D rebuilds its glyphs on every assignment.
		var chosen: bool = index >= _head and rows[index - _head] == model.row()
		line.modulate = SELECTED_COLOR if chosen else TEXT_COLOR
		right = maxf(right, TEXT_X_M + DevMenuLook.text_width_m(words[index], FONT, PIXEL_SIZE))
	rows_span = Vector2(TEXT_X_M - DevMenuLook.PAD_M,
		right + (DevMenuLook.GAP_M if _picture.visible else DevMenuLook.PAD_M))
	var half_h: float = (words.size() - 1) * LINE_PITCH * 0.5 + LINE_PITCH * 0.5
	if _picture.visible:  # Beside the words, however long they run.
		_picture.position = Vector3(right + DevMenuLook.GAP_M + PICTURE_W_M * 0.5, 0.0, DevMenuLook.TEXT_Z_M * 0.5)
		right = _picture.position.x + PICTURE_W_M * 0.5
		half_h = maxf(half_h, (_picture.mesh as QuadMesh).size.y * 0.5)
	var pad: float = DevMenuLook.PAD_M
	var left: float = TEXT_X_M - pad
	_plate.scale = Vector3(right + pad - left, half_h * 2.0 + pad * 2.0, 1.0)
	_plate.position = Vector3((left + right + pad) * 0.5, lift, DevMenuLook.PLATE_Z_M)


## Shows `record`'s picture beside the words and plays its clip once; null
## hides the picture and stops the clip.
func _show_remark(record: RemarkRecord) -> void:
	_player.stop()
	_player.stream = null
	_picture.visible = false
	picture_path = ""
	clip_path = ""
	if record == null:
		return
	var folder: String = model.store.folder
	if record.picture != "":
		var image: Image = Image.load_from_file(folder.path_join(record.picture)) \
				if FileAccess.file_exists(folder.path_join(record.picture)) else null
		if image != null and not image.is_empty():
			var quad: QuadMesh = _picture.mesh as QuadMesh
			quad.size = Vector2(PICTURE_W_M, PICTURE_W_M * image.get_height() / maxf(image.get_width(), 1.0))
			var look: StandardMaterial3D = DevMenuLook.material(Color.WHITE, DevMenuLook.PLATE_PRIORITY + 1).duplicate()
			look.albedo_texture = ImageTexture.create_from_image(image)
			_picture.material_override = look
			_picture.visible = true
			picture_path = folder.path_join(record.picture)
	if record.clip != "" and FileAccess.file_exists(folder.path_join(record.clip)):
		var clip: AudioStreamWAV = AudioStreamWAV.load_from_file(folder.path_join(record.clip))
		if clip != null:
			clip.loop_mode = AudioStreamWAV.LOOP_DISABLED  # Once, not over and over.
			_player.stream = clip
			clip_path = folder.path_join(record.clip)
			if _player.is_inside_tree():
				_player.play()
