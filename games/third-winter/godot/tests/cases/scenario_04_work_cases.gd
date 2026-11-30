extends RefCounted

## 剧本 04「曼施坦因的救火队」作品层：开局包、初设收口、首回合冻结、单一进攻方面军与无随机事件。
## 数据缺失不进断言；缺口由场景包 campaign.gaps 与盘点文档登记。

const LocalSession := preload("res://scripts/session/local_session.gd")
const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")
const Rules := preload("res://works/third-winter/scenarios/04-mansteins-fire-brigade/fire_brigade_rules.gd")

const PACK := "../../../dist/godot/04-opening-data.json"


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
	expect.call(ok, "04 开局包可读")
	return parsed if ok else {}


static func _test_pack(data: Dictionary, expect: Callable) -> void:
	expect.call(str(data.get("scenarioId", "")) == "04-mansteins-fire-brigade", "04 包标识")
	expect.call((data.get("hexIds", []) as Array).size() == 2232, "04 包覆盖 A 图 2232 格")
	expect.call((data.opening.get("units", {}) as Dictionary).size() == 245, "04 导出 245 枚地面算子")
	expect.call((data.opening.get("pieces", []) as Array).is_empty(), "04 无在盘飞机")
	expect.call((data.opening.get("pool", []) as Array).size() == 41, "04 保留 41 架待放置飞机")
	expect.call((data.opening.get("airBases", []) as Array).size() == 18, "04 机场标记 18 处")
	expect.call((data.opening.get("hedgehogs", []) as Array).size() == 6, "04 工事标记 6 处")
	expect.call((data.opening.get("railheads", []) as Array).size() == 2, "04 铁路端点 2 处")
	var dumps: Dictionary = data.opening.get("dumps", {})
	var tokens := 0
	for id: String in dumps:
		tokens += int(dumps[id].get("tokens", 0))
	expect.call(tokens == 25, "04 盘面补给点共 25 SP")
	expect.call(int(data.opening.get("turns", 0)) == 9, "04 回合数 9")
	expect.call(str(data.opening.get("weather", {}).get("ground", "")) == "freeze", "04 首回合冻结")
	expect.call(str(data.opening.get("weather", {}).get("flight", "")) == "normal", "04 首回合正常飞行")
	expect.call(str(data.opening.get("first", "")) == "soviet", "04 苏军先手")
	var campaign: Dictionary = data.get("campaign", {})
	expect.call((campaign.get("fronts", []) as Array).size() == 1, "04 仅一个苏军进攻方面军")
	expect.call(campaign.fronts[0].get("hqId") == null, "04 方面军不带 Front HQ")
	expect.call(str(campaign.fronts[0].get("posture", "")) == "offensive", "04 方面军进攻姿态")
	expect.call((campaign.get("barrageMarkers", []) as Array).is_empty(), "04 不使用炮兵弹幕标记")
	expect.call(int(campaign.get("vp", {}).get("start", -1)) == 0, "04 不以 VP 开局")
	var scenario: Dictionary = data.view.scenario
	expect.call(str(scenario.get("first", "")) == "soviet", "04 视图声明苏军先手")
	expect.call(bool(scenario.get("randomEvents", true)) == false, "04 视图声明不用随机事件")
	expect.call(bool(scenario.get("firstTurnSkips", {}).get("supply", false)), "04 首回合跳过补给表")
	expect.call(bool(scenario.get("firstTurnSkips", {}).get("replacements", false)), "04 首回合跳过替换表")


static func _test_setup_and_weather(data: Dictionary, expect: Callable) -> void:
	var opened: Dictionary = LocalSession.open(data, 24.0)
	expect.call(opened.ok, "04 会话可打开")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(str(session.view().get("phaseId", "")) == "setup", "04 开局停在初设")
	var axis: Dictionary = session.dispatch({"kind": "command", "seat": "axis",
		"action": {"type": "complete-campaign-setup", "side": "axis"}})
	expect.call(axis.ok, "04 轴心可结束初设")
	var soviet: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "complete-campaign-setup", "side": "soviet"}})
	expect.call(soviet.ok, "04 苏军可结束初设")
	if not soviet.ok:
		return
	expect.call(str(soviet.value.get("phaseId", "")) == "pre-turn/weather", "04 初设后进入天气")
	var weather: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "determine-campaign-weather"}})
	expect.call(weather.ok, "04 首回合天气可结算")
	if not weather.ok:
		return
	var state: Dictionary = session.state()
	expect.call(str(state.weather.get("ground", "")) == "freeze", "04 首回合地面冻结")
	expect.call(str(state.weather.get("flight", "")) == "normal", "04 首回合正常飞行")
	expect.call(str(state.cursor.get("phase", "")) == "aircraft-refit", "04 无随机事件直接进入整备")
	expect.call(int(state.get("totalTurns", 0)) == 9, "04 状态机回合上限 9")
	expect.call(str(state.when.get("scenarioId", "")) == "04-mansteins-fire-brigade", "04 状态机场景号")
	expect.call(DnieperCampaign.first_turn_skip(data, {"turn": 1}, "supply"), "04 首回合跳过补给表")
	expect.call(DnieperCampaign.first_turn_skip(data, {"turn": 1}, "replacements"), "04 首回合跳过替换表")


static func _test_rules(data: Dictionary, expect: Callable) -> void:
	expect.call(Rules.SCENARIO == "04-mansteins-fire-brigade", "04 专规模块场景号")
	expect.call(int(Rules.TURNS) == 9, "04 专规 9 回合")
	expect.call(str(Rules.FIRST) == "soviet", "04 专规苏军先手")
	expect.call(str(Rules.FIRST_TURN_WEATHER.ground) == "freeze", "04 专规首回合冻结")
	expect.call(bool(Rules.RANDOM_EVENTS) == false, "04 专规不用随机事件")
	expect.call(bool(Rules.FRONT_HQ) == false, "04 专规不用 Front HQ")
	expect.call((Rules.POSTURES as Array).size() == 1, "04 专规一个进攻方面军")
	expect.call((Rules.OBJECTIVE_CITIES as Array).has("Vinnitsa"), "04 目标城市含 Vinnitsa")
	expect.call((Rules.OBJECTIVE_CITIES as Array).has("Uman"), "04 目标城市含 Uman")
	expect.call(str(Rules.SOVIET_SUPPLY_HEX) == "A62.26", "04 苏军 SP 在 A62.26")
	expect.call(float(Rules.RAIL_CAPACITY.soviet) == 8.5, "04 苏军铁路运力 8.5")
	expect.call(float(Rules.RAIL_CAPACITY.axis) == 10.0, "04 轴心铁路运力 10")
	expect.call(bool(Rules.RVGK) == false, "04 不用 RVGK")
	var raw := FileAccess.get_file_as_string("res://../scenarios/04-mansteins-fire-brigade/scenario.json")
	var manifest: Variant = JSON.parse_string(raw)
	expect.call(manifest is Dictionary, "04 剧本清单可读")
	if manifest is Dictionary:
		expect.call(str(manifest.status) == "playable", "04 清单状态 playable")
		expect.call(str(manifest.playArea.get("kind", "")) == "panels", "04 清单 play-area 为分图")
		expect.call((manifest.playArea.get("panels", []) as Array) == ["A"], "04 清单只声明 A 图")
		expect.call((manifest.provides as Array).has("reinforcements"), "04 清单提供增援")
