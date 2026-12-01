extends RefCounted

## 剧本 05「第 II SS 装甲军反击」作品层：开局包、初设收口、首回合泥泞、双方面军姿态与无随机事件。
## 数据缺失不进断言；缺口由场景包 campaign.gaps 与盘点文档登记。

const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const Rules := preload("res://works/third-winter/scenarios/05-ii-ss-pz-corps-strike/ii_ss_rules.gd")

const PACK := "../../../dist/godot/05-opening-data.json"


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
	expect.call(ok, "05 开局包可读")
	return parsed if ok else {}


static func _test_pack(data: Dictionary, expect: Callable) -> void:
	expect.call(str(data.get("scenarioId", "")) == "05-ii-ss-pz-corps-strike", "05 包标识")
	expect.call((data.get("hexIds", []) as Array).size() == 2232, "05 包覆盖 A 图 2232 格")
	expect.call((data.opening.get("units", {}) as Dictionary).size() == 321, "05 导出 321 枚地面算子")
	expect.call((data.opening.get("pieces", []) as Array).is_empty(), "05 无在盘飞机")
	expect.call((data.opening.get("pool", []) as Array).size() == 49, "05 保留 49 架待放置飞机")
	expect.call((data.opening.get("airBases", []) as Array).size() == 26, "05 机场标记 26 处")
	expect.call((data.opening.get("hedgehogs", []) as Array).size() == 9, "05 工事标记 9 处")
	expect.call((data.opening.get("railheads", []) as Array).size() == 5, "05 铁路端点 5 处")
	var dumps: Dictionary = data.opening.get("dumps", {})
	var tokens := 0
	for id: String in dumps:
		tokens += int(dumps[id].get("tokens", 0))
	expect.call(tokens == 28, "05 盘面补给点共 28 SP")
	expect.call(int(data.opening.get("turns", 0)) == 6, "05 回合数 6")
	expect.call(str(data.opening.get("weather", {}).get("ground", "")) == "mud", "05 首回合泥泞")
	expect.call(str(data.opening.get("weather", {}).get("flight", "")) == "limited", "05 首回合有限飞行")
	expect.call(str(data.opening.get("first", "")) == "axis", "05 轴心先手")
	var campaign: Dictionary = data.get("campaign", {})
	expect.call((campaign.get("fronts", []) as Array).size() == 2, "05 两个苏军方面军")
	expect.call(str(campaign.fronts[0].get("posture", "")) == "offensive", "05 第 1 方面军进攻")
	expect.call(int(campaign.fronts[0].get("turnsInPosture", 0)) == 5, "05 第 1 方面军进攻第 5 回合")
	expect.call(str(campaign.fronts[1].get("posture", "")) == "offensive", "05 第 2 方面军进攻")
	expect.call(int(campaign.fronts[1].get("turnsInPosture", 0)) == 5, "05 第 2 方面军进攻第 5 回合")
	expect.call((campaign.get("barrageMarkers", []) as Array).is_empty(), "05 不使用炮兵弹幕标记")
	expect.call(int(campaign.get("vp", {}).get("start", -1)) == 0, "05 不以 VP 开局")
	var scenario: Dictionary = data.view.scenario
	expect.call(str(scenario.get("first", "")) == "axis", "05 视图声明轴心先手")
	expect.call(bool(scenario.get("randomEvents", true)) == false, "05 视图声明不用随机事件")
	expect.call(bool(scenario.get("rvgkMinimum", true)) == false, "05 视图声明豁免 RVGK 最低量")
	expect.call(bool(scenario.get("missionHexRestriction", true)) == false, "05 视图声明无任务格限制")
	expect.call((scenario.get("fortresses", []) as Array).size() == 2, "05 视图登记两座要塞")


static func _test_setup_and_weather(data: Dictionary, expect: Callable) -> void:
	var opened: Dictionary = LocalSession.open(data, 25.0)
	expect.call(opened.ok, "05 会话可打开")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(str(session.view().get("phaseId", "")) == "setup", "05 开局停在初设")
	var axis: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "complete-campaign-setup", "side": "axis"}})
	expect.call(axis.ok, "05 轴心可结束初设")
	var soviet: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "complete-campaign-setup", "side": "soviet"}})
	expect.call(soviet.ok, "05 苏军可结束初设")
	if not soviet.ok:
		return
	expect.call(str(soviet.value.get("phaseId", "")) == "pre-turn/weather", "05 初设后进入天气")
	var weather: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "determine-campaign-weather"}})
	expect.call(weather.ok, "05 首回合天气可结算")
	if not weather.ok:
		return
	var state: Dictionary = session.state()
	expect.call(str(state.weather.get("ground", "")) == "mud", "05 首回合地面泥泞")
	expect.call(str(state.weather.get("flight", "")) == "limited", "05 首回合有限飞行")
	expect.call(str(state.cursor.get("phase", "")) == "aircraft-refit", "05 无随机事件直接进入整备")
	expect.call(int(state.get("totalTurns", 0)) == 6, "05 状态机回合上限 6")
	expect.call(str(state.when.get("scenarioId", "")) == "05-ii-ss-pz-corps-strike", "05 状态机场景号")
	expect.call(not DnieperCampaign.first_turn_skip(data, {"turn": 1}, "supply"), "05 不做首回合跳表")


static func _test_rules(data: Dictionary, expect: Callable) -> void:
	expect.call(Rules.SCENARIO == "05-ii-ss-pz-corps-strike", "05 专规模块场景号")
	expect.call(int(Rules.TURNS) == 6, "05 专规 6 回合")
	expect.call(str(Rules.FIRST) == "axis", "05 专规轴心先手")
	expect.call(str(Rules.FIRST_TURN_WEATHER.ground) == "mud", "05 专规首回合泥泞")
	expect.call(bool(Rules.BARRAGE) == false, "05 专规无弹幕")
	expect.call(bool(Rules.RANDOM_EVENTS) == false, "05 专规不用随机事件")
	expect.call((Rules.POSTURES as Array).size() == 2, "05 专规两个进攻方面军")
	expect.call(int(Rules.POSTURES[1].turnsInPosture) == 5, "05 专规第 2 方面军进攻第 5 回合")
	expect.call((Rules.FORTRESSES as Array).size() == 2, "05 专规两座要塞")
	expect.call(int(Rules.VICTORY.sameCorpsRe) == 4, "05 胜利需同一军 ≥4 RE")
	expect.call(bool(Rules.VICTORY.requireTrace) == false, "05 胜利不要求 trace")
	expect.call(str(Rules.VICTORY.optional58PzHold) == "A14.22", "05 可选 58 装甲军须占 Tarnopol")
	expect.call(int(Rules.VARIABLE_REPLACEMENTS.divisor) == 2, "05 补员表结果除 2")
	expect.call(str(Rules.VARIABLE_REPLACEMENTS.round) == "up", "05 补员表向上取整")
	expect.call(bool(Rules.RVGK_MINIMUM_EXEMPT), "05 苏军豁免 RVGK 最低量")
	expect.call(bool(Rules.LUFTFLOTTE_4) == false, "05 无 Luftflotte 4")
	expect.call(float(Rules.RAIL_CAPACITY.soviet) == 4.5, "05 苏军铁路运力 4.5")
	expect.call(float(Rules.RAIL_CAPACITY.axis) == 5.0, "05 轴心铁路运力 5")
	var raw := FileAccess.get_file_as_string("res://../scenarios/05-ii-ss-pz-corps-strike/scenario.json")
	var manifest: Variant = JSON.parse_string(raw)
	expect.call(manifest is Dictionary, "05 剧本清单可读")
	if manifest is Dictionary:
		expect.call(str(manifest.status) == "playable", "05 清单状态 playable")
		expect.call(str(manifest.playArea.get("kind", "")) == "panels", "05 清单 play-area 为分图")
		expect.call((manifest.playArea.get("panels", []) as Array) == ["A"], "05 清单只声明 A 图")
		expect.call((manifest.provides as Array).has("reinforcements"), "05 清单提供增援")
