extends RefCounted

## 剧本 02「诸神的黄昏」作品层：开局包、初设收口、首回合天气、p.11 跳表与胜利阈值。
## 数据缺失不进断言；缺口由场景包 campaign.gaps 与盘点文档登记。

const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperVictory := preload("res://works/third-winter/rules/dnieper_victory.gd")
const Rules := preload("res://works/third-winter/scenarios/02-gotterdammerung/gotterdammerung_rules.gd")

const PACK := "../../../dist/godot/02-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _pack(expect)
	if data.is_empty():
		return
	_test_pack(data, expect)
	_test_setup_and_weather(data, expect)
	_test_first_turn_skips(data, expect)
	_test_rules(data, expect)


static func _pack(expect: Callable) -> Dictionary:
	var text := FileAccess.get_file_as_string(PACK)
	var parsed: Variant = JSON.parse_string(text)
	var ok := parsed is Dictionary
	expect.call(ok, "02 开局包可读")
	return parsed if ok else {}


static func _test_pack(data: Dictionary, expect: Callable) -> void:
	expect.call(str(data.get("scenarioId", "")) == "02-gotterdammerung", "02 包标识")
	expect.call((data.get("hexIds", []) as Array).size() > 8000, "02 包覆盖 A–D 全图")
	expect.call((data.opening.get("units", {}) as Dictionary).size() == 936, "02 导出 936 枚地面算子")
	expect.call((data.opening.get("pool", []) as Array).size() == 99, "02 保留 99 架待放置飞机")
	expect.call((data.opening.get("airBases", []) as Array).size() == 66, "02 机场标记 66 处")
	expect.call((data.opening.get("hedgehogs", []) as Array).size() == 16, "02 工事标记 16 处")
	expect.call((data.opening.get("railheads", []) as Array).size() == 10, "02 铁路端点 10 处")
	var dumps: Dictionary = data.opening.get("dumps", {})
	var tokens := 0
	for id: String in dumps:
		tokens += int(dumps[id].get("tokens", 0))
	expect.call(tokens == 84, "02 盘面补给点共 84 SP（原文 85，D19.34 不在图内）")
	expect.call(int(data.opening.get("turns", 0)) == 27, "02 回合数 27")
	expect.call(str(data.opening.get("weather", {}).get("ground", "")) == "freeze", "02 首回合封冻")
	var campaign: Dictionary = data.get("campaign", {})
	expect.call((campaign.get("fronts", []) as Array).size() == 3, "02 初设三个方面军（第 4 方面军第 20 回合增援）")
	expect.call(str(campaign.fronts[0].get("posture", "")) == "offensive", "02 第 1 方面军进攻姿态")
	expect.call(int(campaign.fronts[2].get("turnsInPosture", 0)) > 3, "02 第 3 方面军已退守超过 3 回合")
	expect.call((campaign.get("barrageMarkers", []) as Array).size() == 3, "02 炮击标记三份")
	expect.call(int(campaign.barrageMarkers[2].get("trackSlot", 0)) == 1, "02 第 3 方面军炮击在 1 格")
	expect.call(int(campaign.get("vp", {}).get("start", 0)) == 2, "02 起始 VP 2")
	expect.call((campaign.get("events", {}).get("table", {}).get("common", []) as Array).size() > 0, "02 复用战役事件表")


static func _test_setup_and_weather(data: Dictionary, expect: Callable) -> void:
	var opened: Dictionary = LocalSession.open(data, 21.0)
	expect.call(opened.ok, "02 会话可打开")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(str(session.view().get("phaseId", "")) == "setup", "02 开局停在初设")
	expect.call(str(session.view().get("actor", "")) == "soviet", "02 初设观察方为苏军")
	var axis: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "complete-campaign-setup", "side": "axis"}})
	expect.call(axis.ok, "02 轴心可结束初设")
	var soviet: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "complete-campaign-setup", "side": "soviet"}})
	expect.call(soviet.ok, "02 苏军可结束初设")
	if not soviet.ok:
		return
	expect.call(str(soviet.value.get("phaseId", "")) == "pre-turn/weather", "02 初设后进入天气")
	var weather: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "determine-campaign-weather"}})
	expect.call(weather.ok, "02 首回合天气可结算")
	if not weather.ok:
		return
	var state: Dictionary = session.state()
	expect.call(str(state.weather.get("ground", "")) == "freeze", "02 首回合地面封冻")
	expect.call(str(state.weather.get("flight", "")) == "none", "02 首回合无飞行")
	expect.call(int(state.get("totalTurns", 0)) == 27, "02 状态机回合上限 27")
	expect.call(str(state.when.get("scenarioId", "")) == "02-gotterdammerung", "02 状态机场景号")


static func _test_first_turn_skips(data: Dictionary, expect: Callable) -> void:
	expect.call(DnieperCampaign.first_turn_skip(data, {"turn": 1}, "supply"), "02 首回合跳过补给表")
	var state := {"turn": 1, "cursor": {"phase": "reinforcement", "phasing": "soviet"},
		"reinforcement": {"stage": "ordinary", "window": {"segment": "supply", "supplyAward": null}}}
	var supply: Dictionary = DnieperCampaign.apply(state, "soviet",
		{"type": DnieperCampaign.SKIP_SUPPLY}, data)
	expect.call(supply.ok, "02 跳过补给表可执行")
	if supply.ok:
		expect.call(str(supply.value.reinforcement.window.segment) == "variable-replacements",
			"02 跳补给后进入补员段")
		var replacement: Dictionary = DnieperCampaign.apply(supply.value, "soviet",
			{"type": DnieperCampaign.SKIP_REPLACEMENTS}, data)
		expect.call(replacement.ok, "02 跳过补员表可执行")
		if replacement.ok:
			expect.call(str(replacement.value.reinforcement.window.segment) == "rebuild-consolidate",
				"02 跳补员后进入重建段")
	var on_turn_two: Dictionary = DnieperCampaign.apply({"turn": 2,
		"cursor": {"phase": "reinforcement", "phasing": "soviet"},
		"reinforcement": {"stage": "ordinary", "window": {"segment": "supply"}}},
		"soviet", {"type": DnieperCampaign.SKIP_SUPPLY}, data)
	expect.call(not on_turn_two.ok, "02 跳表只限首回合")


static func _test_rules(data: Dictionary, expect: Callable) -> void:
	expect.call(Rules.SCENARIO == "02-gotterdammerung", "02 专规模块场景号")
	expect.call(Rules.BRIDGES.intact.has("D35.13"), "02 D35.13 桥完整")
	expect.call(Rules.BRIDGES.destroyed.has("D25.04"), "02 D25.04 桥被毁")
	expect.call(int(Rules.VICTORY.start) == 2, "02 专规起始 VP")
	expect.call(DnieperVictory.result_for(12) == "soviet", "02 ≥12 苏军胜")
	expect.call(DnieperVictory.result_for(6) == "axis", "02 ≤6 轴心胜")
	expect.call(DnieperVictory.result_for(7) == "draw", "02 7–11 平局")
	expect.call(DnieperVictory.sudden_death(16) == "soviet", "02 突然死亡 16")
	expect.call(DnieperVictory.sudden_death(-2) == "axis", "02 突然死亡 −2")
	var raw := FileAccess.get_file_as_string("res://../scenarios/02-gotterdammerung/scenario.json")
	var manifest: Variant = JSON.parse_string(raw)
	expect.call(manifest is Dictionary, "02 剧本清单可读")
	if manifest is Dictionary:
		expect.call(str(manifest.status) == "playable", "02 清单状态 playable")
		expect.call(str(manifest.playArea.get("kind", "")) == "all-map", "02 清单 play-area 全图")
		expect.call((manifest.provides as Array).has("reinforcements"), "02 清单提供增援")
