class_name TruckOverflowVote
extends RefCounted

## 돌아가는 트럭의 진열장 정리 투표(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`).
##
## 축제에서 가져온 물건이 진열장 빈칸보다 많으면(`OfficeEconomy.pending`), 결과 화면 다음에 모두가
## 박사에게 보낼 물건을 고른다. 후보는 진열장 물건과 새 물건 전부다. 트럭은 진품인지 가품인지만
## 알려 준다: 값은 감정해야 알고, 이미 감정한 물건만 이름표의 값이 그대로 보인다. 표가 많은 것부터
## 보내고, 경계에서 표가 같으면 방장이 무작위로 고른다(화면에서는 화살표가 그 카드들 위를 돈다).
## 보낸 물건은 진품이어도 가품 값으로 팔린다(`OfficeEconomy.sell_record(..., true)`).
## 이 파일은 규칙만 갖는다. 시간과 표는 방장의 `MayoNet.overflow_*`가 다룬다.

## 카드 하나를 팀원에게 보낼 때의 숫자 수: 종류, 진품, 상태, 값(감정한 것만), 새 물건.
const FIELDS := 5


## 후보: 진열장의 물건(칸 순서) 뒤에 정리를 기다리는 물건. 각각 {record, slot}이고 새 물건의 slot은 -1.
static func candidates(state: Dictionary) -> Array:
	var cards: Array = []
	for index in OfficeEconomy.CASE_SIZE:
		var record: Dictionary = state.case[index]
		if not record.is_empty():
			cards.push_back({"record": record.duplicate(), "slot": index})
	for record in state.pending:
		cards.push_back({"record": (record as Dictionary).duplicate(), "slot": -1})
	return cards


## 박사에게 보내야 하는 수.
static func send_count(cards: Array) -> int:
	return maxi(cards.size() - OfficeEconomy.CASE_SIZE, 0)


## 팀원에게 보낼 카드 묶음. 값은 감정을 마친 것만 싣는다.
static func pack(cards: Array) -> PackedInt32Array:
	var data := PackedInt32Array()
	for card in cards:
		var record: Dictionary = card.record
		var state := int(record.get("state", 0))
		data.append_array([int(record.get("kind", 0)), 1 if bool(record.get("genuine", false)) else 0, state,
			int(record.get("value", 0)) if state >= 2 else 0, 1 if int(card.slot) < 0 else 0])
	return data


## `pack`을 푼다: 화면에 보일 카드들 [{kind, genuine, state, value, new}]. 번호는 그대로 유지한다.
static func unpack(data: PackedInt32Array) -> Array:
	var cards: Array = []
	for at in range(0, data.size() - FIELDS + 1, FIELDS):
		cards.push_back({"kind": data[at], "genuine": data[at + 1] != 0, "state": clampi(data[at + 2], 0, 2),
			"value": maxi(data[at + 3], 0), "new": data[at + 4] != 0})
	return cards


## 카드에 쓰는 글: 이름과 진품/가품. 감정한 물건이면 값도.
static func card_text(card: Dictionary) -> String:
	var shown := card.duplicate()
	shown.state = maxi(int(card.get("state", 0)), 1)
	return LuxuryItems.tag_text(shown)


## 한 사람의 표를 다듬는다: 있는 카드만, 겹치지 않게, `limit`개까지.
static func clean_picks(picks: PackedInt32Array, card_count: int, limit: int) -> PackedInt32Array:
	var clean := PackedInt32Array()
	for index in picks:
		if index >= 0 and index < card_count and not clean.has(index) and clean.size() < limit:
			clean.push_back(index)
	clean.sort()
	return clean


## 카드마다 받은 표. `votes`: 사람마다 고른 카드 번호들.
static func tally(card_count: int, votes: Dictionary) -> PackedInt32Array:
	var counts := PackedInt32Array()
	counts.resize(card_count)
	counts.fill(0)
	for picks in votes.values():
		for index in picks:
			if index >= 0 and index < card_count:
				counts[index] += 1
	return counts


## 보낼 카드를 정한다: 표가 많은 순으로 `count`개, 경계에서 표가 같은 카드들은 `rng`로 뽑는다.
## 돌려주는 것: sent(보낼 카드, 오름차순), tied(뽑기에 든 카드, 뽑기가 없었으면 빔),
## chosen(그 가운데 뽑힌 것, 뽑은 순서).
static func resolve(counts: PackedInt32Array, count: int, rng: RandomNumberGenerator) -> Dictionary:
	var sent := PackedInt32Array()
	var tied := PackedInt32Array()
	var chosen := PackedInt32Array()
	count = clampi(count, 0, counts.size())
	if count > 0:
		var order: Array[int] = []
		for index in counts.size():
			order.push_back(index)
		order.sort_custom(func(a: int, b: int) -> bool:
			return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
		var edge := counts[order[count - 1]]
		for index in order:
			if counts[index] > edge:
				sent.push_back(index)
			elif counts[index] == edge:
				tied.push_back(index)
		var need := count - sent.size()
		if need >= tied.size():
			sent.append_array(tied)
			tied = PackedInt32Array()
		else:
			var pool := tied.duplicate()
			for _draw in need:
				var at := rng.randi_range(0, pool.size() - 1)
				chosen.push_back(pool[at])
				pool.remove_at(at)
			sent.append_array(chosen)
		sent.sort()
		tied.sort()
	return {"sent": sent, "tied": tied, "chosen": chosen}


## 정한 대로 진열장을 다시 채운다. 남는 진열장 물건은 제자리에, 남는 새 물건은 빈칸에 들어가고
## 진품인지 알게 된다(상태 1, 감정한 것은 그대로). 보낸 것은 가품 값으로 팔아 통장에 찍는다.
## 판 값의 합을 돌려준다.
static func apply(state: Dictionary, cards: Array, sent: PackedInt32Array) -> int:
	var case: Array = []
	for _index in OfficeEconomy.CASE_SIZE:
		case.push_back({})
	var homeless: Array = []
	var earned := 0
	for index in cards.size():
		var card: Dictionary = cards[index]
		var record: Dictionary = (card.record as Dictionary).duplicate()
		if sent.has(index):
			earned += OfficeEconomy.sell_record(state, record, true)
			continue
		record.state = maxi(int(record.get("state", 0)), 1)
		var slot := int(card.slot)
		if slot >= 0 and slot < OfficeEconomy.CASE_SIZE and (case[slot] as Dictionary).is_empty():
			case[slot] = record
		else:
			homeless.push_back(record)
	var pending: Array = []
	for record in homeless:
		var placed := false
		for index in OfficeEconomy.CASE_SIZE:
			if (case[index] as Dictionary).is_empty():
				case[index] = record
				placed = true
				break
		if not placed:
			pending.push_back(record)
	state.case = case
	state.pending = pending
	return earned
