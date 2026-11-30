extends RefCounted

## OCS v4.3 §4.9a–e、§4.8b — 战雾与信息展示纪律。
## 结构对照斯摩棱斯克已验收的 fog 规则：可见性、观察方视角、已知信息与隐藏口径一致。

const Fog := preload("res://scripts/rules/series/fog_of_war.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const NO_ENEMY_ADJACENT := {"enemyGroundUnitAdjacent": false}
const ENEMY_ADJACENT := {"enemyGroundUnitAdjacent": true}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_visibility(expect)
	_test_stack_order(expect)
	_test_combat_reveal(expect)
	_test_policy(expect)
	_test_helpers(expect)


static func _unit(overrides: Dictionary = {}) -> Dictionary:
	var unit := {"side": "axis", "kind": "ground", "isCombat": true, "attackCapable": true,
		"inCombatMode": true, "projectsZoc": true}
	for key: Variant in overrides:
		unit[key] = overrides[key]
	return unit


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("visibility.fog")
	expect.call(not clause.is_empty(), "规则集登记战雾条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §4.9a–e、§4.8b", "战雾条款覆盖 4.9a–e 与 4.8b")
	expect.call(not SeriesRules.RULES.has("visibility.fog"), "仅 Godot 侧落地的战雾不冒充两侧能力点")


static func _test_visibility(expect: Callable) -> void:
	var stack := [_unit({"id": "top"}), _unit({"id": "hidden-1"}), _unit({"id": "hidden-2"})]
	var display: Dictionary = Fog.hex_display({"viewer": "soviet", "hex": {"col": 1, "row": 1},
		"units": stack, "facts": NO_ENEMY_ADJACENT})
	expect.call(str(display.mode) == "topOnly", "4.9a 敌方堆叠只给可见层")
	expect.call(str(display.top.get("id", "")) == "top", "4.9a 只见最上方战斗模式的可攻击单位")
	expect.call(display.stackSizeHidden == true, "4.9a 不透露敌方堆叠枚数")
	expect.call(display.denied == Fog.HIDDEN_FROM_OPPONENT, "4.9a 明示隐藏部队储备与损失军力")
	var no_zoc := [_unit({"id": "non-combat", "isCombat": false, "attackCapable": false, "projectsZoc": false}),
		_unit({"id": "top-combat", "projectsZoc": false, "inCombatMode": false}),
		_unit({"id": "lower-combat", "projectsZoc": false, "inCombatMode": false})]
	expect.call(str(Fog.top_combat_unit_of(no_zoc).get("id", "")) == "top-combat",
		"4.9a 全堆叠无 ZOC 时退为最上方战斗单位")
	var zoc_below := [_unit({"id": "dg-unit", "inCombatMode": false, "projectsZoc": false, "dg": true}),
		_unit({"id": "zoc-unit"})]
	expect.call(str(Fog.top_combat_unit_of(zoc_below).get("id", "")) == "zoc-unit",
		"4.9a 有 ZOC 时跳过非战斗模式的最上方单位")
	var planes := [_unit({"id": "ground"}),
		_unit({"id": "plane-inactive", "kind": "air", "isCombat": false, "attackCapable": false,
			"projectsZoc": false, "airStatus": "inactive"}),
		_unit({"id": "plane-active", "kind": "air", "isCombat": false, "attackCapable": false,
			"projectsZoc": false, "airStatus": "active"})]
	expect.call(Fog.top_active_plane_of(planes.slice(0, 2)) == null, "4.9a 非激活飞机不作为最上方激活飞机")
	expect.call(str(Fog.top_active_plane_of(planes.slice(2)).get("id", "")) == "plane-active",
		"4.9a 可见最上方的激活飞机")
	expect.call(Fog.visible_unit_ids({"viewer": "soviet", "units": planes}) == ["ground", "plane-active"],
		"4.9a 敌方格只画最上方战斗单位与最上方激活飞机")
	var own := Fog.hex_display({"viewer": "axis", "hex": {}, "units": stack, "facts": NO_ENEMY_ADJACENT})
	expect.call(str(own.mode) == "full" and (own.units as Array).size() == 3, "4.9a 本方堆叠完全可见")
	var solo := Fog.hex_display({"viewer": null, "hex": {}, "units": stack, "facts": NO_ENEMY_ADJACENT})
	expect.call(str(solo.mode) == "full", "单人局不裁剪堆叠")
	var flags := Fog.hex_display({"viewer": "soviet", "hex": {}, "facts": NO_ENEMY_ADJACENT,
		"units": [_unit({"id": "top", "mode": "strat", "dg": true, "outOfSupply": true,
			"steps": 1, "printedSteps": 3, "internalStocks": "low"})]})
	expect.call(flags.topFlags == {"strat": true, "dg": true, "outOfSupply": true},
		"4.9a 可知战略模式、DG 与断补")
	expect.call(flags.hasZoc == true, "4.8b 必须告知对手该格是否产生 ZOC")


static func _test_stack_order(expect: Callable) -> void:
	var zoc_below: Array = Fog.stack_order_issues(
		[_unit({"id": "top", "projectsZoc": false, "inCombatMode": false}), _unit({"id": "zoc"})],
		NO_ENEMY_ADJACENT)
	expect.call(zoc_below[0].detail.contains("4.8b C"), "4.8b C 有 ZOC 的单位应在最上方")
	var hq := _unit({"id": "hq", "name": "HQ 9th Army", "projectsZoc": false, "inCombatMode": false})
	var other := _unit({"id": "inf", "projectsZoc": false, "inCombatMode": false})
	expect.call(Fog.stack_order_issues([hq, other], NO_ENEMY_ADJACENT).is_empty(),
		"4.8b D 无敌方地面单位相邻时指挥部可置顶")
	expect.call(Fog.stack_order_issues([hq, other], ENEMY_ADJACENT)[0].detail.contains("4.8b D"),
		"4.8b D 相邻有敌方地面单位时指挥部不得置顶")
	var plane_below: Array = Fog.stack_order_issues(
		[_unit({"id": "g"}), _unit({"id": "p", "kind": "air", "airStatus": "active", "projectsZoc": false})],
		NO_ENEMY_ADJACENT)
	expect.call(plane_below[0].detail.contains("4.8b E"), "4.8b E 激活飞机应在所有地面单位上方")
	var hedgehog_below: Array = Fog.stack_order_issues(
		[_unit({"id": "g"}), _unit({"id": "hh", "isHedgehog": true, "isCombat": false,
			"attackCapable": false, "projectsZoc": false})], NO_ENEMY_ADJACENT)
	expect.call(hedgehog_below[0].detail.contains("4.8b F"), "4.8b F 环形工事应在最上方")
	expect.call(Fog.stack_order_issues([_unit({"id": "zoc"}), _unit({"id": "other", "projectsZoc": false})],
		NO_ENEMY_ADJACENT).is_empty(), "合规堆叠不提示")


static func _test_combat_reveal(expect: Callable) -> void:
	var reveal: Dictionary = Fog.combat_reveal({"actionRating": 4, "atEffects": "heavy", "totalStrength": 20})
	expect.call(reveal.actionRating == 4 and reveal.totalStrength == 20.0, "4.9b 公开行动值与战斗值总值")
	expect.call(reveal.atEffects == "heavy" and reveal.countersRevealed == false,
		"4.9b 公开反坦克效果但不展示算子")
	var display := Fog.hex_display({"viewer": "soviet", "hex": {}, "units": [_unit({"id": "enemy"})],
		"facts": NO_ENEMY_ADJACENT, "reveal": reveal})
	expect.call(display.reveal == reveal, "4.9b 参战格附上公开数值")
	var quiet := Fog.hex_display({"viewer": "soviet", "hex": {}, "units": [_unit({"id": "enemy"})],
		"facts": NO_ENEMY_ADJACENT})
	expect.call(quiet.reveal == null, "未参战不公开数值")


static func _test_policy(expect: Callable) -> void:
	var none: Dictionary = Fog.hidden_info_policy([
		{"item": "地图外盒是否隐藏（1.4）", "adopted": null},
		{"item": "秘密掷骰（4.9e）", "adopted": false},
	])
	expect.call(none.hideOffMapBoxes == false and none.secretRolls == false and none.simulcast == false,
		"未作答与不采纳都按默认态关闭")
	expect.call((none.optionalRules as Array).is_empty() and none.detail.contains("未启用"),
		"未启用纪律时给出默认说明")
	var keys := ["4.1a", "4.1b", "4.2a"]
	var all: Dictionary = Fog.hidden_info_policy([
		{"item": "地图外盒是否隐藏（1.4）", "adopted": true},
		{"item": "秘密掷骰（4.9e）", "adopted": true},
		{"item": "同步操作回合（2.4）", "adopted": true},
		{"item": "可选规则与房规（4.1a、4.1b、4.1c）", "adopted": true},
	], keys)
	expect.call(all.hideOffMapBoxes and all.secretRolls and all.simulcast, "全部采纳时开启三项纪律")
	expect.call(all.optionalRules == ["4.1a", "4.1b"], "只列确实被采纳的可选规则键")
	expect.call(all.detail.contains("地图外盒对对手隐藏") and all.detail.contains("掷骰秘密进行"),
		"纪律说明列出生效项")
	var secret: Dictionary = Fog.hidden_info_policy([{"item": "秘密掷骰（4.9e）", "adopted": true}])
	expect.call(Fog.roll_visible_to({"viewer": "axis", "rollingSide": "axis", "policy": secret}),
		"4.9e 掷骰方可见自己的骰面")
	expect.call(not Fog.roll_visible_to({"viewer": "soviet", "rollingSide": "axis", "policy": secret}),
		"4.9e 秘密掷骰时对手不可见骰面")
	expect.call(Fog.roll_visible_to({"viewer": "soviet", "rollingSide": "axis",
		"policy": Fog.hidden_info_policy([])}), "4.9e 默认公开掷骰")


static func _test_helpers(expect: Callable) -> void:
	expect.call(Fog.other_side("axis") == "soviet" and Fog.other_side("soviet") == "axis",
		"2.2 切方辅助：另一方")
	expect.call(Fog.side_label("axis") == "轴心国" and Fog.side_label("soviet") == "苏联",
		"2.2 切方辅助：方名")
