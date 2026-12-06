class_name FestivalRewards
extends RefCounted

## 축제를 마치고 사무실로 가져오는 것(2026-12-06 개편, `reports/luxury_economy_plan_2026_12_06.md`).
##   * 통장: 축제마다 정한 기본 수당(`OfficeEconomy.BASE_PAY`)과 축제에서 쓰지 않고 남긴 현금
##     (시체에서 얻은 것, 보스를 잡은 값, 생존자의 선물, 이네스의 수고비 등).
##   * 진열장: 팀원의 지닌물건 칸에 든 명품·이네스 물건. 진품인지와 값은 여기서 한 번 굴린다.
##   * 도전과제: 지닌물건 칸에 담아 온 토마토 수. 토마토로는 돈을 주지 않는다.
## 원본은 방장의 저장 파일이고(`OfficeEconomy.apply_run`), 팀원에게는 사무실에서 보여 주기만 한다.


static func base_pay(stage_id: String) -> int:
	return int(OfficeEconomy.BASE_PAY.get(stage_id, 500))


## 축제 하나의 정산. `tomatoes`는 팀 전원의 지닌물건에 남아 있는 토마토 수, `coins`는 남긴 현금
## (`MayoPrototype.leftover_coin_count`), `items`는 지닌물건 칸에 든 물건 번호
## (`MayoPrototype.carried_item_codes`). 돌려주는 것: base, coins, money(통장에 들어갈 돈),
## tomatoes, records(진열장에 들어갈 기록).
static func settle(stage_id: String, tomatoes: int, coins: int, items: Array = [],
		rng: RandomNumberGenerator = null) -> Dictionary:
	var dice := rng
	if dice == null:
		dice = RandomNumberGenerator.new()
		dice.randomize()
	var records := []
	for code in items:
		if LuxuryItems.is_item(int(code)):
			records.push_back(LuxuryItems.roll_record(int(code), dice))
	var base := base_pay(stage_id)
	return {
		"base": base,
		"coins": maxi(coins, 0),
		"money": base + maxi(coins, 0),
		"tomatoes": maxi(tomatoes, 0),
		"records": records,
	}
