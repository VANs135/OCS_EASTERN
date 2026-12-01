extends RefCounted

## 剧本 03「红色雷霆」作品层：开局包、初设收口、首回合泥泞、方面军姿态与胜利阈值。
## 数据缺失不进断言；缺口由场景包 campaign.gaps 与盘点文档登记。

const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const DnieperVictory := preload("res://works/third-winter/rules/dnieper_victory.gd")

const PACK := "../../../dist/godot/03-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _pack(expect)
	if data.is_empty():
		return
	_test_pack(data, expect)
	_test_setup_and_weather(data, expect)
	_test_rules(data, expect)


static func _pack(expect: Callable) -> Dictionary:
	var text := FileAccess.get_file_as_string(PACK)
	var parsed: Variant = JSON.parse_string(text)
	var ok := parsed is Dictionary
	expect.call(ok, "03 开局包可读")
	return parsed if ok else {}


static func _test_pack(data: Dictionary, expect: Callable) -> void:
	expect.call(str(data.get("scenarioId", "")) == "03-red-thunder", "03 包标识")
	expect.call((data.get("hexIds", []) as Array).size() == 4340, "03 包覆盖 A、C 两图 4340 格")
	expect.call((data.opening.get("units", {}) as Dictionary).size() == 761, "03 导出 761 枚地面算子")
	expect.call((data.opening.get("pieces", []) as Array).size() == 2, "03 在盘飞机 2 架")
	expect.call((data.opening.get("pool", []) as Array).size() == 89, "03 保留 89 架待放置飞机")
	expect.call((data.opening.get("airBases", []) as Array).size() == 39, "03 机场标记 39 处")
	expect.call((data.opening.get("hedgehogs", []) as Array).size() == 15, "03 工事标记 15 处")
	expect.call((data.opening.get("railheads", []) as Array).size() == 9, "03 铁路端点 9 处")
	var dumps: Dictionary = data.opening.get("dumps", {})
	var tokens := 0
	for id: String in dumps:
		tokens += int(dumps[id].get("tokens", 0))
	expect.call(tokens == 58, "03 盘面补给点共 58 SP")
	expect.call(int(data.opening.get("turns", 0)) == 6, "03 回合数 6")
	expect.call(str(data.opening.get("weather", {}).get("ground", "")) == "mud", "03 首回合泥泞")
	expect.call(str(data.opening.get("weather", {}).get("flight", "")) == "limited", "03 首回合有限飞行")
	expect.call(str(data.opening.get("first", "")) == "axis", "03 轴心先手")
	var campaign: Dictionary = data.get("campaign", {})
	expect.call((campaign.get("fronts", []) as Array).size() == 3, "03 仅三个苏军方面军")
	expect.call(str(campaign.fronts[0].get("posture", "")) == "offensive", "03 第 1 方面军进攻")
	expect.call(int(campaign.fronts[0].get("turnsInPosture", 0)) == 5, "03 第 1 方面军进攻第 5 回合")
	expect.call(str(campaign.fronts[2].get("posture", "")) == "regrouping", "03 第 3 方面军守势")
	expect.call((campaign.get("barrageMarkers", []) as Array).is_empty(), "03 不使用炮兵弹幕标记")
	expect.call(int(campaign.get("vp", {}).get("start", 0)) == 4, "03 起始 VP 4")
	expect.call(str(data.view.scenario.get("first", "")) == "axis", "03 视图声明轴心先手")


static func _test_setup_and_weather(data: Dictionary, expect: Callable) -> void:
	var opened: Dictionary = LocalSession.open(data, 22.0)
	expect.call(opened.ok, "03 会话可打开")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(str(session.view().get("phaseId", "")) == "setup", "03 开局停在初设")
	var axis: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "complete-campaign-setup", "side": "axis"}})
	expect.call(axis.ok, "03 轴心可结束初设")
	var soviet: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "complete-campaign-setup", "side": "soviet"}})
	expect.call(soviet.ok, "03 苏军可结束初设")
	if not soviet.ok:
		return
	expect.call(str(soviet.value.get("phaseId", "")) == "pre-turn/weather", "03 初设后进入天气")
	var weather: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "determine-campaign-weather"}})
	expect.call(weather.ok, "03 首回合天气可结算")
	if not weather.ok:
		return
	var state: Dictionary = session.state()
	expect.call(str(state.weather.get("ground", "")) == "mud", "03 首回合地面泥泞")
	expect.call(str(state.weather.get("flight", "")) == "limited", "03 首回合有限飞行")
	expect.call(int(state.get("totalTurns", 0)) == 6, "03 状态机回合上限 6")
	expect.call(str(state.when.get("scenarioId", "")) == "03-red-thunder", "03 状态机场景号")
	expect.call(not DnieperCampaign.first_turn_skip(data, {"turn": 1}, "supply"), "03 不做首回合跳表")


static func _test_rules(data: Dictionary, expect: Callable) -> void:
	var raw := FileAccess.get_file_as_string("res://../scenarios/03-red-thunder/scenario.json")
	var manifest: Variant = JSON.parse_string(raw)
	expect.call(manifest is Dictionary, "03 剧本清单可读")
	var rules: Dictionary = {}
	if manifest is Dictionary:
		rules = manifest.get("rules", {})
	expect.call(str(rules.get("scenarioId", "")) == "03-red-thunder", "03 专规声明场景号")
	expect.call(not bool(rules.get("barrage", true)), "03 专规无弹幕")
	expect.call((rules.get("fortresses", []) as Array).size() == 4, "03 宣布四座要塞")
	expect.call(int(rules.get("mudEndAfter", 0)) == 3, "03 连续三次泥泞终局")
	expect.call(int(rules.get("victory", {}).get("start", 0)) == 4, "03 专规起始 VP")
	expect.call(DnieperVictory.result_for(12) == "soviet", "03 ≥12 苏军胜")
	expect.call(DnieperVictory.result_for(6) == "axis", "03 ≤6 轴心胜")
	expect.call(DnieperVictory.result_for(7) == "draw", "03 7–11 平局")
	expect.call(DnieperVictory.sudden_death(16) == "soviet", "03 突然死亡 16")
	expect.call(DnieperVictory.sudden_death(-2) == "axis", "03 突然死亡 −2")
	if manifest is Dictionary:
		expect.call(str(manifest.status) == "playable", "03 清单状态 playable")
		expect.call(str(manifest.playArea.get("kind", "")) == "panels", "03 清单 play-area 为 A/C 双图")
		expect.call((manifest.provides as Array).has("reinforcements"), "03 清单提供增援")
