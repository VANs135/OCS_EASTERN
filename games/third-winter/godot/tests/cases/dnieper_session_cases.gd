extends RefCounted

## 剧本 01 原生会话用例：初设盘面必须能在原生地图上完整落位。
## 入口契约：static func run(ctx: Dictionary) -> void；ctx 提供 expect。
## 规则尚未迁移，因此本模块只验“进入地图、看到印刷初设、点击命中”三件事。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const CampaignLayout := preload("res://scripts/view/campaign_layout.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "../../../dist/godot/01-opening-data.json"
const MAP_WIDTH := 11815
const MAP_HEIGHT := 7590
const CLICK_HEX := "D59.29"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 初设数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_map(ctx, data)
	var opened := LocalSession.open(data, 1.0)
	expect.call(opened.ok, opened.get("errorMessage", "01 原生会话可开局"))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(str(session.view().get("phaseId", "")) == "setup", "01 会话从初设进入")
	session._record.state.setup = {"done": {"axis": true, "soviet": true}}
	session._record.state.cursor = {"first": "soviet", "phasing": "soviet",
		"phase": "pre-turn", "segment": "weather"}
	session._shown = session.project("soviet")
	var view: Dictionary = session.view()
	expect.call(str(view.get("phaseId", "")) == "pre-turn/weather", "01 会话进入首回合天气步骤")
	expect.call((view.get("roster", []) as Array).is_empty(), "01 预回合不提供可操作算子")
	expect.call((view.get("actions", []) as Array).size() == 1, "01 预回合提供天气判定入口")
	_check_stacks(ctx, data, view)
	_check_click(ctx, data, session)
	_check_refusal(ctx, session)


static func _check_map(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var model: Dictionary = data.view.get("model", {})
	expect.call(int(model.get("width", 0)) == MAP_WIDTH and int(model.get("height", 0)) == MAP_HEIGHT,
		"01 合版地图尺寸 %dx%d" % [MAP_WIDTH, MAP_HEIGHT])
	expect.call(str(model.get("map", "")).ends_with(".png"), "01 合版地图指向印刷图")
	var layout: Dictionary = data.view.get("hexLayout", {})
	expect.call((layout.get("hexes", {}) as Dictionary).size() == (data.hexIds as Array).size(),
		"01 每个可玩格都有实测格心")
	expect.call(float(layout.get("scale", 0.0)) > 1.0, "01 战役格距大于 08 的 92.886")
	var edge := CampaignLayout.layout(layout, "C1.0")
	expect.call(not edge.is_empty() and float(edge.get("y", 0.0)) <= float(model.get("height", 0))
		and float(edge.get("scale", 1.0)) < 1.0, "合版图底边半格收进图内并缩小算子")


## 印刷初设的每一类计数都必须出现在地图叠层里，且落在自己的格号上。
static func _check_stacks(ctx: Dictionary, data: Dictionary, view: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var hex_set: Dictionary = {}
	for hex: String in data.hexIds:
		hex_set[hex] = true
	var stacks: Array = view.get("frame", {}).get("mapStacks", [])
	var by_hex: Dictionary = {}
	var counter_ids: Dictionary = {}
	for stack: Dictionary in stacks:
		var hex := str(stack.get("hex", ""))
		by_hex[hex] = stack
		for page: Array in stack.get("pages", []):
			for counter: Dictionary in page:
				counter_ids[str(counter.get("id", ""))] = hex
	expect.call(stacks.size() > 0, "01 初设盘面有地图叠层")
	var off_map := ""
	var bad_layout := ""
	var width := float(data.view.get("model", {}).get("width", 0.0))
	var height := float(data.view.get("model", {}).get("height", 0.0))
	for stack: Dictionary in stacks:
		if not hex_set.has(str(stack.get("hex", ""))):
			off_map = str(stack.get("hex", ""))
			break
		var x := float(stack.get("x", 0.0))
		var y := float(stack.get("y", 0.0))
		if x <= 0.0 or y <= 0.0 or x > width or y > height:
			bad_layout = str(stack.get("hex", ""))
			break
	expect.call(off_map == "", "01 地图叠层不越出可玩格%s" % (" · " + off_map if off_map else ""))
	expect.call(bad_layout == "", "01 地图叠层都拿到实测坐标%s" % (" · " + bad_layout if bad_layout else ""))

	var missing_unit := ""
	for id: String in data.opening.units:
		if not counter_ids.has(id):
			missing_unit = id
			break
	expect.call(missing_unit == "", "01 全部地面/指挥部算子都已上盘%s" % (" · " + missing_unit if missing_unit else ""))

	var missing_aircraft := ""
	var on_map_aircraft := 0
	for piece: Dictionary in data.opening.pieces:
		if str(piece.get("location", {}).get("kind", "")) != "hex":
			continue
		on_map_aircraft += 1
		if not counter_ids.has(str(piece.get("id", ""))):
			missing_aircraft = str(piece.get("id", ""))
			break
	expect.call(missing_aircraft == "", "01 地图内 %d 架飞机已上盘%s" % [on_map_aircraft,
		" · " + missing_aircraft if missing_aircraft else ""])

	var hedgehogs := 0
	for hedgehog: Dictionary in data.opening.get("hedgehogs", []):
		if counter_ids.has("hedgehog:%s" % str(hedgehog.get("hex", ""))):
			hedgehogs += 1
	expect.call(hedgehogs == (data.opening.get("hedgehogs", []) as Array).size(),
		"01 初设工事 %d 处全部上盘" % hedgehogs)

	var airfields := 0
	for airbase: Dictionary in data.opening.get("airBases", []):
		if counter_ids.has("airfield:%s:%s" % [str(airbase.get("side", "")), str(airbase.get("hex", ""))]):
			airfields += 1
	expect.call(airfields == (data.opening.get("airBases", []) as Array).size(),
		"01 机场强度 %d 处全部上盘" % airfields)

	var missing_dump := ""
	for id: String in data.opening.dumps:
		var dump: Dictionary = data.opening.dumps[id]
		if str(dump.get("location", "")) != "on-map" or int(dump.get("tokens", 0)) <= 0:
			continue
		var placed := false
		for counter_id: String in counter_ids:
			if counter_id.begins_with(id + ":"):
				placed = true
				break
		if not placed:
			missing_dump = id
			break
	expect.call(missing_dump == "", "01 地图内补给堆全部上盘%s" % (" · " + missing_dump if missing_dump else ""))


## 点击格心要重新投影高亮；点击与 08 的印刷网格无关。
static func _check_click(ctx: Dictionary, data: Dictionary, session: RefCounted) -> void:
	var expect: Callable = ctx.expect
	var center: Array = data.view.hexLayout.hexes.get(CLICK_HEX, [])
	if center.size() != 2:
		expect.call(false, "01 点击探针格 %s 有格心" % CLICK_HEX)
		return
	var outcome: Dictionary = session.dispatch({"kind": "board-left", "x": float(center[0]), "y": float(center[1])})
	expect.call(outcome.ok, outcome.get("errorMessage", "01 格心点击可投影"))
	if not outcome.ok:
		return
	var selected: Variant = outcome.value.get("frame", {}).get("selectedHex")
	expect.call(selected is Dictionary and is_equal_approx(float(selected.get("x", 0.0)), float(center[0])),
		"01 点击 %s 命中实测格心" % CLICK_HEX)
	expect.call(selected is Dictionary and str(selected.get("hex", "")) == CLICK_HEX,
		"01 选中格带回格号供翻页")


static func _check_refusal(ctx: Dictionary, session: RefCounted) -> void:
	var expect: Callable = ctx.expect
	var revision := int(session.revision())
	var rejected: Dictionary = session.dispatch({"kind": "command", "seat": "soviet",
		"action": {"type": "ground-move", "unitId": "setup:land:id:2070:1", "path": []}})
	expect.call(not rejected.ok and str(rejected.get("errorCode", "")) == "campaign_action_unavailable",
		"01 未迁移的回合命令被明确拒绝")
	expect.call(session.revision() == revision, "01 拒绝不推进修订")
