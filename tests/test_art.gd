extends RefCounted


func test_skill_icons() -> String:
	var regions := {}
	var bounds := Rect2(Vector2.ZERO, UiTheme.SKILL_ART.get_size())
	for id in preload("res://gameplay/abilities/skill_catalog.gd").DATA:
		var icon := UiTheme.skill_icon(id)
		if icon == null or not bounds.encloses(icon.region) or regions.has(icon.region):
			return "missing, repeated or out of bounds: " + id
		regions[icon.region] = true
	return ""


func test_playable_rigs() -> String:
	for id in CharacterCatalog.ids():
		var rig := ModelLibrary.rig(CharacterCatalog.get_def(id).model)
		if rig.size() < 4:
			return "missing rig parts: " + id
	return ""
