class_name LuxuryItems
extends RefCounted

const L10n := preload("res://scripts/i18n/language.gd")

## 시체에서 나오는 명품과 이네스의 물건(2026-12-06, `reports/luxury_economy_plan_2026_12_06.md`).
##
## 지닌물건 칸에 들어가는 번호(`MayoPrototype.item_slots`)와 진열장 기록(`OfficeEconomy`)이 같은
## 번호를 쓴다. 칸의 0은 빈칸, 1은 토마토, 2는 소스통이고 10 이상이 물건이다(`Kind`).
## 진품인지와 값은 스테이지에서는 정하지 않는다: 축제를 마치고 진열장에 들어가는 순간 방장이 한 번
## 굴려 저장하고(`roll_record`), 그 뒤로는 바뀌지 않는다. 다시 굴릴 방법은 없다.

enum Kind {
	BAG = 10, NECKLACE = 11, EARRINGS = 12, SHOES = 13, CLOTHES = 14, WALLET = 15,
	INES_WALLET = 20, INES_BAG = 21, INES_KEYS = 22,
}

const LUXURY: Array[int] = [Kind.BAG, Kind.NECKLACE, Kind.EARRINGS, Kind.SHOES, Kind.CLOTHES, Kind.WALLET]
const INES: Array[int] = [Kind.INES_WALLET, Kind.INES_BAG, Kind.INES_KEYS]

## 이름, 나오는 비율, 진품 확률, 진품 최저·최고 값, 가품 값, 색. 값은 달러.
## 이네스의 물건은 시체에서 나오지 않고(비율 0) 진품 여부와 값이 정해져 있다: 지갑만 진품이다.
const TABLE := {
	Kind.BAG: ["명품백", 0.15, 0.30, 2000, 4000, 30, Color("7b4a2e")],
	Kind.NECKLACE: ["목걸이", 0.12, 0.30, 1500, 3000, 20, Color("e8c45a")],
	Kind.EARRINGS: ["귀걸이", 0.15, 0.35, 800, 1600, 20, Color("9fd4e8")],
	Kind.SHOES: ["신발", 0.18, 0.40, 600, 1200, 30, Color("c2343b")],
	Kind.CLOTHES: ["옷", 0.18, 0.25, 800, 1600, 50, Color("5a6fb8")],
	Kind.WALLET: ["지갑", 0.22, 0.50, 300, 600, 20, Color("3e2a20")],
	Kind.INES_WALLET: ["이네스의 지갑", 0.0, 1.0, 150, 150, 150, Color("6b5446")],
	Kind.INES_BAG: ["이네스의 가방", 0.0, 0.0, 20, 20, 20, Color("3f7896")],
	Kind.INES_KEYS: ["이네스의 열쇠목걸이", 0.0, 0.0, 10, 10, 10, Color("d8b445")],
}

## 시체 하나를 수색해 빈손이 아닐 때 명품이 나올 확률. 텍사스는 시체가 토마티나의 12배라
## 낮다(`tools/economy_sim.py`).
const CHANCE_TOMATINA := 0.07
const CHANCE_TEXAS_FAIR := 0.024


static func is_item(code: int) -> bool:
	return TABLE.has(code)


static func is_ines(code: int) -> bool:
	return code in INES


static func name_of(kind: int) -> String:
	return str(TABLE[kind][0]) if TABLE.has(kind) else "물건"


static func color_of(kind: int) -> Color:
	return TABLE[kind][6] if TABLE.has(kind) else Color.WHITE


static func fake_price(kind: int) -> int:
	return int(TABLE[kind][5]) if TABLE.has(kind) else 0


## 나오는 비율대로 명품 하나를 고른다. `roll`은 0 이상 1 미만.
static func kind_for(roll: float) -> int:
	var total := 0.0
	for kind in LUXURY:
		total += float(TABLE[kind][1])
	var at := clampf(roll, 0.0, 0.999999) * total
	for kind in LUXURY:
		at -= float(TABLE[kind][1])
		if at < 0.0:
			return kind
	return LUXURY[LUXURY.size() - 1]


## 진열장에 들어갈 기록 하나를 굴린다. 값은 10달러 단위.
## state: 0 아무것도 모름(`???`), 1 진품인지만 앎(트럭에서 보여 줌), 2 감정 끝.
static func roll_record(kind: int, rng: RandomNumberGenerator) -> Dictionary:
	var entry: Array = TABLE.get(kind, ["물건", 0.0, 0.0, 0, 0, 0, Color.WHITE])
	var genuine := rng.randf() < float(entry[2])
	var value := int(entry[5])
	if genuine:
		value = int(round(rng.randf_range(float(entry[3]), float(entry[4])) / 10.0)) * 10
	return {"kind": kind, "genuine": genuine, "value": value, "state": 0}


## 진열장 이름표에 쓰는 글. 감정 전에는 값 자리가 `???`이다.
static func tag_text(record: Dictionary) -> String:
	var kind := int(record.get("kind", 0))
	match int(record.get("state", 0)):
		2:
			return "%s\n%s %s" % [L10n.t(name_of(kind)), L10n.t("진품") if bool(record.get("genuine", false)) else L10n.t("가품"),
				money_text(int(record.get("value", 0)))]
		1:
			return "%s\n%s · ???" % [L10n.t(name_of(kind)), L10n.t("진품") if bool(record.get("genuine", false)) else L10n.t("가품")]
	return "%s\n???" % L10n.t(name_of(kind))


## 돈을 "$1,234"로 적는다. 음수는 "-$1,234".
static func money_text(amount: int) -> String:
	var digits := str(absi(amount))
	var grouped := ""
	while digits.length() > 3:
		grouped = "," + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	return "%s$%s%s" % ["-" if amount < 0 else "", digits, grouped]
