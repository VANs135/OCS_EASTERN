extends RefCounted

## OCS v4.3 18–19 海军通规前置：阶段轰炸来源、海军常量、判定结果适配、留白登记、
## 能力点与 ALT／港口伤害表登记。TypeScript 对照：packages/series/src/naval 与
## packages/series/src/fire-timing.ts。

const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const Constants := preload("res://scripts/rules/series/constants.gd")
const FireTiming := preload("res://scripts/rules/series/fire_timing.gd")
const Verdict := preload("res://scripts/rules/series/naval_verdict.gd")
const Blanks := preload("res://scripts/rules/series/naval_blanks.gd")
const Rules := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")

const CAPABILITIES := [
	"naval.ships", "naval.carriers", "naval.combat", "naval.landing-craft",
	"naval.amphibious", "naval.beach-assault", "naval.ports", "naval.sealift",
]

const CONSTANTS := {
	"naval.speed.fast": 20,
	"naval.speed.slow": 10,
	"naval.speed.damagedSingle": 10,
	"naval.speed.dukw": 8,
	"naval.stepMp": 1,
	"naval.carrier.damagedRefit": 2,
	"naval.lstPort.capacitySp": 1,
	"naval.dukw.formMultiplier": 3,
	"naval.beachAssault.reLimit": 3,
	"naval.beachAssault.virtualFactor": 0.5,
	"naval.postLanding.movementFactor": 0.5,
	"port.maxHits": 4,
	"port.supplyMinT": 4,
}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_fire_timing(expect)
	_test_constants(expect)
	_test_verdict(expect)
	_test_blanks(expect)
	_test_registration(expect)
	_test_tables(expect)


## OCS 10.0e-C/E：海军轰炸只出现在移动／反应／进击的轰炸环节，战斗阶段禁止。
static func _test_fire_timing(expect: Callable) -> void:
	expect.call(FireTiming.allows_barrage_source("movement", "naval"), "移动阶段允许海军轰炸")
	expect.call(FireTiming.allows_barrage_source("reaction", "naval"), "反应阶段允许海军轰炸")
	expect.call(FireTiming.allows_barrage_source("exploitation", "naval"), "进击阶段允许海军轰炸")
	expect.call(not FireTiming.allows_barrage_source("combat", "naval"), "战斗阶段禁止海军轰炸")
	expect.call(FireTiming.allows_barrage_source("reaction", "artillery"), "反应阶段允许火炮")
	expect.call(not FireTiming.allows_barrage_source("movement", "artillery"), "移动阶段不列火炮")
	expect.call(not FireTiming.allows_barrage_source("combat", "air"), "战斗阶段禁止空军轰炸")
	expect.call(not FireTiming.allows_barrage_source("unknown", "naval"), "未知阶段不列轰炸来源")


## 20/10/8 MP、港口命中上限 4 等值写进通规常量表，且带条款来源。
static func _test_constants(expect: Callable) -> void:
	for key: String in CONSTANTS:
		expect.call(Constants.VALUES.has(key), "常量表登记 %s" % key)
		if not Constants.VALUES.has(key):
			continue
		var actual: Variant = Constants.value_of(key)
		expect.call(is_equal_approx(float(actual), float(CONSTANTS[key])), "%s = %s" % [key, str(CONSTANTS[key])])
		var rule := str(Constants.VALUES[key].rule)
		expect.call(rule.begins_with("OCS v4.3 §18") or rule.begins_with("OCS v4.3 §19"),
			"%s 指向海军／港口条款" % key)
		expect.call(Constants.VALUES[key].get("overridableAt", []).is_empty(), "%s 默认不许高层覆盖" % key)


## NavalVerdict 与 Godot Result 两种结果形状之间的适配。
static func _test_verdict(expect: Callable) -> void:
	var pass_verdict := Verdict.accept("18.1a")
	expect.call(pass_verdict.ok and pass_verdict.rule == "18.1a" and str(pass_verdict.blank) == "",
		"通过判定保留条款且无留白")
	var refused := Verdict.reject("18.1b", "不能与敌方舰船同格")
	expect.call(not refused.ok and refused.rule == "18.1b" and refused.reason == "不能与敌方舰船同格",
		"拒绝判定保留条款与原因")
	var blank := Verdict.reject("18.1c", "未定义", "sea-hex-definitions")
	expect.call(blank.blank == "sea-hex-definitions", "拒绝判定保留留白 id")
	var ok_with_blank := Verdict.accept("18.3b", "naval-facility-turn-limit")
	expect.call(ok_with_blank.ok and ok_with_blank.blank == "naval-facility-turn-limit",
		"通过判定也可登记留白")
	var converted := Verdict.to_result(blank)
	expect.call(not converted.ok and converted.errorCode == "naval:18.1c"
		and converted.errorMessage == "未定义", "拒绝判定可适配为 Result 失败")
	var converted_ok := Verdict.to_result(pass_verdict)
	expect.call(converted_ok.ok and converted_ok.value.rule == "18.1a",
		"通过判定可适配为 Result 成功")


## NAVAL_BLANKS 全量保留，判定以同一 id 返回。
static func _test_blanks(expect: Callable) -> void:
	expect.call(Blanks.NAVAL_BLANKS.size() == 22, "留白清单保留 22 条")
	for blank_id: String in ["sea-hex-definitions", "ship-zoc", "alt-table", "blockade",
			"port-capture-reset", "sealift-interception"]:
		expect.call(Blanks.NAVAL_BLANKS.has(blank_id), "留白清单含 %s" % blank_id)
		expect.call(not str(Blanks.NAVAL_BLANKS.get(blank_id, "")).is_empty(), "%s 有说明" % blank_id)
	var verdict := Blanks.blank_verdict("alt-table", "18.5f")
	expect.call(not verdict.ok and verdict.blank == "alt-table"
		and verdict.reason == Blanks.NAVAL_BLANKS["alt-table"], "留白判定带 id 与原文说明")


## 能力点与 GDScript RULES / TypeScript surface.ts 同键；S0 只登记模块骨架。
static func _test_registration(expect: Callable) -> void:
	expect.call(SeriesRules.RULES.size() >= CAPABILITIES.size(), "通规 RULES 登记海军能力点")
	for point: String in CAPABILITIES:
		expect.call(SeriesRules.RULES.has(point), "RULES 含 %s" % point)
		if not SeriesRules.RULES.has(point):
			continue
		var entry: Dictionary = SeriesRules.RULES[point]
		expect.call(str(entry.source).begins_with("OCS v4.3 §18")
			or str(entry.source).begins_with("OCS v4.3 §19"), "%s 带海军条款来源" % point)
		expect.call(not str(entry.window).is_empty(), "%s 有启用窗口" % point)
		expect.call(str(entry.script.resource_path).begins_with("res://scripts/rules/series/naval/"),
			"%s 绑定 naval 子目录模块" % point)


## ALT 与港口伤害表只登记出处；表值由数据层装载（ALT 值与命中百分比均为待核原文）。
static func _test_tables(expect: Callable) -> void:
	var compiled := Rules.compile("4.3", [])
	expect.call(compiled.ok, "含海军常量与表时仍可编译 OCS v4.3")
	if not compiled.ok:
		return
	var alt := Rules.table(compiled.value, "alt")
	expect.call(alt.ok and alt.value.rule == "OCS v4.3 §18.5f"
		and alt.value.value == null, "ALT 表登记 §18.5f，表值待数据层注入")
	var damage := Rules.table(compiled.value, "portDamage")
	expect.call(damage.ok and damage.value.rule == "OCS v4.3 §19.0b"
		and damage.value.value == null, "港口伤害表登记 §19.0b，表值待数据层注入")
