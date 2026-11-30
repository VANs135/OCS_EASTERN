extends RefCounted

## OCS 通规的版本声明与绑定。盘面、表值和作品例外由各机制提供。

const Result := preload("res://scripts/core/result.gd")
const VERSION := "4.3"
# 版本号用于正式续档，生效规则或选项解析不兼容时须更新。
const IMPLEMENTATION_VERSION := 1
const DATA_KEY := "_activeSeriesRules"

const GROUND_TERRAIN := "ground.terrain-cost"
const GROUND_MODES := "ground.modes"
const GROUND_STACKING := "ground.stacking"
const SUPPLY_TRACE := "supply.trace"
const SUPPLY_ATTRITION := "supply.attrition"
const NAVAL_SHIPS := "naval.ships"
const NAVAL_CARRIERS := "naval.carriers"
const NAVAL_COMBAT := "naval.combat"
const NAVAL_LANDING_CRAFT := "naval.landing-craft"
const NAVAL_AMPHIBIOUS := "naval.amphibious"
const NAVAL_BEACH_ASSAULT := "naval.beach-assault"
const NAVAL_PORTS := "naval.ports"
const NAVAL_SEALIFT := "naval.sealift"

const RULES := {
	GROUND_TERRAIN: {
		"source": "OCS v4.3 §6.1d、§6.2", "window": "地面移动、追溯补给",
		"script": preload("res://scripts/rules/series/ground_terrain.gd"),
	},
	GROUND_MODES: {
		"source": "OCS v4.3 §5.4–§5.10、§9.6", "window": "地面移动、战斗与反应",
		"script": preload("res://scripts/rules/series/modes.gd"),
	},
	GROUND_STACKING: {
		"source": "OCS v4.3 §4.8a", "window": "移动阶段末、撤退与进击落点",
		"script": preload("res://scripts/rules/series/stacking.gd"),
	},
	SUPPLY_TRACE: {
		"source": "OCS v4.3 §12.3、§12.6", "window": "补给追溯与 HQ 投送",
		"script": preload("res://scripts/rules/series/supply_network.gd"),
	},
	SUPPLY_ATTRITION: {
		"source": "OCS v4.3 §12.8b–c、Charts p.2", "window": "补给阶段断补损耗",
		"script": preload("res://scripts/rules/series/attrition.gd"),
	},
	NAVAL_SHIPS: {
		"source": "OCS v4.3 §18.1", "window": "海军移动与堆叠",
		"script": preload("res://scripts/rules/series/naval/ships.gd"),
	},
	NAVAL_CARRIERS: {
		"source": "OCS v4.3 §18.2", "window": "航母整备与炮击限制",
		"script": preload("res://scripts/rules/series/naval/carriers.gd"),
	},
	NAVAL_COMBAT: {
		"source": "OCS v4.3 §18.3", "window": "海军轰炸、反舰与舰船 AA",
		"script": preload("res://scripts/rules/series/naval/combat.gd"),
	},
	NAVAL_LANDING_CRAFT: {
		"source": "OCS v4.3 §18.4", "window": "登陆艇装载、DUKW 与 LST 港口",
		"script": preload("res://scripts/rules/series/naval/landing_craft.gd"),
	},
	NAVAL_AMPHIBIOUS: {
		"source": "OCS v4.3 §18.5", "window": "两栖登陆与 ALT",
		"script": preload("res://scripts/rules/series/naval/amphibious.gd"),
	},
	NAVAL_BEACH_ASSAULT: {
		"source": "OCS v4.3 §18.6", "window": "滩头突击结算",
		"script": preload("res://scripts/rules/series/naval/beach_assault.gd"),
	},
	NAVAL_PORTS: {
		"source": "OCS v4.3 §19.0a–e", "window": "港口容量、伤害、修理与补给源",
		"script": preload("res://scripts/rules/series/naval/ports.gd"),
	},
	NAVAL_SEALIFT: {
		"source": "OCS v4.3 §19.0f", "window": "海运容量与两港限制",
		"script": preload("res://scripts/rules/series/naval/sealift.gd"),
	},
}

const OPTIONS := {
	"proportionalLoss": {"source": "OCS v4.3 §21.2", "default": false},
	"supplyCaches": {"source": "OCS v4.3 §21.10", "default": false},
}

## 只在 Godot 侧落地的机制条款登记。RULES 只收两侧都有实现的能力点（由
## packages/series/src/contracts/surface.ts 镜像校验）；尚未进入 TS 通规对外面的模块
## 在这里登记条款，供作品层与用例追溯，不参与 resolve 的必需能力检查。
const CLAUSES := {
	"ground.zoc": {"source": "OCS v4.3 §4.5a", "window": "地面移动、补给追溯、撤退与反应"},
	"overrun": {"source": "OCS v4.3 §8.0–§8.1", "window": "地面移动段与反应移动段"},
	"weather": {"source": "OCS v4.3 §17.0a–d", "window": "回合前天气、补给追溯与飞机整备"},
	"hq": {"source": "OCS v4.3 §13.1a–d", "window": "司令部补给投送、投送范围与工程资格"},
	"artillery": {"source": "OCS v4.3 §13.4a–b", "window": "炮兵炮击资格与括号防御值"},
	"barrage.supply": {"source": "OCS v4.3 §10.1b", "window": "火炮轰炸的补给消耗"},
	"breakout": {"source": "OCS v4.3 §12.8e", "window": "补给阶段突围环节"},
	"engineering": {"source": "OCS v4.3 §13.8b", "window": "普通河流架桥资格"},
	"ground.consolidation": {"source": "OCS v4.3 §13.9", "window": "增援阶段重建/合并窗口"},
	"formation.splitSources": {"source": "OCS v4.3 §13.7a", "window": "补给阶段编队追溯"},
	"airbase.work": {"source": "OCS v4.3 §15.2–§15.4、§13.8d", "window": "机场修建、升级、降级与简易跑道"},
	"combat.terrain": {"source": "OCS v4.3 §9.3–§9.4", "window": "地面战斗与突袭的攻防强度"},
	"combat.special": {"source": "OCS v4.3 §9.14b–f", "window": "进格特殊战斗、延补队崩溃与机场夺取"},
	"supply.transport": {"source": "OCS v4.3 §12.2", "window": "补给装卸、空运与铁路运输"},
	"supply.capture": {"source": "OCS v4.3 §12.11", "window": "进格夺取敌方补给堆"},
	"supply.special": {"source": "OCS v4.3 §12.9a–c", "window": "非战斗单位、指挥部与空军基地整备的补给需求"},
	"sequence.simulcast": {"source": "OCS v4.3 §2.4", "window": "双方宣布的同步操作回合"},
	"visibility.fog": {"source": "OCS v4.3 §4.9a–e、§4.8b", "window": "敌方堆叠检查、堆叠顺序与信息纪律"},
	"modes.reserve": {"source": "OCS v4.3 §5.4a、§5.7", "window": "预备标记按格额度与 25% 移动力"},
	"modes.dg": {"source": "OCS v4.3 §5.10e", "window": "DG 下的轨距转换、工程、工事建造与 HQ 重建"},
	"barrage.observation": {"source": "OCS v4.3 §10.0b", "window": "轰炸观察员与无观察员列横移"},
	"barrage.limits": {"source": "OCS v4.3 §10.0e", "window": "每格/每单位每阶段一次、印刷值与阶段门槛"},
	"phase.reaction": {"source": "OCS v4.3 §7.0", "window": "反应阶段的移动与轰炸"},
	"phase.exploitation": {"source": "OCS v4.3 §11.0", "window": "进击阶段的移动、轰炸与战斗"},
	"air.glider": {"source": "OCS v4.3 §14.10", "window": "滑翔机运输、容量与损失"},
	"naval.carrier": {"source": "OCS v4.3 §18.2c", "window": "航母舰载机任务、移动顺序与随舰转移"},
	"naval.landing": {"source": "OCS v4.3 §18.4d", "window": "登陆艇点数拆分、合并与损失"},
}


static func clause(point: String) -> Dictionary:
	return CLAUSES.get(point, {})


static func resolve(version: Variant, requested: Variant = {}, required: Variant = []) -> Dictionary:
	if not version is String or version != VERSION:
		return Result.failure("series_rules_version", "通规版本 %s 不受支持。当前支持 OCS v%s。" % [str(version), VERSION])
	if not requested is Dictionary or not required is Array:
		return Result.failure("series_rules_declaration", "通规选项须为对象，必需规则点须为列表。")
	var options := {}
	for key: String in OPTIONS:
		options[key] = OPTIONS[key].default
	for key: Variant in requested:
		if not key is String or not OPTIONS.has(key):
			return Result.failure("series_rules_option_unknown", "OCS v%s 无此已登记选项 %s。" % [VERSION, str(key)])
		if not requested[key] is bool:
			return Result.failure("series_rules_option_value", "规则选项 %s 须为布尔值。" % key)
		if requested[key]:
			return Result.failure("series_rules_option_unavailable",
				"规则选项 %s 的原生能力尚未接通。%s" % [key, OPTIONS[key].source])
	for point: Variant in required:
		if not point is String or not RULES.has(point):
			return Result.failure("series_rules_capability", "OCS v%s 缺少必需规则点 %s。" % [VERSION, str(point)])
	var bindings := {}
	for point: String in RULES:
		bindings[point] = RULES[point].script
	options.make_read_only()
	bindings.make_read_only()
	var active := {"version": VERSION, "implementationVersion": IMPLEMENTATION_VERSION,
		"options": options, "bindings": bindings}
	active.make_read_only()
	return Result.success(active)


## 未经过开局装配的既有模块调用直接使用 v4.3 默认能力。
static func implementation(data: Dictionary, point: String) -> Script:
	if data.has(DATA_KEY):
		return data[DATA_KEY].bindings[point]
	return RULES[point].script


static func selection(active: Dictionary) -> Dictionary:
	return {"version": active.version, "implementationVersion": active.implementationVersion,
		"options": active.options.duplicate()}


static func describe(active: Dictionary, point := "") -> Dictionary:
	if point != "" and not RULES.has(point):
		return Result.failure("series_rules_capability", "OCS v%s 无此生效规则点 %s。" % [VERSION, point])
	var points: Array = RULES.keys() if point == "" else [point]
	var sources := {}
	for id: String in points:
		var rule: Dictionary = RULES[id]
		var script: Script = active.bindings[id]
		sources[id] = {"source": rule.source, "window": rule.window, "module": script.resource_path}
	var option_sources := {}
	for key: String in OPTIONS:
		option_sources[key] = OPTIONS[key].source
	var description := selection(active)
	description.merge({"series": "OCS", "optionSources": option_sources, "rules": sources})
	return Result.success(description)
