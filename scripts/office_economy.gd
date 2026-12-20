class_name OfficeEconomy
extends RefCounted

## 팀 진행 하나를 담은 사전의 규칙(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`).
##
## 원본은 방장의 저장 파일(`SauceSaveStore.team_state`)이고, 사무실에 있는 동안은 `MayoNet.team`이
## 들고 팀원에게 그대로 보낸다. 바꾸는 일은 전부 방장이 여기 함수로 한다.
##   money        통장 잔액(달러). 통장(금고)에서만 보인다.
##   ledger       통장에 찍힌 줄 [{n, text, amount, balance}], 최근 `LEDGER_KEEP`줄
##   ledger_seq   지금까지 찍은 줄 수(줄 번호 n의 마지막 값)
##   clears       축제별 완료 횟수
##   parts        해금한 파츠(비트마다 하나, `SauceParts.UNLOCK_PRICES`)
##   case         진열장 `CASE_SIZE`칸. 빈칸은 {}, 물건은 `LuxuryItems.roll_record`의 기록
##   pending      진열장이 넘쳐 트럭에서 정리를 기다리는 물건
##   tomatoes     지금까지 지닌물건 칸에 담아 온 토마토 총합(도전과제)
##   achievements 이룬 도전과제 id
##   owned        가진 꾸미기·의상 id(도전과제 보상, 산 것)
##   outfits      캐릭터 번호 -> 쓰는 꾸미기 {hat, bottle, hands, feet}(`Cosmetics`). 가진 것만
##   ines_sold    판 이네스 물건(비트: 지갑 1, 가방 2, 열쇠목걸이 4)
##   layout       사무실 꾸미기 배치 [{id, x, z, rot}](`OfficeDecor`): 옮긴 기본 가구와 놓은 꾸미기

const CASE_SIZE := 10
const LEDGER_KEEP := 80
## 축제를 마치면 받는 기본 수당. 텍사스는 상점·선물·이네스·보스가 없어 크다.
const BASE_PAY := {"stage_1": 500, "stage_2": 500, "stage_3": 1500}
## 2026-12-06 전 저장 파일의 돈(코인 단위)을 달러로 바꾸는 비율.
const OLD_MONEY_RATE := 20


static func empty_state() -> Dictionary:
	return {
		"money": 0, "ledger": [], "ledger_seq": 0, "clears": {}, "parts": 1,
		"case": _empty_case(), "pending": [], "tomatoes": 0,
		"achievements": PackedStringArray(), "owned": PackedStringArray(), "ines_sold": 0,
		"layout": [], "outfits": {},
	}


static func _empty_case() -> Array:
	var slots := []
	for _index in CASE_SIZE:
		slots.push_back({})
	return slots


## 빠진 칸을 채우고 모양을 맞춘 깊은 복사본. 저장 파일이나 네트워크에서 온 것을 믿기 전에 거친다.
static func normalized(source: Dictionary) -> Dictionary:
	var state := empty_state()
	state.money = maxi(int(source.get("money", 0)), 0)
	state.ledger_seq = maxi(int(source.get("ledger_seq", 0)), 0)
	var ledger: Array = []
	var saved_ledger = source.get("ledger", [])
	if saved_ledger is Array:
		for line in saved_ledger:
			if line is Dictionary:
				ledger.push_back({"n": int(line.get("n", 0)), "text": str(line.get("text", "")),
					"amount": int(line.get("amount", 0)), "balance": int(line.get("balance", 0))})
	state.ledger = ledger.slice(maxi(ledger.size() - LEDGER_KEEP, 0))
	var clears = source.get("clears", {})
	state.clears = (clears as Dictionary).duplicate() if clears is Dictionary else {}
	state.parts = int(source.get("parts", 1)) | 1
	var saved_case = source.get("case", [])
	if saved_case is Array:
		for index in mini(saved_case.size(), CASE_SIZE):
			var record = saved_case[index]
			if record is Dictionary and LuxuryItems.is_item(int(record.get("kind", 0))):
				state.case[index] = _clean_record(record)
	var saved_pending = source.get("pending", [])
	if saved_pending is Array:
		for record in saved_pending:
			if record is Dictionary and LuxuryItems.is_item(int(record.get("kind", 0))):
				state.pending.push_back(_clean_record(record))
	state.tomatoes = maxi(int(source.get("tomatoes", 0)), 0)
	state.achievements = PackedStringArray(source.get("achievements", PackedStringArray()))
	state.owned = PackedStringArray(source.get("owned", PackedStringArray()))
	state.outfits = Cosmetics.clean_outfits(source.get("outfits", {}), state.owned)
	state.ines_sold = int(source.get("ines_sold", 0)) & 7
	state.layout = OfficeDecor.clean_layout(source.get("layout", []), state.owned)
	return state


static func _clean_record(record: Dictionary) -> Dictionary:
	return {"kind": int(record.get("kind", 0)), "genuine": bool(record.get("genuine", false)),
		"value": maxi(int(record.get("value", 0)), 0), "state": clampi(int(record.get("state", 0)), 0, 2)}


## 통장에 한 줄을 찍고 잔액을 바꾼다. 잔액은 0 밑으로 내려가지 않는다(쓰기 전에 확인할 것).
static func add_line(state: Dictionary, text: String, amount: int) -> void:
	state.money = maxi(int(state.money) + amount, 0)
	state.ledger_seq = int(state.ledger_seq) + 1
	var ledger: Array = state.ledger
	ledger.push_back({"n": state.ledger_seq, "text": text, "amount": amount, "balance": state.money})
	while ledger.size() > LEDGER_KEEP:
		ledger.pop_front()


## 돈을 쓴다. 모자라면 아무것도 바꾸지 않고 false.
static func spend(state: Dictionary, text: String, price: int) -> bool:
	if price < 0 or int(state.money) < price:
		return false
	add_line(state, text, -price)
	return true


## Saved and replicated ledgers contain the original Korean memo. Only known
## memo forms are localized. Keep the stored text and any custom entry intact.
static func ledger_caption(memo: String) -> String:
	const Language := preload("res://scripts/i18n/language.gd")
	if Language.current == Language.DEFAULT:
		return memo
	for stage_id in StageRegistry.available_ids():
		if memo == "%s 수당" % StageRegistry.short_name(stage_id):
			var stage := Language.t(StageRegistry.display_name(stage_id)).get_slice(" · ", 1)
			return Language.t("%s 수당") % stage
	for template: String in ["파츠 해금 · %s", "%s 구입", "%s 처분(트럭)", "%s 판매"]:
		var prefix := template.get_slice("%s", 0)
		var suffix := template.get_slice("%s", 1)
		if memo.begins_with(prefix) and memo.ends_with(suffix):
			var item := memo.trim_prefix(prefix).trim_suffix(suffix)
			if Language.Messages.ROWS.has(item):
				return Language.t(template) % Language.t(item)
	return Language.t(memo)


static func case_free(state: Dictionary) -> int:
	var free := 0
	for record in state.case:
		if (record as Dictionary).is_empty():
			free += 1
	return free


## 진열장의 첫 빈칸에 넣는다. 넣은 칸 번호, 꽉 찼으면 -1.
static func put_in_case(state: Dictionary, record: Dictionary) -> int:
	for index in CASE_SIZE:
		if (state.case[index] as Dictionary).is_empty():
			state.case[index] = _clean_record(record)
			return index
	return -1


## 진열장 빈칸에 정리를 기다리던 물건(`pending`)을 앞에서부터 넣는다. 넣은 수를 돌려준다.
## 트럭 정리가 끝나기 전에 방이 닫혀 남은 물건은 자리가 나면 이렇게 들어간다.
static func fill_from_pending(state: Dictionary) -> int:
	var moved := 0
	var pending: Array = state.pending
	while not pending.is_empty() and put_in_case(state, pending[0]) >= 0:
		pending.pop_front()
		moved += 1
	return moved


## 축제 정산(`FestivalRewards.settle`)을 팀 진행에 더한다: 통장에 수당과 남은 현금을 찍고,
## 완료 횟수와 토마토 총합을 올리고, 가져온 물건을 진열장에 넣는다. 들어가지 못한 물건은
## `pending`에 남아 트럭에서 정리를 기다린다. 돌려주는 것: stored(진열장에 넣은 수), overflow.
static func apply_run(state: Dictionary, stage_id: String, reward: Dictionary) -> Dictionary:
	add_line(state, "%s 수당" % StageRegistry.short_name(stage_id), int(reward.get("base", 0)))
	if int(reward.get("coins", 0)) > 0:
		add_line(state, "남은 현금", int(reward.coins))
	state.clears[stage_id] = int(state.clears.get(stage_id, 0)) + 1
	state.tomatoes = int(state.tomatoes) + maxi(int(reward.get("tomatoes", 0)), 0)
	fill_from_pending(state)
	var stored := 0
	for record in reward.get("records", []):
		if put_in_case(state, record) >= 0:
			stored += 1
		else:
			state.pending.push_back(_clean_record(record))
	var fresh := TeamAchievements.check(state, bool(reward.get("ines_returned", false)))
	return {"stored": stored, "overflow": (state.pending as Array).size(), "achievements": fresh}


## 기록 하나를 판다(박사에게 보낸다). `fake_only`면 진품이어도 가품 값으로 판다(트럭에서 보낸 것).
## 판 값을 돌려준다. 이네스의 물건을 팔면 도전과제를 확인한다(`TeamAchievements.check`).
static func sell_record(state: Dictionary, record: Dictionary, fake_only := false) -> int:
	var kind := int(record.get("kind", 0))
	var price := LuxuryItems.fake_price(kind) if fake_only else int(record.get("value", 0))
	var label := LuxuryItems.name_of(kind)
	if fake_only:
		add_line(state, "%s 처분(트럭)" % label, price)
	else:
		add_line(state, "%s 판매" % label, price)
	if LuxuryItems.is_ines(kind):
		state.ines_sold = int(state.ines_sold) | (1 << LuxuryItems.INES.find(kind))
		TeamAchievements.check(state)
	return price
