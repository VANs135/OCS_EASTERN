extends RefCounted

## OCS v4.3 §18.3 海军战斗与舰炮支援。
## TypeScript 对照：packages/series/tests/naval-combat.test.mjs。

const Combat := preload("res://scripts/rules/series/naval/combat.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_bombard_window(expect)
	_test_bombard_limits(expect)
	_test_coastal_artillery(expect)
	_test_ground_barrage(expect)
	_test_volley(expect)
	_test_target_rule(expect)
	_test_torpedo(expect)
	_test_ship_aa(expect)
	_test_coastal_result(expect)


## 18.3a/10.0e-C/E：只在移动／反应／进击的轰炸环节，战斗阶段禁止。
static func _test_bombard_window(expect: Callable) -> void:
	for phase: String in ["movement", "reaction", "exploitation"]:
		expect.call(Combat.can_naval_bombard({"phase": phase, "source": "ship",
			"target": "groundUnit"}).ok, "%s 阶段可对地轰炸" % phase)
	expect.call(not Combat.can_naval_bombard({"phase": "combat", "source": "ship",
		"target": "groundUnit"}).ok, "战斗阶段禁止海军轰炸")


## 18.3a 每舰每阶段一次；18.3a-B 每舰每回合对地面单位一次；设施登记留白。
static func _test_bombard_limits(expect: Callable) -> void:
	expect.call(not Combat.can_naval_bombard({"phase": "movement", "source": "ship",
		"target": "groundUnit", "usedBarrageThisPhase": true}).ok, "每舰每阶段一次")
	expect.call(not Combat.can_naval_bombard({"phase": "movement", "source": "ship",
		"target": "groundUnit", "usedGroundBarrageThisTurn": true}).ok, "每回合对地一次")
	var facility := Combat.can_naval_bombard({"phase": "movement", "source": "ship",
		"target": "facility", "usedGroundBarrageThisTurn": true})
	expect.call(facility.ok and facility.blank == "naval-facility-turn-limit",
		"设施目标暂不套用回合限制并登记留白")


## 18.3g 岸防火炮：对舰不耗补且不得同时对地；对地按正常火炮规则。
static func _test_coastal_artillery(expect: Callable) -> void:
	expect.call(Combat.can_naval_bombard({"phase": "movement", "source": "coastalArtillery",
		"target": "ship"}).ok, "岸防火炮对舰可轰炸")
	expect.call(not Combat.can_naval_bombard({"phase": "movement", "source": "coastalArtillery",
		"target": "ship", "usedGroundBarrageThisTurn": true}).ok, "对地后不能再炸舰")
	expect.call(not Combat.can_naval_bombard({"phase": "movement", "source": "coastalArtillery",
		"target": "groundUnit"}).ok, "移动阶段岸防火炮不能对地")
	expect.call(Combat.can_naval_bombard({"phase": "combat", "source": "coastalArtillery",
		"target": "groundUnit"}).ok, "战斗阶段岸防火炮可对地")
	expect.call(not Combat.can_naval_bombard({"phase": "combat", "source": "coastalArtillery",
		"target": "groundUnit", "usedAgainstShipsThisPhase": true}).ok, "同阶段不得既炸舰又炸地")


## 18.3b Charts 对地减损：1/2 与 [1/2] 改 DG、1 改 1/2、2 改 1；设施不降效。
static func _test_ground_barrage(expect: Callable) -> void:
	for code: String in ["1/2", "[1/2]"]:
		var result := Combat.naval_ground_barrage_result(code, "groundUnit")
		expect.call(result.code == "DG" and result.converted, "%s 改 DG" % code)
	var half := Combat.naval_ground_barrage_result("1", "groundUnit")
	expect.call(half.code == "1/2" and half.converted, "1 改 1/2")
	var one := Combat.naval_ground_barrage_result("2", "groundUnit")
	expect.call(one.code == "1" and one.converted, "2 改 1")
	var dg := Combat.naval_ground_barrage_result("DG", "groundUnit")
	expect.call(dg.code == "DG" and not dg.converted, "DG 不再转换")
	var facility := Combat.naval_ground_barrage_result("1", "facility")
	expect.call(facility.code == "1" and not facility.converted, "设施不降效")


## 18.3c 反舰强度：飞机轰炸值 ×2，汇总后除以目标防护值。
static func _test_volley(expect: Callable) -> void:
	expect.call(is_equal_approx(Combat.anti_ship_volley_strength([
		{"source": "air", "bombardment": 4}, {"source": "ship", "bombardment": 6}], 2.0), 7.0),
		"飞机 ×2 后除以防护值 2")
	expect.call(is_equal_approx(Combat.anti_ship_volley_strength([
		{"source": "ship", "bombardment": 6}]), 6.0), "未印防护值按 1")
	expect.call(is_equal_approx(Combat.anti_ship_volley_strength([
		{"source": "coastalArtillery", "bombardment": 3}], 0.5), 6.0), "除以 0.5 防护值")


## 18.3c-D：舰船目标由攻击方选，登陆艇随机且整堆视为一艘；每舰每阶段只被选一次。
static func _test_target_rule(expect: Callable) -> void:
	var ship := Combat.anti_ship_target_rule({"kind": "ship"})
	expect.call(ship.selectBy == "attacker" and not ship.has("consolidatedAsOneShip"), "舰船由攻击方选")
	var lst := Combat.anti_ship_target_rule({"kind": "lst"})
	expect.call(lst.selectBy == "random" and lst.consolidatedAsOneShip == true,
		"登陆艇随机且整堆一艘")
	expect.call(Combat.can_target_ship_this_phase({"targetedThisPhase": false}).ok, "本阶段未被选可作目标")
	expect.call(not Combat.can_target_ship_this_phase({"targetedThisPhase": true}).ok,
		"本阶段已被选则拒绝")


## 18.3e 鱼雷机只能炸舰、不能炸陆地；登陆艇是否算舰登记留白。
static func _test_torpedo(expect: Callable) -> void:
	for target: String in ["groundUnit", "facility"]:
		expect.call(not Combat.torpedo_bomber_target_allowed({"target": target}).ok,
			"鱼雷机不能炸 %s" % target)
	expect.call(Combat.torpedo_bomber_target_allowed({"target": "ship"}).ok, "鱼雷机可炸舰")
	var craft := Combat.torpedo_bomber_target_allowed({"target": "landingCraft"})
	expect.call(not craft.ok and craft.blank == "torpedo-vs-landingcraft", "登陆艇登记留白")
	expect.call(Combat.torpedo_bomber_target_allowed({"target": "landingCraft",
		"landingCraftCountsAsShip": true}).ok, "注入登陆艇算舰后可炸")


## 18.3f 舰船 AA 计入该格所有空军任务；同格多舰叠加方式未定，须注入。
static func _test_ship_aa(expect: Callable) -> void:
	expect.call(Combat.hex_ship_aa([]).value == 0, "无舰船 AA 为 0")
	expect.call(Combat.hex_ship_aa([3]).value == 3, "单舰直接取值")
	var stacked := Combat.hex_ship_aa([3, 4])
	expect.call(not stacked.ok and stacked.blank == "ship-aa-stacking", "多舰叠加登记留白")
	var summed := Combat.hex_ship_aa([3, 4], func(values: Array) -> int:
		var total := 0
		for value: Variant in values:
			total += int(value)
		return total)
	expect.call(summed.ok and summed.value == 7, "注入聚合函数后求和")


## 18.3g-C 舰船炸岸防火炮：视为有观察员；军力损失摧毁单位，DG 忽略。
static func _test_coastal_result(expect: Callable) -> void:
	var step := Combat.resolve_ship_bombard_vs_coastal_artillery({"stepLoss": 1})
	expect.call(step.destroyed and not step.dgIgnored, "军力损失摧毁岸防火炮")
	var dg := Combat.resolve_ship_bombard_vs_coastal_artillery({"dg": true})
	expect.call(not dg.destroyed and dg.dgIgnored, "DG 结果忽略")
