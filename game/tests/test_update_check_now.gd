extends RefCounted

## The dev menu's Check for updates entry (DEV-8, PLT-1): it asks GitHub now,
## the same request the game sends at start, and its row says what came back:
## "checking..." while out, up to date, or why the check failed, in words the
## pilot can act on. The start-up check's answer shows there too, so a check
## that failed silently at start can be read. A found build turns the row into
## the Update entry. Fakes stand in for GitHub; no test reaches the network.

const FIXTURE: String = "res://tests/fixtures/main_latest_release.json"
const RELEASE_COMMIT: String = "e1b0a77b6477cc25b84e96bf7e7aefdcc6c27ee5"
const OTHER_COMMIT: String = "0123456789abcdef0123456789abcdef01234567"


## A wiring whose build is `running_commit`, answered by `transport`; its
## start-up check has gone out, as in the game.
static func _wired(transport: FakeUpdateTransport, running_commit: String,
		allowed: bool = true) -> UpdateWiring:
	var settings: UpdateSettings = UpdateSettings.new()
	settings.enabled = true
	var running: BuildInfo = BuildInfo.new()
	running.commit = running_commit
	if transport.body == "":
		transport.body = FileAccess.get_file_as_string(FIXTURE)
	var wiring: UpdateWiring = UpdateWiring.new()
	wiring.attach_with(null, UpdateRequest.new(settings, transport, running, allowed))
	return wiring


static func _index(model: DevMenuModel, kind: String) -> int:
	for index: int in model.spec.entries.size():
		if str(model.spec.entries[index]["kind"]) == kind:
			return index
	return -1


static func _done(wiring: UpdateWiring) -> void:
	wiring.notice.free()


func test_a_check_finding_a_newer_build_names_it() -> String:
	var transport: FakeUpdateTransport = FakeUpdateTransport.new()
	var wiring: UpdateWiring = _wired(transport, OTHER_COMMIT)
	var asked: bool = wiring.check_now()
	var words: String = wiring.check_words()
	var waiting: String = wiring.waiting_version()
	_done(wiring)
	if not asked or transport.urls.size() != 2:  # The start-up check, then the asked one.
		return "start and choice sent %d requests (asked %s)" % [transport.urls.size(), asked]
	if words != UpdateRequest.SHORT_AVAILABLE % "e1b0a77" or waiting != "e1b0a77":
		return "the row says '%s' and the waiting build is '%s'" % [words, waiting]
	return ""


func test_a_check_on_the_latest_build_says_up_to_date() -> String:
	var wiring: UpdateWiring = _wired(FakeUpdateTransport.new(), RELEASE_COMMIT)
	wiring.check_now()
	var words: String = wiring.check_words()
	var waiting: String = wiring.waiting_version()
	_done(wiring)
	if words != UpdateRequest.SHORT_UP_TO_DATE % "e1b0a77" or waiting != "":
		return "the row says '%s' with '%s' waiting" % [words, waiting]
	return ""


func test_a_failed_check_says_why_in_words() -> String:
	var cases: Dictionary[int, String] = {
		HTTPRequest.RESULT_CANT_RESOLVE: "no network or DNS",
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: "headset's clock",
		HTTPRequest.RESULT_CANT_CONNECT: "could not connect",
	}
	for result: int in cases:
		var transport: FakeUpdateTransport = FakeUpdateTransport.new()
		transport.result = result
		var wiring: UpdateWiring = _wired(transport, OTHER_COMMIT)
		wiring.check_now()
		var words: String = wiring.check_words()
		_done(wiring)
		if not words.begins_with("failed, ") or not words.contains(cases[result]) \
				or not words.contains("result %d" % result):
			return "result %d reads '%s'" % [result, words]
	var refused: FakeUpdateTransport = FakeUpdateTransport.new()
	refused.http_code = 403
	var http: UpdateWiring = _wired(refused, OTHER_COMMIT)
	http.check_now()
	var http_words: String = http.check_words()
	_done(http)
	if not http_words.contains("HTTP 403"):
		return "a refused request reads '%s'" % http_words
	return ""


func test_while_a_check_is_out_the_row_says_checking_and_a_second_choice_sends_nothing() -> String:
	var transport: FakeUpdateTransport = FakeUpdateTransport.new()
	transport.deferred = true
	var wiring: UpdateWiring = _wired(transport, RELEASE_COMMIT)
	var at_start: String = wiring.check_words()
	var while_start: bool = wiring.check_now()  # The start-up check is still out.
	transport.answer()
	var first: bool = wiring.check_now()
	var second: bool = wiring.check_now()
	var during: String = wiring.check_words()
	transport.answer()
	var after: String = wiring.check_words()
	_done(wiring)
	if at_start != UpdateRequest.CHECKING_TEXT or while_start:
		return "during the start-up check the row read '%s' and a choice asked %s" % [at_start, while_start]
	if not first or second or transport.urls.size() != 2:
		return "two choices sent %d requests (%s, %s)" % [transport.urls.size(), first, second]
	if during != UpdateRequest.CHECKING_TEXT or not after.begins_with("up to date"):
		return "the row read '%s' then '%s'" % [during, after]
	return ""


func test_the_start_up_check_answer_shows_on_the_row() -> String:
	var transport: FakeUpdateTransport = FakeUpdateTransport.new()
	transport.result = HTTPRequest.RESULT_CANT_RESOLVE
	var wiring: UpdateWiring = _wired(transport, OTHER_COMMIT)
	var words: String = wiring.check_words()
	_done(wiring)
	return "" if words.contains("no network") else "after a silent start-up failure the row says '%s'" % words


func test_a_build_that_may_not_check_neither_shows_the_entry_nor_asks() -> String:
	var transport: FakeUpdateTransport = FakeUpdateTransport.new()
	var wiring: UpdateWiring = _wired(transport, OTHER_COMMIT, false)
	var may: bool = wiring.may_check()
	var words: String = wiring.check_words()
	var asked: bool = wiring.check_now()
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	var entry: DevMenuCheckUpdate = DevMenuCheckUpdate.new()
	entry.update = wiring
	entry.show_on(model)
	_done(wiring)
	if may or asked or not transport.urls.is_empty() or model.check_shown or words != "":
		return "may %s, asked %s, %d requests, shown %s, words '%s'" % [may, asked,
			transport.urls.size(), model.check_shown, words]
	return ""


func test_the_row_shows_until_a_build_waits_then_update_takes_its_place() -> String:
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	var wiring: UpdateWiring = _wired(FakeUpdateTransport.new(), OTHER_COMMIT)
	var entry: DevMenuCheckUpdate = DevMenuCheckUpdate.new()
	entry.update = wiring
	entry.show_on(model)
	var index: int = _index(model, DevMenuSpec.KIND_CHECK_UPDATE)
	var before: bool = model.is_shown(index)
	entry.choose(DevMenuModel.CHECK_UPDATE)
	entry.follow(model)
	model.set_update(wiring.waiting_version(), false)
	var after: bool = model.is_shown(index)
	var update_shown: bool = model.is_shown(_index(model, DevMenuSpec.KIND_UPDATE))
	_done(wiring)
	if not before or after or not update_shown or entry.closes:
		return "check row shown %s then %s, update shown %s, closes %s" % [before, after, update_shown, entry.closes]
	return ""
