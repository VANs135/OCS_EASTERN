extends RefCounted

## OCS v4.3 §2.4 — 同步操作回合：双方都宣布后同时执行回合流程，禁止战斗、轰炸与任何攻击/袭击行为。
## 判定在 `scripts/rules/series/simulcast.gd`；对局入口的宣告与状态写入待协议接入。

const Simulcast := preload("res://scripts/rules/series/simulcast.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_declaration(expect)
	_test_forbidden(expect)
	_test_allowed(expect)
	_test_phases(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("sequence.simulcast")
	expect.call(not clause.is_empty(), "规则集登记同步操作回合条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §2.4", "同步操作回合覆盖 2.4")
	expect.call(not SeriesRules.RULES.has("sequence.simulcast"), "仅 Godot 侧落地的同步操作不冒充两侧能力点")


static func _test_declaration(expect: Callable) -> void:
	expect.call(Simulcast.can_declare({"axis": true, "soviet": true}).ok, "双方都同意才能宣布同步操作回合")
	expect.call(not Simulcast.can_declare({"axis": true, "soviet": false}).ok, "单方同意不能宣布同步操作回合")
	expect.call(not Simulcast.can_declare({"axis": false, "soviet": false}).ok, "双方都不同意不能宣布")
	expect.call(Simulcast.can_declare({"axis": true, "soviet": true}).rule == "2.4",
		"同步操作宣告带条款号")
	expect.call(Simulcast.sides_act_together(), "同步操作回合双方同时行动")


static func _test_forbidden(expect: Callable) -> void:
	for action: String in ["combat", "barrage", "overrun", "air-strike", "naval-attack", "raid"]:
		expect.call(not Simulcast.action_allowed(action), "2.4 同步操作回合禁止 %s" % action)


static func _test_allowed(expect: Callable) -> void:
	for action: String in ["aircraft-refit", "reinforcement", "ground-move", "supply", "fuel", "cleanup"]:
		expect.call(Simulcast.action_allowed(action), "2.4 同步操作回合允许 %s" % action)


static func _test_phases(expect: Callable) -> void:
	for phase: String in ["reaction", "combat", "exploitation"]:
		expect.call(Simulcast.phase_skippable(phase), "2.4 同步操作回合跳过 %s 阶段" % phase)
	for phase: String in ["aircraft-refit", "reinforcement", "movement", "supply", "cleanup"]:
		expect.call(not Simulcast.phase_skippable(phase), "2.4 同步操作回合保留 %s 阶段" % phase)
