extends "res://tests/hub_story_checks.gd"

## The miners' stories in a hall full of miners, some of them walking (#2939;
## CRW-5, CMF-8, PRF-1): the wall hides them, a sweep of the hand shows nothing,
## a walker's sign goes with him, and among a thousand the right miner is found in
## time. What a story looks like is `test_hub_stories.gd`'s.


func test_nothing_shows_through_the_wall() -> String:
	_make(1000)
	var problem: String = ""
	var places: HubPlaces = HubPlaces.load_for(_room.spec)
	for p: int in places.places.size():
		var eye: Vector3 = places.eye(p).origin
		for i: int in range(0, 1000, 7):
			_stories.hide()
			var hand: Vector3 = eye + Vector3(0.0, -0.3, 0.0)
			_rest(_look(eye, _stories.finder.chest(i)), _look(hand, _stories.finder.chest(i)), 0.3)
			if _stories.sign.visible and not _stories.finder.sight.clear(hand, _stories.finder.chest(_stories.shown), HubTavernFinder.BODY_M) and problem == "":
				problem = "from %s the wall does not hide miner %d" % [places.places[p]["station"], _stories.shown]
			if _stories.sign.visible and problem == "":
				problem = _sign_problem(eye)
	return _done(problem)


func test_a_sweep_over_the_crowd_shows_nothing() -> String:
	_make(1000)
	var eye: Vector3 = Vector3(-3.3, 0.0, 0.7)
	for i: int in 60:  # Half round in 0.8 s.
		var facing: Vector3 = Vector3.LEFT.rotated(Vector3.UP, deg_to_rad(float(i) * 3.0 - 90.0))
		_stories.follow(_look(eye, eye + Vector3.RIGHT), _look(eye, eye + facing), FRAME)
		if _stories.sign.visible:
			return _done("a story shows in a sweep, at frame %d" % i)
	return _done("")


func test_a_walkers_sign_goes_with_him() -> String:
	_make(200)
	var crowd: HubTavernCrowd = _room.crowd
	var walker: HubTavernWalker = null
	var seat: Vector3 = Vector3.ZERO
	for i: int in 72 * 60:
		crowd.advance(FRAME, seat)
		for each: HubTavernWalker in crowd.walkers.list:
			if each.walking and each.way.size() > each.next + 3 and crowd.walkers.left[each.home] == 1:
				walker = each
		if walker != null:
			break
	if walker == null:
		return _done("nobody walks")
	var start: Vector2 = crowd.spots[walker.home]
	var eye: Vector3 = Vector3.ZERO
	for turn: int in 16:  # Somewhere 3 m off with nobody in between.
		var off: Vector2 = Vector2.from_angle(TAU * float(turn) / 16.0) * 3.0
		eye = Vector3(start.x + off.x, 0.0, start.y + off.y)
		if _stories.finder.sight.inside.has_point(eye) \
				and _stories.finder.pointed(eye, _stories.finder.chest(walker.home) - eye, eye, 8.0) == walker.home:
			break
	var first: Vector3 = Vector3.INF
	var last: Vector3 = Vector3.INF
	var jump: float = 0.0
	for i: int in 72:
		crowd.advance(FRAME, seat)
		_stories.follow(_look(eye, _stories.finder.chest(walker.home)), _look(eye, _stories.finder.chest(walker.home)), FRAME)
		if _stories.shown == walker.home and _stories.sign.visible:
			var problem: String = _sign_problem(eye)
			if problem != "":
				return _done(problem)
			jump = maxf(jump, _stories.sign.position.distance_to(last) if last != Vector3.INF else 0.0)
			last = _stories.sign.position
			if first == Vector3.INF:
				first = last
	if first == Vector3.INF:
		return _done("the walker's story never showed")
	var walked: float = start.distance_to(crowd.spots[walker.home])
	if walked < 0.3 or first.distance_to(last) < walked * 0.5:
		return _done("he walked %.2f m, his sign %.2f m" % [walked, first.distance_to(last)])
	return _done("" if jump < 0.1 else "the sign jumped %.2f m in a frame" % jump)


func test_the_whole_hall_finds_a_miner_in_time_and_a_place_for_each_sign() -> String:
	_make(1000)
	var problem: String = ""
	var most_usec: int = 0
	var shown: int = 0
	var none: int = 0
	for stand: Vector3 in [Vector3(-4.4, 0.0, 0.5), Vector3(-15.0, 0.0, -1.0), Vector3(-26.9, 0.0, -14.0), Vector3(-10.7, 0.0, 9.5)]:
		for turn: int in 72:
			var facing: Vector3 = Vector3.LEFT.rotated(Vector3.UP, TAU * float(turn) / 72.0) + Vector3.DOWN * 0.05
			var usec: int = 1000000
			for again: int in 5:  # The least of a few: the test shares its processor.
				var from: int = Time.get_ticks_usec()
				_stories.finder.pointed(stand, facing, stand, _stories._look.point_reach_m)
				_stories.finder.near(stand, facing, _stories._look.near_m, _stories._look.near_cone_deg)
				usec = mini(usec, Time.get_ticks_usec() - from)
			most_usec = maxi(most_usec, usec)
			_stories.hide()
			_rest(_look(stand, stand + facing), _look(stand, stand + facing), 0.6)
			if _stories.shown < 0:
				continue
			shown += 1
			if not _stories.sign.visible:
				none += 1
			elif problem == "":
				problem = _sign_problem(stand)
	print("  finding a miner among 1000: at most %d us; %d stories, %d without a place" % [most_usec, shown, none])
	if problem == "" and shown < 100:
		problem = "only %d of 288 aims into a full hall meet a miner" % shown
	if problem == "" and none > 0:
		problem = "%d of %d signs found no place" % [none, shown]
	if problem == "" and most_usec > 200:
		problem = "finding a miner takes %d us" % most_usec
	return _done(problem)


## The slow way, over every miner, agrees with the squares.
func test_the_squares_miss_nobody() -> String:
	_make(1000)
	for i: int in 72 * 40:
		_room.crowd.advance(FRAME, Vector3.ZERO)
	var finder: HubTavernFinder = _stories.finder
	var eye: Vector3 = Vector3(-15.0, 0.0, -1.0)
	for turn: int in 120:
		var facing: Vector3 = Vector3.LEFT.rotated(Vector3.UP, TAU * float(turn) / 120.0)
		var along: Vector2 = Vector2(facing.x, facing.z).normalized()
		var least: float = INF
		var first: int = -1
		for i: int in 1000:
			var to: Vector2 = _room.crowd.spots[i] - Vector2(eye.x, eye.z)
			if to.dot(along) > 0.0 and to.dot(along) <= 8.0 and absf(to.cross(along)) <= HubTavernFinder.BODY_M \
					and finder._top(i) > 1.2 and to.dot(along) < least:
				least = to.dot(along)
				first = i
		var found: int = finder.pointed(eye, facing, eye, 8.0)
		if first >= 0 and found != first and found != HubTavernFinder.NOBODY:
			return _done("turn %d finds miner %d, not %d" % [turn, found, first])
		if first >= 0 and found == HubTavernFinder.NOBODY:
			var chest: Vector3 = Vector3(eye.x + along.x * (least - 0.32), 0.0, eye.z + along.y * (least - 0.32))
			if not finder.sight.blocked(eye, chest):
				return _done("turn %d misses miner %d at %.1f m" % [turn, first, least])
	return _done("")
