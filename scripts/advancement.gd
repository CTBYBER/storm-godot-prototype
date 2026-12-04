extends RefCounted

const PATHS := [
	{"weapon":"W_환도", "faction":"ure", "faction_name":"우레", "first":"홀로군의 칼잡이", "second":"빗장길의 무쌍", "event":"ure_gatebar_oath"},
	{"weapon":"W_장창", "faction":"silver_scale", "faction_name":"은저울", "first":"은저울의 창지기", "second":"저울대의 채권자", "event":"silver_scale_balance_ledger"},
	{"weapon":"W_활", "faction":"gandharva", "faction_name":"건달바 악단", "first":"풍류판의 명사수", "second":"마지막 박의 궁수", "event":"gandharva_last_beat"},
	{"weapon":"W_접선", "faction":"glen", "faction_name":"글렌", "first":"되낳이 재바람꾼", "second":"첫울음의 장막지기", "event":"glen_ash_breath"}
]

const BRANCHES := [
	[
		{"id":"linking_blade","name":"홀로군의 칼잡이 · 맞받는 길","slot":"e","variant":"Parry Link"},
		{"id":"guarded_blade","name":"홀로군의 칼잡이 · 비껴드는 길","slot":"q","variant":"Sheltering Cut"}
	],
	[
		{"id":"gate_spear","name":"은저울의 창지기 · 문지기 장부","slot":"e","variant":"Following Wall"},
		{"id":"straight_spear","name":"은저울의 창지기 · 곧은 계산","slot":"q","variant":"Pinning Thrust"}
	],
	[
		{"id":"far_sight","name":"풍류판의 명사수 · 박을 읽는 화살","slot":"q","variant":"Marked Shot"},
		{"id":"trail_archer","name":"풍류판의 명사수 · 길을 여는 화살","slot":"e","variant":"Covering Volley"}
	],
	[
		{"id":"quiet_fan","name":"되낳이 재바람꾼 · 숨을 미루는 바람","slot":"e","variant":"Longer Veil"},
		{"id":"wayfaring_fan","name":"되낳이 재바람꾼 · 씨를 잇는 바람","slot":"q","variant":"Returning Wind"}
	]
]

func path_for(index: int) -> Dictionary:
	return PATHS[clampi(index, 0, PATHS.size() - 1)].duplicate(true)

func branches_for(index: int) -> Array:
	return BRANCHES[clampi(index, 0, BRANCHES.size() - 1)].duplicate(true)

func faction_score(index: int, relations: Dictionary) -> int:
	return int(relations.get(str(path_for(index).faction), 0))

func eligible_first(weapon_id: String, condition: Node, relations: Dictionary) -> bool:
	var index := weapon_index(weapon_id)
	return index >= 0 and int(condition.weapon_skills.get(weapon_id, 1)) >= 3 and faction_score(index, relations) >= 25

func first_reason(weapon_id: String, condition: Node, relations: Dictionary) -> String:
	var index := weapon_index(weapon_id)
	if index < 0: return "No faction path for this weapon"
	var path: Dictionary = path_for(index)
	var skill := int(condition.weapon_skills.get(weapon_id, 1))
	var reputation := faction_score(index, relations)
	if skill < 3: return "Weapon mastery %d/3" % skill
	if reputation < 25: return "%s reputation %d/25" % [path.faction_name, reputation]
	return "Ready to choose"

func second_reason(index: int, condition: Node, relations: Dictionary, selected: Dictionary, events: Dictionary) -> String:
	var path: Dictionary = path_for(index)
	if selected.is_empty(): return "Choose the first promotion"
	var skill := int(condition.weapon_skills.get(str(path.weapon), 1))
	var reputation := faction_score(index, relations)
	var event: Dictionary = events.get(str(path.event), {})
	var event_done := bool(event.get("completed", false)) and not str(event.get("choice", "")).is_empty()
	if skill < 6: return "Weapon mastery %d/6" % skill
	if reputation < 50: return "%s reputation %d/50" % [path.faction_name, reputation]
	if not event_done: return "Complete %s follow-up and record a choice" % path.faction_name
	return "Ready for %s" % path.second

func eligible_second(index: int, condition: Node, relations: Dictionary, selected: Dictionary, events: Dictionary) -> bool:
	var path: Dictionary = path_for(index)
	var event: Dictionary = events.get(str(path.event), {})
	return not selected.is_empty() and int(condition.weapon_skills.get(str(path.weapon), 1)) >= 6 and faction_score(index, relations) >= 50 and bool(event.get("completed", false)) and not str(event.get("choice", "")).is_empty()

func weapon_index(weapon_id: String) -> int:
	for index in range(PATHS.size()):
		if str(PATHS[index].weapon) == weapon_id: return index
	return -1

func second_technique(index: int) -> Dictionary:
	var techniques := [
		{"id":"ure_gatebar_duelist", "name":"빗장길의 무쌍", "kind":"dash_slash", "power":12, "range":4.5, "cooldown":8.0},
		{"id":"silver_scale_claim", "name":"저울대의 채권자", "kind":"guard_wall", "power":0, "range":0.0, "cooldown":10.0, "guard_seconds":3.0},
		{"id":"gandharva_last_beat", "name":"마지막 박의 궁수", "kind":"piercing_shot", "power":14, "range":8.0, "cooldown":9.0},
		{"id":"glen_first_cry", "name":"첫울음의 장막지기", "kind":"wind_guard", "power":0, "range":0.0, "cooldown":10.0, "guard_seconds":3.0}
	]
	return techniques[clampi(index, 0, techniques.size() - 1)].duplicate(true)
