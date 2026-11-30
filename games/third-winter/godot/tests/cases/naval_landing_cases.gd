extends RefCounted

## OCS v4.3 §18.4 登陆艇 / §18.5 两栖登陆 / §18.6 滩头突击。
## TypeScript 对照：packages/series/tests/naval-landing.test.mjs。

const LandingCraft := preload("res://scripts/rules/series/naval/landing_craft.gd")
const Amphibious := preload("res://scripts/rules/series/naval/amphibious.gd")
const BeachAssault := preload("res://scripts/rules/series/naval/beach_assault.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_craft_basics(expect)
	_test_craft_load(expect)
	_test_dukw(expect)
	_test_lst_port(expect)
	_test_craft_hit(expect)
	_test_amphibious_land(expect)
	_test_port_landing(expect)
	_test_alt(expect)
	_test_post_landing(expect)
	_test_beach_assault(expect)
	_test_beach_supply_terrain(expect)
	_test_beach_outcome(expect)
	_test_defender_alt(expect)


## 18.4a-b：登陆艇不计入堆叠；慢速 10 格，DUKW 8 格；三个移动阶段可动。
static func _test_craft_basics(expect: Callable) -> void:
	expect.call(not LandingCraft.landing_craft_counts_for_stacking(), "登陆艇不计入堆叠")
	expect.call(LandingCraft.landing_craft_movement_budget("landingCraft") == 10, "登陆艇 10 格")
	expect.call(LandingCraft.landing_craft_movement_budget("lst") == 10, "LST 10 格")
	expect.call(LandingCraft.landing_craft_movement_budget("dukw") == 8, "DUKW 8 格")
	expect.call(LandingCraft.landing_craft_move_phases() == ["movement", "reaction", "exploitation"],
		"三个移动阶段都可动")


## 18.4c 装载：仅港口格、容量上限、货物装载前未移动。
static func _test_craft_load(expect: Callable) -> void:
	var craft := {"kind": "landingCraft", "points": 3}
	expect.call(LandingCraft.can_load_landing_craft({"craft": craft, "cargoT": 3,
		"inPortHex": true}).ok, "容量内可在港口装载")
	expect.call(not LandingCraft.can_load_landing_craft({"craft": craft, "cargoT": 4,
		"inPortHex": true}).ok, "超出容量拒绝")
	expect.call(not LandingCraft.can_load_landing_craft({"craft": craft, "cargoT": 2,
		"inPortHex": false}).ok, "非港口格拒绝")
	expect.call(not LandingCraft.can_load_landing_craft({"craft": craft, "cargoT": 2,
		"inPortHex": true, "cargoMoved": true}).ok, "装载前已移动拒绝")


## 18.4e DUKW 双形态：运输点形态只装 SP；形态切换 ALT 与 MA 变化。
static func _test_dukw(expect: Callable) -> void:
	expect.call(not LandingCraft.can_load_landing_craft({"craft": {"kind": "dukw", "points": 2,
		"transportForm": "transportPoint"}, "cargoT": 1, "cargoKind": "unit", "inPortHex": true}).ok,
		"运输点形态不能装战斗单位")
	expect.call(LandingCraft.can_load_landing_craft({"craft": {"kind": "dukw", "points": 2,
		"transportForm": "transportPoint"}, "cargoT": 1, "cargoKind": "sp", "inPortHex": true}).ok,
		"运输点形态只能装 SP")
	var to_point := LandingCraft.dukw_form_switch({"to": "transportPoint", "remainingMa": 5})
	expect.call(to_point.requiresAlt and to_point.endsMovement and to_point.remainingMa == 15
		and to_point.mayReuseCargoAltRoll, "转运输点需 ALT、结束移动、剩余 MA ×3")
	var to_craft := LandingCraft.dukw_form_switch({"to": "landingCraft", "remainingMa": 24})
	expect.call(not to_craft.requiresAlt and to_craft.remainingMa == 8, "转回登陆艇不需 ALT、MA ÷3")
	var rounded := LandingCraft.dukw_form_switch({"to": "landingCraft", "remainingMa": 8})
	expect.call(rounded.blank == "dukw-ma-rounding", "不能整除时登记取整留白")


## 18.4f LST 转港口：仅沿海/河口、同格无其他港口；1SP 补给源且不可轰炸。
static func _test_lst_port(expect: Callable) -> void:
	expect.call(LandingCraft.can_convert_lst_to_port({"kind": "lst", "terrain": "coastal"}).ok,
		"沿海格 LST 可转港口")
	expect.call(LandingCraft.can_convert_lst_to_port({"kind": "lst", "terrain": "riverMouth"}).ok,
		"河口格 LST 可转港口")
	expect.call(not LandingCraft.can_convert_lst_to_port({"kind": "lst", "terrain": "other"}).ok,
		"其他地形拒绝")
	expect.call(not LandingCraft.can_convert_lst_to_port({"kind": "lst", "terrain": "coastal",
		"anotherPortInHex": true}).ok, "同格已有港口拒绝")
	expect.call(not LandingCraft.can_convert_lst_to_port({"kind": "landingCraft",
		"terrain": "coastal"}).ok, "非 LST 拒绝")
	var profile := LandingCraft.lst_port_profile()
	expect.call(profile.printedCapacitySp == 1 and profile.isSupplySource and not profile.bombardable
		and profile.destroyOnEnemyEntry and not profile.movable and not profile.convertibleBack
		and not profile.activeInDeploymentPhase, "LST 港口固定属性")


## 18.3d-B 登陆艇命中：每命中损失 1 点；LST 转为降点登陆艇；同格登陆艇再 DG。
static func _test_craft_hit(expect: Callable) -> void:
	var craft := LandingCraft.landing_craft_after_hit({"kind": "landingCraft", "hex": "h",
		"points": 2, "capacity": 2})
	expect.call(craft.craft.points == 1 and not craft.destroyed and craft.dgAllLandingCraftInHex,
		"普通登陆艇损失 1 点且同格再 DG")
	var lst := LandingCraft.landing_craft_after_hit({"kind": "lst", "hex": "h",
		"points": 2, "capacity": 2})
	expect.call(lst.craft.kind == "landingCraft" and lst.craft.points == 1 and lst.convertedFromLst,
		"LST 命中转为降点登陆艇")
	expect.call(LandingCraft.landing_craft_after_hit({"kind": "landingCraft", "hex": "h",
		"points": 1, "capacity": 1}).destroyed, "点数归零即摧毁")


## 18.5 两栖登陆：只在无守军沿海格、移动阶段、卸载战斗单位并结束移动。
static func _test_amphibious_land(expect: Callable) -> void:
	var base := {"phase": "movement", "coastalHex": true, "defended": false, "cargoKind": "unit",
		"craftEndedMovement": true, "postLandingMode": "combat"}
	expect.call(Amphibious.can_amphibious_land(base).ok, "无守军沿海格可登陆")
	expect.call(not Amphibious.can_amphibious_land(_with(base, "phase", "reaction")).ok,
		"反应阶段不能 ALT 登陆")
	expect.call(not Amphibious.can_amphibious_land(_with(base, "defended", true)).ok,
		"有守军走滩头突击")
	expect.call(not Amphibious.can_amphibious_land(_with(base, "coastalHex", false)).ok,
		"非沿海格拒绝")
	expect.call(not Amphibious.can_amphibious_land(_with(base, "cargoKind", "sp")).ok,
		"SP 不能通过 ALT 登陆")
	expect.call(not Amphibious.can_amphibious_land(_with(base, "craftEndedMovement", false)).ok,
		"登陆艇必须在此结束移动")
	expect.call(not Amphibious.can_amphibious_land(_with(base, "postLandingMode", "reserve")).ok,
		"卸载后必须处于战斗或移动模式")


## 18.5d/g 港口容量登陆免 ALT，且可在反应/进击阶段。
static func _test_port_landing(expect: Callable) -> void:
	expect.call(not Amphibious.landing_requires_alt({"viaFriendlyPortCapacity": true}), "港口登陆免 ALT")
	expect.call(Amphibious.landing_requires_alt({"viaFriendlyPortCapacity": false}), "其余登陆需 ALT")
	expect.call(Amphibious.alt_requires_movement_phase({"viaFriendlyPortCapacity": true,
		"phase": "reaction"}).ok, "免 ALT 登陆可在反应阶段")
	expect.call(Amphibious.alt_requires_movement_phase({"viaFriendlyPortCapacity": true,
		"phase": "exploitation"}).ok, "免 ALT 登陆可在进击阶段")
	expect.call(not Amphibious.alt_requires_movement_phase({"viaFriendlyPortCapacity": false,
		"phase": "reaction"}).ok, "需 ALT 登陆不能在反应阶段")
	expect.call(Amphibious.alt_requires_movement_phase({"viaFriendlyPortCapacity": false,
		"phase": "movement"}).ok, "需 ALT 登陆只在移动阶段")


## 18.5f ALT：每个登陆格每组掷 2d6；多地形取最难需注入排序；表值可注入。
static func _test_alt(expect: Callable) -> void:
	expect.call(Amphibious.alt_dice_count({"landingHexes": 2, "groupsPerHex": 2}) == 4,
		"两个登陆格各两组共 4 掷")
	expect.call(Amphibious.alt_dice_count({"landingHexes": 1, "groupsPerHex": 3}) == 3,
		"单格三组共 3 掷")
	var unresolved := Amphibious.alt_terrain(["clear", "swamp"])
	expect.call(not unresolved.ok and unresolved.blank == "alt-hardest-terrain",
		"多地形未注入排序登记留白")
	var resolved := Amphibious.alt_terrain(["clear", "swamp"], func(terrains: Array) -> String:
		return "swamp" if terrains.has("swamp") else "clear")
	expect.call(resolved.ok and resolved.terrain == "swamp", "注入排序后取最难地形")
	expect.call(Amphibious.alt_terrain(["clear"]).terrain == "clear", "单地形直接返回")
	var applied := Amphibious.resolve_alt({"roll": 7, "modifiers": 1,
		"table": func(adjusted: int) -> String: return "ok" if adjusted >= 8 else "loss"})
	expect.call(applied.adjusted == 8 and applied.result == "ok", "表函数按调整值取结果")


## 18.5h 登陆后移动 1/2 MA 与登陆前免费燃料；未做 ALT 的港口登陆不得移动。
static func _test_post_landing(expect: Callable) -> void:
	expect.call(Amphibious.post_landing_movement_factor({"altPerformed": true}) == 0.5,
		"ALT 登陆后可移动 1/2 MA")
	expect.call(Amphibious.post_landing_movement_factor({"altPerformed": false}) == 0,
		"未做 ALT 不得登陆后移动")
	expect.call(Amphibious.post_landing_free_fuel({"altPerformed": true}), "ALT 登陆前免费燃料")
	expect.call(not Amphibious.post_landing_free_fuel({"altPerformed": false}), "未做 ALT 无免费燃料")


## 18.6a 滩头突击：战斗阶段、全体战斗模式、同格、总 RE ≤ 3。
static func _test_beach_assault(expect: Callable) -> void:
	var base := {"phase": "combat", "attackers": [
		{"mode": "combat", "re": 2, "hex": "h"}, {"mode": "combat", "re": 1, "hex": "h"}]}
	expect.call(BeachAssault.can_beach_assault(base).ok, "合规滩头突击")
	expect.call(not BeachAssault.can_beach_assault(_with(base, "phase", "movement")).ok,
		"只在战斗阶段")
	expect.call(not BeachAssault.can_beach_assault({"phase": "combat", "attackers": [
		{"mode": "combat", "re": 2, "hex": "h"}, {"mode": "combat", "re": 2, "hex": "h"}]}).ok,
		"总 RE 超过 3 拒绝")
	expect.call(not BeachAssault.can_beach_assault({"phase": "combat", "attackers": [
		{"mode": "combat", "re": 1, "hex": "h"}, {"mode": "combat", "re": 1, "hex": "i"}]}).ok,
		"必须同格")
	expect.call(not BeachAssault.can_beach_assault({"phase": "combat", "attackers": [
		{"mode": "move", "re": 1, "hex": "h"}]}).ok, "必须战斗模式")


## 18.6a-B/C/F：补给出自同格/相邻登陆艇；虚拟格边 ×1/2；选项强制步损。
static func _test_beach_supply_terrain(expect: Callable) -> void:
	var supply := BeachAssault.beach_assault_supply_allowed({"craftInHexSp": 1, "craftAdjacentSp": 1})
	expect.call(supply.ok and supply.spAvailable == 2, "补给出自同格与相邻登陆艇")
	expect.call(not BeachAssault.beach_assault_supply_allowed({"craftInHexSp": 0,
		"craftAdjacentSp": 0}).ok, "无 SP 时拒绝")
	var virtual := BeachAssault.beach_assault_terrain({})
	expect.call(virtual.factor == 0.5 and virtual.source == "virtual", "默认虚拟格边 ×1/2")
	var in_hex := BeachAssault.beach_assault_terrain({"inHexTerrainFactor": 0.25,
		"defenderChoice": "inHex"})
	expect.call(in_hex.factor == 0.25 and in_hex.source == "inHex", "防御方选格内地形")
	expect.call(BeachAssault.beach_assault_attacker_option() == "stepLoss", "攻击者选项强制军力损失")


## 18.6a-E/G 未赶走守军则攻击单位与登陆艇全灭；成功可保留进击且不得与已登陆单位合战。
static func _test_beach_outcome(expect: Callable) -> void:
	var failed := BeachAssault.beach_assault_outcome({"defendersCleared": false})
	expect.call(failed.destroyAttackers and failed.destroyLandingCraft
		and not failed.attackersMayKeepExploit and not failed.mayCombineWithLandedUnits,
		"未赶走守军则攻击单位与登陆艇全灭")
	var cleared := BeachAssault.beach_assault_outcome({"defendersCleared": true})
	expect.call(not cleared.destroyAttackers and not cleared.destroyLandingCraft
		and cleared.attackersMayKeepExploit and not cleared.mayCombineWithLandedUnits,
		"成功可保留进击但不得合战")


## 18.6b 防御方可在掷骰/展示/付补前改选 ALT；改选后守军必毁、无登陆后移动、不耗补。
static func _test_defender_alt(expect: Callable) -> void:
	var base := {"phase": "combat", "beforeDice": true, "beforeUnitDisplay": true,
		"beforeSupplyPayment": true}
	expect.call(BeachAssault.can_defender_choose_alt(base).ok, "满足三个前置可改选 ALT")
	expect.call(not BeachAssault.can_defender_choose_alt(_with(base, "beforeDice", false)).ok,
		"掷骰后不可改选")
	expect.call(not BeachAssault.can_defender_choose_alt(_with(base, "beforeUnitDisplay", false)).ok,
		"展示后不可改选")
	expect.call(not BeachAssault.can_defender_choose_alt(_with(base, "beforeSupplyPayment", false)).ok,
		"付补后不可改选")
	expect.call(not BeachAssault.can_defender_choose_alt(_with(base, "phase", "movement")).ok,
		"只在滩头突击结算前")
	var outcome := BeachAssault.defender_alt_outcome()
	expect.call(outcome.defendersDestroyed and outcome.noPostLandingMovement
		and outcome.noSupplyCost and outcome.attackersAdvance, "改选 ALT 后的固定结果")
	var bombed := BeachAssault.all_defenders_bombed_alt()
	expect.call(bombed.resolveAsAlt and bombed.noPostLandingMovement, "守军被炸全灭改按 ALT")


static func _with(source: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := source.duplicate(true)
	copy[key] = value
	return copy
