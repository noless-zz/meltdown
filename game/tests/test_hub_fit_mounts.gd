extends RefCounted

## The Fitting Bay on the ship itself (#1776, CRF-4, CRF-5, CMB-1, CRW-2,
## MP-2): every weapon and utility slot is a mount the hub text names for the
## cradle ship, marked at the bay, the selected slot ringed, and pointing at a
## mount selects that slot's row, so the list and the fit are the bay's own.
## The mounts' places are the ship look's (`test_ship_look_mounts.gd`); their
## drawing and pick are `test_hub_ship_mounts.gd`'s.

const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")


static func _mount(drawing: Dictionary, slot: String) -> Dictionary:
	for mount: Dictionary in drawing["mounts"]:
		if mount["slot"] == slot:
			return mount
	return {}


func test_every_weapon_and_utility_slot_is_a_mount_and_no_part_slot_is() -> String:
	var hub: HubText = Bay._built_hub()
	var drawing: Dictionary = hub.ship_mounts()
	var want: Array[String] = []
	for slot: Dictionary in hub.model.fit_slots():
		if HubFitMounts.KINDS.has(slot["kind"]):
			want.append(slot["slot"])
	var got: Array[String] = []
	for mount: Dictionary in drawing["mounts"]:
		got.append(mount["slot"])
	if got != want:
		return "mounts %s, the ship's weapon and utility slots %s" % [got, want]
	if want.size() != 2 + 2 + int(hub.model.ship_data.get(ShipTuning.UTILITY_SLOTS_KEY, 0)):
		return "the ship has %d weapon and utility slots" % want.size()
	return ""


func test_the_mounts_are_marked_and_pointable_only_at_the_bay() -> String:
	var hub: HubText = Bay._built_hub()
	var at_bay: Dictionary = hub.ship_mounts()
	if not at_bay["marked"] or not at_bay["pointable"]:
		return "at the bay: %s" % at_bay
	hub.leave_station()
	var away: Dictionary = hub.ship_mounts()
	if away["marked"] or away["pointable"]:
		return "away from the bay: marked %s, pointable %s" % [away["marked"], away["pointable"]]
	for mount: Dictionary in away["mounts"]:
		if mount["selected"]:
			return "%s shows selected away from the bay" % mount["slot"]
	if hub.point_mount("primary[0]") != "":
		return "pointing at a mount away from the bay selected it"
	return ""


func test_a_filled_slot_shows_its_piece_and_an_empty_one_none() -> String:
	var hub: HubText = Bay._built_hub()
	var weapon: String = Bay._weapon(hub)
	var problem: String = hub.model.fit("primary[1]", weapon)
	if weapon == "" or problem != "":
		return "fitting %s in primary[1]: %s" % [weapon, problem]
	hub.model.fit("utility[0]", "")
	var drawing: Dictionary = hub.ship_mounts()
	if not _mount(drawing, "primary[1]")["filled"]:
		return "primary[1] holds %s but shows nothing" % weapon
	if _mount(drawing, "utility[0]")["filled"]:
		return "an empty utility slot shows a piece"
	return ""


func test_pointing_at_a_mount_selects_its_slot_and_rings_it() -> String:
	var hub: HubText = Bay._built_hub()
	if hub.point_mount("secondary[0]") != "secondary[0]":
		return "pointing at secondary[0]'s mount selected nothing: %s" % [hub.lines()]
	if hub.selected() != {"action": HubFitBay.ACTION_SLOT, "slot": "secondary[0]"}:
		return "the selected row is %s" % hub.selected()
	var ringed: Array[String] = []
	for mount: Dictionary in hub.ship_mounts()["mounts"]:
		if mount["selected"]:
			ringed.append(mount["slot"])
	if ringed != ["secondary[0]"]:
		return "ringed on the ship: %s" % [ringed]
	if hub.point_mount("shield") != "":
		return "a part slot was pointed at as a mount"
	return ""


func test_once_a_slot_is_chosen_its_mount_stays_ringed_and_no_other_is_picked() -> String:
	var hub: HubText = Bay._built_hub()
	hub.point_mount("primary[0]")
	hub.press()
	if hub.fit_slot != "primary[0]":
		return "A on the pointed mount chose \"%s\"" % hub.fit_slot
	var drawing: Dictionary = hub.ship_mounts()
	if drawing["pointable"] or not _mount(drawing, "primary[0]")["selected"]:
		return "with primary[0] chosen: pointable %s, %s" % [drawing["pointable"], _mount(drawing, "primary[0]")]
	if hub.point_mount("primary[1]") != "" or hub.fit_slot != "primary[0]":
		return "a mount was picked while a slot's list was open"
	return ""


## The same weapon, fitted once by pointing at the mount and once from the
## station's list of slots, leaves the same fitting and the same profile.
func test_fitting_from_a_mount_gives_the_same_profile_as_fitting_from_the_list() -> String:
	var by_mount: HubText = Bay._built_hub()
	var by_list: HubText = Bay._built_hub()
	var weapon: String = Bay._weapon(by_mount)
	if weapon == "" or weapon != Bay._weapon(by_list):
		return "no weapon built the same in both hubs"
	var want: Dictionary = {"action": HubText.ACTION_FIT, "slot": "primary[1]", "id": weapon}
	var listed: String = Bay._fit(by_list, "primary[1]", want)
	if by_mount.point_mount("primary[1]") == "":
		return "pointing at primary[1]'s mount selected nothing"
	by_mount.press()
	if by_mount.fit_slot != "primary[1]" or not Bay._select(by_mount, want):
		return "the mount's list does not offer %s: %s" % [weapon, by_mount.lines()]
	var mounted: String = by_mount.press()
	if mounted != listed:
		return "fitting from the mount said \"%s\", from the list \"%s\"" % [mounted, listed]
	if by_mount.model.fitting.to_json() != by_list.model.fitting.to_json():
		return "fittings differ: mount %s, list %s" % [by_mount.model.fitting.to_json(), by_list.model.fitting.to_json()]
	if by_mount.model.profile.to_json() != by_list.model.profile.to_json():
		return "profiles differ after the same fit"
	if by_mount.model.fitting.primary[1] != weapon:
		return "%s is not in primary[1]: %s" % [weapon, by_mount.model.fitting.to_json()]
	return ""
