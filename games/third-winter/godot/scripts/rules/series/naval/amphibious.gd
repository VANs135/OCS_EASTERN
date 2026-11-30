extends RefCounted

## OCS v4.3 §18.5 两栖登陆（ALT）：登陆窗口、免 ALT 港口登陆、掷骰数、地形与登陆后移动。
## ALT 表值不在正文语料，由剧本／Charts 以表函数注入（留白 alt-table）。
## TypeScript 对照：packages/series/src/naval/amphibious.ts。

const Constants := preload("res://scripts/rules/series/constants.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")
const Blanks := preload("res://scripts/rules/series/naval_blanks.gd")


## OCS 18.5 章首、OCS 18.5a–e：登陆艇在沿海格结束移动、卸载战斗单位；
## 仅限于没有防守者的沿海格（有守军走滩头突击 OCS 18.6）；
## 需要 ALT 的登陆只在移动阶段；SP／运输点数不能通过 ALT 登陆。
static func can_amphibious_land(input: Dictionary) -> Dictionary:
	if str(input.get("phase", "")) != "movement":
		return Verdict.reject("18.5d", "需要 ALT 的登陆只在移动阶段")
	if input.get("coastalHex") != true:
		return Verdict.reject("18.5", "只能在沿海格登陆")
	if input.get("defended") == true:
		return Verdict.reject("18.5", "有防守者的沿海格按滩头突击 18.6 结算")
	if str(input.get("cargoKind", "")) != "unit":
		return Verdict.reject("18.5e", "SP 和运输点数不能通过 ALT 登陆")
	if input.get("craftEndedMovement") != true:
		return Verdict.reject("18.5a", "登陆艇必须在此结束移动")
	var mode := str(input.get("postLandingMode", ""))
	if mode != "combat" and mode != "move":
		return Verdict.reject("18.5c", "卸载后的战斗单位必须处于战斗或移动模式")
	return Verdict.accept("18.5")


## OCS 18.5g：使用友方港口容量的登陆无需 ALT。
static func landing_requires_alt(input: Dictionary) -> bool:
	return input.get("viaFriendlyPortCapacity") != true


## OCS 18.5d：需要 ALT 的登陆只在移动阶段；免 ALT 的港口登陆也可在反应／进击阶段。
static func alt_requires_movement_phase(input: Dictionary) -> Dictionary:
	var phase := str(input.get("phase", ""))
	if phase == "movement":
		return Verdict.accept("18.5d")
	if input.get("viaFriendlyPortCapacity") == true and (phase == "reaction" or phase == "exploitation"):
		return Verdict.accept("18.5d")
	return Verdict.reject("18.5d", "需要 ALT 的登陆只能在移动阶段")


## OCS 18.5f：一个格内有单位登陆时，为该格每组掷 2 枚骰子（按登陆格 × 组数计）。
static func alt_dice_count(input: Dictionary) -> int:
	return int(input.get("landingHexes", 0)) * int(input.get("groupsPerHex", 0))


## OCS 18.5f-A：格内有多种地形时，使用让 ALT 掷骰最难的地形。
## 原文未给「最难」排序，必须由调用方注入比较器，否则登记留白。
static func alt_terrain(terrains: Array, rank: Callable = Callable()) -> Dictionary:
	if terrains.is_empty():
		return {"ok": true, "terrain": ""}
	if terrains.size() == 1:
		return {"ok": true, "terrain": terrains[0]}
	if not rank.is_valid():
		return Blanks.blank_verdict("alt-hardest-terrain", "18.5f-A")
	return {"ok": true, "terrain": rank.call(terrains)}


## OCS 18.5f：ALT 表值与 DRM 不在正文语料，由剧本／Charts 以表函数注入。
static func resolve_alt(input: Dictionary) -> Dictionary:
	var adjusted := int(input.get("roll", 0)) + int(input.get("modifiers", 0))
	var table: Callable = input.get("table", Callable())
	if not table.is_valid():
		return Blanks.blank_verdict("alt-table", "18.5f")
	return {"adjusted": adjusted, "result": table.call(adjusted)}


## OCS 18.5h：ALT 登陆后战斗单位可移动 1/2 MA；未做 ALT 的港口登陆不能登陆后移动。
static func post_landing_movement_factor(input: Dictionary) -> float:
	if input.get("altPerformed") == true:
		return float(Constants.value_of("naval.postLanding.movementFactor"))
	return 0.0


## OCS 18.5h：ALT 登陆前可用「单独单位法」免费获得燃料补给。
static func post_landing_free_fuel(input: Dictionary) -> bool:
	return input.get("altPerformed") == true
