class_name TeamAchievements
extends RefCounted

## 도전과제(2026-12-06, 전리품을 대신한다). 이룬 것은 팀 진행의 `achievements`에, 보상(꾸미기·의상)은
## `owned`에 들어간다(`OfficeEconomy`). 사무실 기록판이 진행도와 함께 보여 준다.
## 가져온 토마토는 인원과 무관한 팀 총합(`tomatoes`)이다.

## id, 이름, 조건 설명, 보상 id, 보상 이름
const LIST := [
	["tomatina_participant", "토마티나 참가자", "토마토 축제를 처음 클리어한다", "decor_tomato_crate", "토마토 상자"],
	["tomato_vegetable", "토마토는 야채", "토마토를 모두 합쳐 10개 가져온다", "decor_tomato_chair", "토마토 의자"],
	["tomato_addict", "토마토 중독자", "토마토를 모두 합쳐 20개 가져온다", "decor_tomato_lantern", "토마토 잭오랜턴"],
	["walking_tomato", "걸어 다니는 토마토", "토마토를 모두 합쳐 50개 가져온다", "hat_tomato", "토마토 모자"],
	["honest_courier", "정직한 배달부", "한 축제에서 이네스의 물건 셋을 모두 돌려준다", "decor_ines_card", "이네스 감사 카드"],
	["sorry_ines", "이네스 미안해요", "이네스의 물건 셋을 모두 박사에게 판다", "decor_ines_poster", "이네스 수배 전단"],
]
const TOMATO_GOALS := {"tomato_vegetable": 10, "tomato_addict": 20, "walking_tomato": 50}


static func _entry(id: String) -> Array:
	for entry in LIST:
		if entry[0] == id:
			return entry
	return []


static func title_of(id: String) -> String:
	var entry := _entry(id)
	return str(entry[1]) if not entry.is_empty() else id


static func reward_of(id: String) -> String:
	var entry := _entry(id)
	return str(entry[3]) if not entry.is_empty() else ""


static func reward_name_of(id: String) -> String:
	var entry := _entry(id)
	return str(entry[4]) if not entry.is_empty() else ""


static func description_of(id: String) -> String:
	var entry := _entry(id)
	return str(entry[2]) if not entry.is_empty() else ""


static func is_known(id: String) -> bool:
	return not _entry(id).is_empty()


## 보상을 어디서 쓰는지. 모자는 락커(캐릭터 꾸미기), 나머지는 꾸미기 창고(사무실 꾸미기).
static func reward_place_of(id: String) -> String:
	return "락커에서 써 볼 수 있어요" if reward_of(id).begins_with("hat_") else "꾸미기 창고에 들어갔어요"


## 달성을 알리는 한 줄: "도전과제 달성! 이름 · 보상 이름".
static func earned_line(id: String) -> String:
	return "도전과제 달성! %s · 보상 %s" % [title_of(id), reward_name_of(id)]


## 지금까지와 목표. 이미 이뤘으면 목표만큼.
static func progress(state: Dictionary, id: String) -> Vector2i:
	if TOMATO_GOALS.has(id):
		var goal := int(TOMATO_GOALS[id])
		return Vector2i(mini(int(state.get("tomatoes", 0)), goal), goal)
	match id:
		"tomatina_participant":
			return Vector2i(mini(int((state.get("clears", {}) as Dictionary).get("stage_2", 0)), 1), 1)
		"sorry_ines":
			var sold := int(state.get("ines_sold", 0))
			return Vector2i((sold & 1) + ((sold >> 1) & 1) + ((sold >> 2) & 1), 3)
	return Vector2i(1 if (state.get("achievements", PackedStringArray()) as PackedStringArray).has(id) else 0, 1)


## 조건을 채운 도전과제를 이룬 것으로 적고 보상을 준다. 새로 이룬 것의 id를 돌려준다.
## `honest`는 이번 축제에서 이네스의 물건 셋을 모두 돌려줬는가(그 자리에서만 알 수 있다).
static func check(state: Dictionary, honest := false) -> PackedStringArray:
	var fresh := PackedStringArray()
	for entry in LIST:
		var id: String = entry[0]
		var done := false
		if id == "honest_courier":
			done = honest
		else:
			var at := progress(state, id)
			done = at.x >= at.y
		# PackedStringArray는 값으로 복사되므로 고친 것을 다시 넣는다.
		var achieved: PackedStringArray = state.achievements
		if done and not achieved.has(id):
			achieved.push_back(id)
			state.achievements = achieved
			var owned: PackedStringArray = state.owned
			var reward := str(entry[3])
			if not owned.has(reward):
				owned.push_back(reward)
				state.owned = owned
			fresh.push_back(id)
	return fresh
