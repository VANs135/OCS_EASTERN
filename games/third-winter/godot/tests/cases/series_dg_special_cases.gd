extends RefCounted

## OCS v4.3 §5.10e — DG 下的特殊功能：朝向战斗面时，轨距转换、工程与 HQ 重建仍可执行；
## 非工程单位的工事建造不可用。判定在 `scripts/rules/series/modes.gd`。

const Modes := preload("res://scripts/rules/series/modes.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_engineer(expect)
	_test_rebuild(expect)
	_test_ability_matrix(expect)


static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("modes.dg")
	expect.call(not clause.is_empty(), "规则集登记 DG 特殊功能条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §5.10e", "DG 特殊功能覆盖 5.10e")
	expect.call(not SeriesRules.RULES.has("modes.dg"), "仅 Godot 侧落地的 DG 特殊功能不冒充两侧能力点")


static func _test_engineer(expect: Callable) -> void:
	expect.call(Modes.can_engineer({"marker": "dg", "face": "combat"}), "5.10e DG 朝战斗面仍可工程")
	expect.call(not Modes.can_engineer({"marker": "dg", "face": "move"}), "5.10e DG 朝移动面不可工程")
	expect.call(Modes.can_engineer({"face": "combat"}), "5.10e 无标记且朝战斗面可工程")


static func _test_rebuild(expect: Callable) -> void:
	expect.call(Modes.can_rebuild({"marker": "dg", "face": "combat"}), "5.10e DG 朝战斗面仍可 HQ 重建")
	expect.call(not Modes.can_rebuild({"marker": "dg", "face": "move"}), "5.10e DG 朝移动面不可 HQ 重建")
	expect.call(Modes.can_rebuild({"face": "move"}), "5.10e 非 DG 时 HQ 重建不受朝向限制")


static func _test_ability_matrix(expect: Callable) -> void:
	expect.call(Modes.can_special_ability({"marker": "dg", "face": "combat"}, "railConversion", false),
		"5.10e DG 朝战斗面可轨距转换")
	expect.call(Modes.can_special_ability({"marker": "dg", "face": "combat"}, "engineering", false),
		"5.10e DG 朝战斗面可工程")
	expect.call(Modes.can_special_ability({"marker": "dg", "face": "combat"}, "hqRebuild", false),
		"5.10e DG 朝战斗面可 HQ 重建")
	expect.call(not Modes.can_special_ability({"marker": "dg", "face": "combat"}, "hedgehogConstruction", false),
		"5.10e 非工程单位在 DG 下不可建造工事")
	expect.call(Modes.can_special_ability({"marker": "dg", "face": "combat"}, "hedgehogConstruction", true),
		"5.10e 工程单位在 DG 朝战斗面仍可建造工事")
	expect.call(not Modes.can_special_ability({"marker": "dg", "face": "move"}, "railConversion", false),
		"5.10e DG 朝移动面不可轨距转换")
	expect.call(Modes.can_special_ability({"face": "move"}, "hedgehogConstruction", false),
		"5.10e 非 DG 时工事建造按其它条款判定，不由此条阻断")
