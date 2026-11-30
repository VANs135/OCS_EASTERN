# EASTERN OCS · Godot 客户端

这是 `D:\OCS\OCS_EASTERN` 仓库内的正式 Godot 客户端目录。08 地图入口在迁移期仍可经 `bridge/eastern_bridge.mjs` 交 Node/TypeScript 结算；原生 GDScript 已覆盖 08 开局、08 空军任务与 01 会话/规则。08 开局的印刷初设、Alert 抽取、双方部署、进入首回合飞机整备由 `scripts/session/local_session.gd` 结算，地图与侧栏视图由 `scripts/view/scorpion_view.gd` 生成，并用 TypeScript 交互序列逐步对照。

工程分层、作品包接入和迁移阶段见 [Godot 纯 GDScript 架构方案](../../../docs/Godot纯GDScript架构方案.md)。三层规则、五种模式、Linux 无头 AI、LLM 指挥和 Android 适配的开发要求见 [Godot 项目约束](../../../docs/Godot项目约束.md)。

正式入口现在是 `menu.tscn`：主页面选择游戏模式，再进入剧本选择；只有 **08 瓶中蝎** 接通 Godot 地图显示。01 的规则层与原生会话已接通，但地图入口仍为「夹具就绪」。地图侧栏显示“剧本 · 模式”，并提供“← 返回主页面”。当前桥接复用 **08 瓶中蝎** 桌面控制器（`openLocalScorpion`），所以画面是 Scorpion 地图/初设，不是 09 基洛沃格勒战役。09 的 `campaign-match` 桥接尚未建立；规则补全不影响这个显示层。

## 入口与模式

`menu.gd` 只维护入口元数据和状态，不复制规则。模式定义如下：

| 模式 | 当前状态 |
| --- | --- |
| 单机 SOLO | 本地热座可用；08 可从菜单进入地图 |
| 联机 PVP | 入口占位，房间/网络协议待接 |
| 联机多人 PVP | 入口占位，多席位服务端待接 |
| 单机 PVE | 入口占位，AI 对手待接 |
| 联机 PVE | 入口占位，协议与 AI 均待接 |

剧本页列出 01–09 的日期、回合、地图范围与桥接状态：`08-korsun-pocket` 可进入；01、09 标为“夹具就绪”（本机夹具存在，Godot 地图未接）；02–07 标为“桥接待接”。未接通的入口只保留位置和状态，不伪造可玩性。

`AppState`（`scripts/app_state.gd`）是会话级自动加载，保存 `mode_id` / `mode_label` / `scenario_id` / `scenario_label`；返回主页面后保留本次会话选择，但不写盘。

## 链路

```
Godot 4.7（games/third-winter/godot）
  → bridge/eastern_bridge.mjs
  → games/third-winter/desktop/local/controller.mjs
  → openLocalScorpion / controller.dispatch / projectLocalScorpion
```

桥接只使用现有的 `protocolVersion: 1` 桌面 UI 接口：首行返回 `model + view`，之后逐行收发 `board-left`、`board-menu`、`select-unit`、`apply`、`view` 等请求。规则数据仍来自：

- `D:/war game/OCS各作数据库/OCS第三个冬天`
- 仓库根目录的 `dist/` v4.3 图表（由 `bridge.config.json` 的 `../../../dist` 推导）

## 运行

用 Godot 4.7.2 打开本目录的 `project.godot`，或：

```powershell
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --editor --path 'D:\OCS\OCS_EASTERN\games\third-winter\godot'
```

也可以直接用目录内脚本（默认读 `OCS_GODOT`，未设时用本机 4.7.2 控制台版）：

```powershell
& 'D:\OCS\OCS_EASTERN\games\third-winter\godot\run.ps1'
& 'D:\OCS\OCS_EASTERN\games\third-winter\godot\run.ps1' -Editor
& 'D:\OCS\OCS_EASTERN\games\third-winter\godot\run.ps1' -Headless
```

无头自检（只验证场景启动，不验证画面）：

```powershell
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path 'D:\OCS\OCS_EASTERN\games\third-winter\godot' --quit-after 120
```

`bridge.config.json` 的仓库内路径都是相对的（`engine_dir`、`tables`、`bridge_script`）。外部路径可用环境变量覆盖：

- `OCS_NODE`：Node 可执行文件
- `OCS_DATA_ROOT`：第三冬资料库根
- `OCS_TABLES`：`dist` 图表目录
- `OCS_SAVE`：存档文件
- `OCS_NATIVE`：`1` 时菜单进入 `main-native.tscn`
- `OCS_NATIVE_DATA`：原生开局数据包路径

08 入口由 `bridge.config.json` 的 `native` 开关决定：`true` 时菜单进入 `main-native.tscn`，由 `native_bridge.gd` 直接加载 `dist/godot/08-opening-data.json` 并投影，不再启动 Node；改为 `false` 回落到 `main.tscn` 的 Node 桥。直接跑原生地图并截图：

```powershell
& 'E:\godot\Godot_v4.7.2-stable_win64_console.exe' --path 'D:\OCS\OCS_EASTERN\games\third-winter\godot' main-native.tscn -- --capture=E:/OCS/工作文件/native-08-open.png
```

默认存档为 `user://eastern-godot-save.json`（Godot 用户目录），不会写进仓库。

Godot AI 插件不再随仓库 vendored。需要编辑期 AI 时，单独把 4.4.2 插件放进 `addons/godot_ai` 并在编辑器启用；游戏运行不依赖它。

## 原生迁移回归

从仓库根目录运行。`godot` 指向 Godot 4.7.2 标准版的命令行程序。随机数、命令回执和库存测试使用随仓库提交的向量。

```powershell
npm run check:godot-vectors --workspace=@ocs-eastern/third-winter
godot --headless --path games/third-winter/godot --script res://tests/runner.gd
```

08 实库验收先生成初设数据和 TypeScript 交互对照。生成器默认使用仓库 `dist` 图表，也可用第三个位置参数指定图表目录。对照包含开局、部署、右键菜单、移动、拒绝、续档及行动方切换。使用现有缓存时重新生成初设文件以取得机场、Alert 档案、控制点、地图拓扑以及视图所需的算子名/面/标记素材。无头测试读取两个同指纹文件，逐步重放修订 0 至 31，核对盘面、骰序、回执，并用同一交互序列驱动原生会话逐视图对照修订 0–30 的地图与侧栏投影；再结算 `complete-refit`、逐条重放四条增援命令，并把修订 32–37 的增援面板逐字段对照（headline、roster、动作文案、盒子、回合轨、Pax）。移动、交互投影和续档的原生对照仍待接入。

08 视图对照中的拆分行依赖正式库 `scenarios/08-korsun-pocket/breakdowns.json`（父单位 43 条、计数器 6 条，均来自 `setup.pools.breakdown`）；重生成 `08-scorpion.json` 前确认该文件存在。

```powershell
$ttwData = 'D:\war game\OCS各作数据库\OCS第三个冬天'
node --experimental-strip-types games/third-winter/scripts/godot-scorpion-opening-data.mjs $ttwData
node --experimental-strip-types games/third-winter/scripts/godot-scorpion-vector.mjs $ttwData
node --experimental-strip-types games/third-winter/scripts/godot-scorpion-supply.mjs $ttwData
node --experimental-strip-types games/third-winter/scripts/godot-scorpion-terrain.mjs $ttwData
node --experimental-strip-types games/third-winter/scripts/godot-scorpion-trace.mjs $ttwData
godot --headless --path games/third-winter/godot --script res://tests/runner.gd -- `
    (Resolve-Path 'dist/godot/08-opening-data.json').Path `
    (Resolve-Path 'dist/godot/08-scorpion.json').Path `
    (Resolve-Path 'dist/godot/08-supply.json').Path `
    (Resolve-Path 'dist/godot/08-terrain.json').Path `
    (Resolve-Path 'dist/godot/08-trace.json').Path
```

第三到五个参数可选：补给态势对照核对双方 ZOC 与态势字典；格边取费对照核对 1045 条印刷边双向、三种机动、封冻/解冻共 12540 条 trace 取费与 6270 条干地取费；补给 trace 对照核对双方 374 格 × 两套机动的选项列表与覆盖集。

视图对照覆盖 `revision`、`actor`、`headline`、`phase`、`phaseId`、`roster`、`actions`（标签与动作类型）、当前选择、`frame.mapStacks`、盒内清单、回合轨、辅助卡、`transportStock` 与 `breakdownStock`（含印面额 `inUse` 与拆分副本 `availableIds`）。`menu` 字段不参与对照，新增的界面入口只能落在 `menu`。详见 [08 原生会话与开局投影](../docs/2026-11-27-08原生会话与开局投影.md)。

本轮各数值层与命令层都带独立夹具：`godot-combat-terrain.mjs`（967 条）、`godot-mode-commands.mjs`（78 行）、`godot-barrage.mjs`（9 例）、`godot-combat.mjs`（6 场景 43 步）、`godot-remnant-gen.mjs`（5 场景 6 步）、`godot-retreat.mjs`（6 场景 12 步）、`godot-capture.mjs`（6 场景 7 步）；用例放在 `tests/cases/<名>_cases.gd`，由 `tests/runner.gd` 扫描目录自动加载（每个文件暴露 `static func run(ctx)`，`ctx` 给出 `expect`/`compare`/`reject`/`state_slice` 与 `args`）。当前六参数基线为 **3530/3530**（2026-11-28，含 18 场景/42 步装卸与部队储备恢复差分；旧切片计数见交接历史）。战斗掷骰已回本局 `state.rng`（`combat_rolls.gd`，对照 TS `scorpionRolls`）：`surprise` 2 枚 → `surprise-shift` 1 枚（仅极端时）→ `combat` 2 枚，`offer` 只服务重掷回放与对照夹具。

## 已实现

- 原生开局会话与投影：`local_session.gd` 处理席位、修订、预演与命令；`scorpion_view.gd` 生成开局算子清单、合法动作、地图堆叠、回合轨、盒区清单、辅助卡、炮击标记、印刷运输面额与拆分库存；无头测试用 TS 交互序列逐步对照。
- 飞机整备：`works/third-winter/rules/air_refit.gd` 按 OCS §2.2 逐架激活 Inactive 飞机：机场付 1T、每级 2 架、未被本方战斗单位抵消的敌方 ZOC 封锁；同一机场只付一次，减员恢复与转场不在本切片。08 实库两座机场、24 架飞机由 `air_refit_cases.gd` 覆盖。`works/third-winter/rules/stacking.gd` 与 `reinforcement.gd` 结算 `complete-refit`——先查 10 RE 堆叠，再推进到增援阶段并按剧本固定补给表开出增援窗口。
- 折分离场：`works/third-winter/rules/breakdown.gd` 按 OCS §20.0a/§20.0d 支持开始移动拆出、战后推进拆出、战后撤退拆出和段末强制吸收；拆分池/母单位映射由 `view.breakdownRows`/`view.breakdownParents` 提供，GDScript 不在运行时按名称反推。08 苏军近卫师与 08 轴心池库存边界由 `breakdown_cases.gd`、`breakdown_advance_cases.gd`、`breakdown_retreat_cases.gd` 覆盖。
- 补给态势：`works/third-winter/rules/supply_position.gd` 复现敌方 ZOC、控制点归属、补给源、可卸货设施与 HQ/延补队；地图邻接与格边轨距随数据包导出，用 `08-supply.json` 与 TypeScript 逐字段对照。
- 格边取费：`scripts/rules/series/ground_terrain.gd` 与 `works/third-winter/rules/terrain_cost.gd` 复现 OCS 6.2 地形/格边选择和 TTW TEC 三列代价，含封冻取小与路线取费；`view.mapGraph.terrains` 随数据包导出，用 `08-terrain.json` 全边对照。
- 补给 trace：`scripts/rules/series/{trace_targets,trace_path,supply_network}.gd` 复现 12.3/12.6/12.7 的图算法（铁路连通、延补队接力、5 MP 抽补、HQ 投送、Kessel 自足、覆盖集），`works/third-winter/rules/supply_trace.gd` 装配印刷轨距/卸货点/TTW 取费，用 `08-trace.json` 逐格对照。增援板（13.6 落点 + Alert 落点）由 `works/third-winter/rules/reinforcement_board.gd` 原生实现，用第六个夹具 `08-arrivals.json` 对照全编目 103 条抵达与 2 枚 Alert。四条增援命令已接入（`works/third-winter/rules/reinforcement.gd` 的 `apply`，算子克隆自 `view.catalog.counters`），runner 用 `records[33..38]` 逐条比对整本增援账本；增援阶段的视图投影（`scorpion_view.gd` 的 `project_playing`/`reinforcement_choices`）与 TS 的 `render` 逐字段一致。警戒营的放置/放弃（`place-alert`/`pass-alert`）已原生，08 首回合不抽 Alert，用注入 Alert 的夹具做本地校验。地面移动 `ground-move` 由 `works/third-winter/rules/ground_move.gd` 按 OCS 6.1 与 14.8c 实现，runner 用 oracle 的第一步行军逐块比对 `units`/`moved`/`groundActivity`。
- 规则模块（数值层与命令层）：`scripts/rules/series/modes.gd`（模式数值与合法性）、`crt.gd`（CRT 取表）、`works/third-winter/rules/combat_terrain.gd`（TTW 战斗地形/强度/行动值）、`ground_mode_actions.gd`（换面）、`reserves.gd`（预备三命令）、`barrage.gd`（地面炮兵炮击）、`combat.gd`/`combat_supply.gd`/`combat_losses.gd`/`combat_result.gd`（正规战斗七步、战损含残部生成、撤退结算与续跑）、`retreat.gd`（守方撤退）、`hedgehogs.gd`（工事）、`capture.gd`（进格夺取：地面控制、补给堆、机场、停机飞机、工事与运输队窗口/配属）、`remnants.gd`（残部生成与重建）。换面/预备/炮击/战斗七步已接会话路由与右键菜单（`scorpion_match.gd`、`scorpion_view.gd` 的 `menu` 层），撤退、`continue-combat-retreat`、工事作业已接；进格夺取窗口已有临时侧栏结算入口（窗口待决时只列结算夺取）。逐面数值由数据包的 `view.faces` 提供（251 条，15 条无移动面），机型印刷航程由 `definitions` 的 `range`/`rangeMove` 提供，夺得运输队的一点算子模板由 `view.catalog.capturedTransports` 提供。
- 原生桥与入口：`scripts/session/native_bridge.gd` 与 `engine_bridge.gd` 同信号契约，`bootstrap` 取数据包 `view.model` 并把地图解析成绝对路径；`main-native.tscn` 由 `bridge.config.json` 的 `native` 开关启用，08 开局不再启动 Node 进程。
- 主页面五模式入口、模式简报、当前唯一桥接提示；深色战术底纹、卡片选中态和不可用状态。
- 剧本选择页 01–09 列表、滚动、详情面板、桥接状态与“进入检查”门禁。
- 地图场景侧栏显示当前“剧本 · 模式”上下文，并可返回主页面。
- 真实地图 `Scorpion-Map-200929.png`、地图盒区、当前地图堆叠和算子图。
- 左键格/算子选择，右键打开动作菜单，中键拖动，滚轮缩放。
- 侧栏显示当前阶段、修订号、当前视图的 `actions` / `menu` / `stack` / 前 24 枚 `roster`。
- 侧栏按钮提交 `apply`，单位按钮提交 `select-unit`；提交后由引擎返回新视图。
- 地图变化、行动方切换、部署阶段推进都随 `view` 刷新。

## 当前限制

- 08 可进入原生对局；01–07 已接战役初设盘面；09 的 `scenario.json`/`work.json` 为 `playable`，但 Godot 入口仍为 `fixture`、尚未接线。
- 联机 PVP、联机多人 PVP、单机 PVE、联机 PVE 仅保留入口和状态，没有网络房间或 AI 对手。
- `AppState` 不持久化；重启客户端后回到默认“单机 SOLO + 08”。
- 同格多页算子目前只画第一页；分页按钮未接。
- 辅助卡、战斗草稿、撤退路径、补给应答等专用面板尚未全部图形化；当前通过 `actions` / `menu` 转发。

## 下一步

1. 移动至清理阶段：`ground-move`、`complete-movement`、补给/断补（含 `choose-formation-trace` 编队追溯来源、`assign-attrition` 步损分配与 `feed-units` 具象补给支付，见 `supply_phase.gd`、`sp_payment.gd` 与 `scripts/rules/series/step_loss.gd`）、反应/战斗/进击/清理收尾已原生（`phase_flow.gd`），同回合换手可用；第二方清理后的回合换手与主动权应答（天气、突死、扣分、`retain-initiative`/`roll-initiative`/`choose-first`）已原生（`round.gd`），应答期间的侧栏仍留空。阶段侧栏给出的是可执行的完整动作（`ScorpionView.playing_choices`），按键能回到同一张表。
   撤退续跑（`continue-combat-retreat`，`retreat.gd` + `combat_result.gd` 的 `continue_retreat`）与工事作业（`work-hedgehog`，`hedgehogs.gd`）已接会话分派与侧栏：侧栏按选中的静止战斗单位给出「构筑工事 · 格 X（8T · <补给源>）」与「拆除工事」；8T 可由多堆拼付，侧栏列单源与 2–3 源组合（总量仍按 `payments` 复核），挂起撤退时给出「继续撤退 · 原地续跑」。战果要求后撤时，空路线先转成会话待决窗口：侧栏列满距离的合法终点；选定后若踩入 ZOC，再列被迫损步的 DG 单位；若损步打光师，再列残部落点。仍缺的是已挂起撤退改走其它格的续跑后缀，以及续跑阶段的同类选择。
   突袭（overrun，`overrun.gd`）已接会话分派与侧栏：移动/反应/进击段内，选中同格攻方后点相邻敌格出「突袭 X · N 枚 · 3 MP · 堆 支付 T」；宣告扣 3 MP 并记余量，守方清空后存活者自动进格，未清空则留原格并用余量出「继续突袭行军到 X」。战前移动前缀、逐枚 inline 加油与拆分订单仍未接。
   战果侧栏（`CombatResult.resolve_options`）按 §9.11c 展开合法损失序列：AR 领导先受第一点，其余按轮转取证；可选损失逐档列行，守方忽略选项单独一行。某师会被打光且残部有多个落点时，行内直接带 `remnants` 选择，08 的 198 师在 s4.11 被打光即列 s2.10/s3.10 两条。单落点仍由规则层自动放置；直接调 `CombatResult.resolve` 未给多落点时，原生会话把它转成 `pendingCombat` 待决窗口，侧栏只列落点，选中后沿同一损失序列重放并清窗。
   延补队崩溃位移已接（`extender.gd`：射程内有补给的落点、玩家崩溃、翻回运输队并清载货；进格夺取按 TS 同序先挂 `capture.extenders`，无落点原地翻回）；`form-extender`/`dismantle-extender` 与 08 延补队数据导出仍未接。折分离场已原生（`breakdown.gd`：开始移动、战后推进、战后撤退三窗口拆出，段末强制吸收，侧栏逐条选择；20.0a/20.0d）。Kessel 司令部入盒/移除、被毁返还与特规行军（`kessel-move`）已接；运输装卸、卸货补给的「本阶段不可再装」来源标记与部队储备恢复已原生，详见下方 2026-11-28 批次；加油与这些账本共用支付入口。进格夺取本身已原生（`capture.gd`，`08-capture.json` 8 场景 9 步）；残部落点候选已公开（`Remnants.destinations`/`destinations_from`，战损结算挂起时 `pending.candidates` 带名单），战果行已按合法损失序列透传多落点选择；移动阶段侧栏已能走子（点邻格出 `ground-move` 行，`ground_move.check` 与落地同源），机械化战斗面单枚付油已接（`fuel.gd`，`fuelDumpId` 随 `ground-move` 一起付 1T），暂驻运输队付油、编队/司令部批量油、已加油司令部向独立单位投送与运输点重新打包（`transport_points.gd`）也已接，运输分母的库存上限已按 `transportRows[].limit` 校验，有货载运输也逐种分盒装法出行（≤24 条）；移动进格夺取已接（`ground_move` 逐格走 `Capture.resolve_entry`），夺取归属即时结算（控制/机场/补给/工事不等确认），窗口只在出现真实位移选择时挂起（player 默认 / manual 夹具 / auto AI 代选）；多机多落点时按候选组合逐套成行（≤8 套）；战斗/进击阶段的攻击行已接（_append_engage_menu，付弹药或动用部队储备两路）；地面炮击已接（地面目标、整轮炮组费用与共同司令部投送支付；机场/设施目标表未迁），飞机任务同样未接；整备阶段的逐架激活已接（`refit-aircraft`），减员恢复与转场仍未接。
2. 存档与续档：信封版本迁移、跨窗口写锁、槽位列表与原子写入已接；剩余全剧本验收。
3. 通过同一会话接入双人和多人 PVP、单人和多人 PVE、Linux 无头 AI 与可选 LLM 指挥适配器。
4. 验证 Windows 独立导出以及 Linux 无头会话。

## 2026-11-28：运输装卸与部队储备恢复

- 新原生命令：`load-transport`、`unload-transport`、`recover-internal-stocks`。已接 `ScorpionMatch.submit` 和 `LocalSession.dispatch → 菜单 apply`；运行时由 GDScript 结算，Node 只在开发期生成对照。
- `scripts/rules/series/ground_logistics.gd` 提供 OCS v4.3 §13.2f 的装卸费用，`internal_stocks.gd` 提供 §12.10 的逐档恢复费用。08 的格号、实例和补给堆由作品适配器处理，视图通过独立的 `scorpion_logistics_menu.gd` 列出玩家可选数量和付款方案。
- 装卸与行军共享 MP、货载与当前暂停运输队。45 MA 每次装卸花 5 MP；已进入敌方 ZOC 的卡车不能继续走；其它单位开始移动或提交不保留运输续跑的动作后，该运输队的暂停资格失效。小径 0.5 MP 保留小数；整数 MP 保持整数编码。
- 卸下补给可立即支用，同阶段不可再次装载；换阶段后解除限制。共用支付账本先扣新卸下的补给，支持旧空运历史产生的限制以及同一来源分行支付的合计校验。
- 部队储备按当前存活 RE 恢复，exhausted 可一次恢复一档或两档。可负担的强制恢复先于编队追溯、给养和断补；可及但不足一档的剩余补给在正式结算时扣除，查询不扣。菜单给出明确的费用与来源，至多列 32 套合法付款组合，玩家选定后重新校验。

生成新增权威对照后，使用上方六参数 runner 命令验收：

```powershell
node --experimental-strip-types games/third-winter/scripts/godot-logistics.mjs 'D:/war game/OCS各作数据库/OCS第三个冬天'
```

`tests/cases/logistics_cases.gd` 自动加载 `dist/godot/08-logistics.json`，检查同指纹、逐步盘面/货载/MP/库存/RNG/阶段义务、拒绝原子性、同 ID 重试、过期修订和真实菜单提交。当前完整 Godot 无头回归 **4094/4094**，全仓 `npm run check` 通过，第三冬 TS **689/689**。

本轮发现实库与旧缓存指纹不同，已按当前资料重生成整套 08 对照，未改外部数据库。后续若数据指纹改变，应重生成初设与全部对应 oracle，保留指纹门禁。

尚未迁移：正式存档续档、延补队成形/翻回及其 08 数据。01/09 原生入口、独立导出、Linux 实机及 Android 仍按架构计划后续验收。此批验证在 Windows Godot 4.7.2 无头环境完成。

## 2026-11-28：战斗重掷窗口

`reroll.gd` 与会话/菜单已接战斗骰的保留、重掷、持有方转交及原命令严格重放。三个 TS 正常会话场景、15 步差分通过，包含输入不变、回执重试和坏骰序拒绝。新增 oracle：`node --experimental-strip-types games/third-winter/scripts/godot-reroll.mjs <第三冬资料根>`。

最新六参数 Godot 基线 **3669/3669**，全仓检查通过，第三冬 TS **689/689**。此批只验收战斗重掷；补给/炮击/夺取/空军随机入口的重掷仍待接，正式续档与平台导出尚未完成。详见[原生交接 §68](../docs/2026-11-27-08原生会话与开局投影.md#68-战斗重掷待决窗口2026-11-28)。

## 2026-11-28 可变补给与地面炮击重掷

增援可变补给、地面炮击及半步损失骰已接同一重掷窗口。断补、进格夺取和警戒抽签沿用直接随机结算。重掷向量扩展到 8 场景、28 步，生成前需要同指纹的初设、战斗、炮击和后勤对照。完整六参数 Godot 无头回归 3851/3851，全仓检查通过。

## 2026-11-29 空军任务原生化

新增 `scripts/rules/series/hex_grid.gd`（格号规范化与轴向距离）、`scripts/rules/series/air.gd`（空战结果表与 Flak 损失候选）、`works/third-winter/rules/air_bases.gd`（基地归属、航程、巡逻、苏军分区）、`air_barrage.gd`（空袭目标校验与强度）、`air_operations.gd`（宣告与应答状态机）。`ScorpionMatch` 直通空军命令，三支炮击统一在 `Barrage.apply` 之后交还 `AirOperations.finish_air_barrage`；`barrage.gd` 公开表列入口并为空中炮击的 shortRange 加列位移。

侧栏新增扫荡/轰炸/机场炮击/破路/贴地射击/转场/空运补给/空运单位/空投/空投计划宣告行，以及拦截与放弃、弃机、选攻/选守、Flak 损失、返航基地、机场超容停放、空运留场/保留货载、空投处置行。数据包 `08-opening-data.json` 的 aircraft 定义补 `air:{normal,reduced}`（由 TS `aircraftProfile` 导出），地面定义补 `sourceId`（TTW 空投 `4301` 资格）；对照夹具 `08-air.json` 覆盖 12 接受/10 拒绝并带侧栏探针，生成命令：

```powershell
node --experimental-strip-types games/third-winter/scripts/godot-air.mjs 'D:/war game/OCS各作数据库/OCS第三个冬天'
```

空军 Flak、空战与设施表骰已接入 `Reroll.apply`：`08-reroll.json` 新增 `air-flak` 与 `air-combat` 场景：前者先暂停在 `flak` 站点，确认持有方保留后继续走机场设施骰与返航；后者覆盖空战两骰与损失单骰。空军菜单对照提交使用无 `rerollHolder` 的直通状态，重掷路径由独立夹具覆盖。

空运补给由 `air_transport.gd` 按 `scorpion-airlift.ts` 的补给分支结算：装载扣减 `supplySource` 库存并校验三档运力模式航程，卸载按目标机场 `2 × max(1, level)` 容量、留场运输机与同阶段已用容量结算，补给落地带 `unloaded` 戳。地面单位空运另由 `ground_airlift.gd` 按移动面运输当量装载，抵达后落格、撤 `moved`、记入 `airlifted`；`08-air.json` 的 `airliftGround` 用两架 Li.2 从 `s18.07` 运 2T 步行单位到 `s18.11`，菜单从选中格真实提交并逐步比对。幸存运力不足时 `choose-airlift-cargo` 由 `air_transport.gd` 按 TS maximal 条件枚举地面单位子集与补给点数的全部合法组合，侧栏逐条提交；`air_cases.gd` 的合成探针覆盖保留一个单位并损失另一个的 `GroundAirlift.unload` 损失分支。空投由 `airdrop.gd` 按 `scorpion-air-drop.ts` 的 Active/Aborted 运力与跳伞表结算，`drop_plan.gd` 接计划/延后/取消；`08-air.json` 用合成 `4301` 单位验证地面空投、补给空投与处置窗口。反坦克 Flak 损失栈按 TTW 2.2f(D) 只筛 `tankBuster` 面，`air_cases.gd` 用合成 `Ge Hs.129` 与 `Ge Ju.87D` 的探针验证普通机不被损失；反坦克空中炮击同表接 `prepare` 的目标/强度/观察员门禁、`execute` 的非 `other` 守军检查、+1 与结果覆盖、`lossCandidates` 及分配拒绝。专规坦克杀手仅 `Hs.129` 与 `Ju.87G`，08 初设未编入这两型，故不生成实库用例。破路标记现由 `scripts/rules/series/trainbusting.gd` 消费：敌方标记使地面进格 +1 MP、多枚同格不叠加，`Overrun.check` 把该加值计入 3 MP 进格门槛；清理阶段按 14.8d 移除对方标记。`scorpion_view.map_stacks` 按 `scorpion-map-counters.ts` 读取 `state.trainbusting`，把轴心/苏军标记画在对应格；`08-opening-data` 补两张标记面。同一叠层给任务中飞机标“飞”、待返航标“返”，并压在同格单位之上；盘面工事按 `state.hedgehogs` 画 1–4 级标记；地面算子按 `hasScorpionBulkFuel`/`fueled` 画批量油或单枚油徽标。`move_menu_cases.gd`、`air_cases.gd`、`fuel_menu_cases.gd` 与 `overrun_cases.gd` 分别覆盖移动取费、地图标记与飞机徽标、工事标记、油料徽标、清理和 `s15.14 → s16.13` Rough 边的突袭门槛。

当前六参数 Godot 无头回归 **4094/4094**，全仓 `npm run check` 通过，第三冬 TS **689/689**。未迁移：正式存档续档的跨窗口锁/版本迁移/存档列表 UI 与全剧本验收；延补队已接。详见[空军任务切片](../docs/2026-11-29-08原生空军任务.md)。

## 2026-11-29 剧本 01 原生验收底座（数据层）

剧本 01「第聂伯河战役」是覆盖几乎全部专规的验收底座（A–D 四图、8680 可玩格、63 回合、774 条初设、105 架飞机、58 个 HQ、18 处初设工事、RVGK/KG/STE/Wrong Gauge/Pontoon 与双 VP 轨），第一批只接数据层：

- `scripts/godot-dnieper-opening-data.mjs` 从 TS `prepareDnieperBoard` 导出 `dist/godot/01-opening-data.json`，顶层沿用 08 契约（`version/workId/scenarioId/rulesVersion/fingerprint/hexIds/opening/deployment/view`）；01 的视图层只带 `catalog`、`mapGraph`、`supplySources`、`firstTurn` 与 `scenario`，08 的日期、机场、运输与残部表不适用。`scripts/data/scorpion_opening_data.gd` 的校验入口改为 `read_for(path, scenario_id)`，08 的 `read(path)` 保持原行为。
- `scripts/godot-dnieper-terrain.mjs` 导出 `dist/godot/01-terrain.json`：dry/freeze/mud 三列 × track/truck/leg 共 230877 条逐边取费，数值直接取 TS `ttwOrdinaryTerrainCost`，并记录每格的印刷地形与格边事实。
- `works/third-winter/rules/terrain_cost.gd` 新增 `campaign_ordinary_step_cost`：只结算目的格（Village 不另计）与格边通行事实，不设出发格门槛——`scorpionStepCost` 的出发格 null 检查只属于 08。同时把 `ordinary_terrain_cost` 的格边加成对齐 TS：只有 `blocked` 计 null，其余未列名格边按 0。
- `tests/cases/dnieper_cases.gd` 校验包与地形对照同指纹、邻接表双向对称、初设/工事/机场/补给堆/边缘补给源全落在可玩格，再逐条比对三列取费（原生 `null`/`all`/数值与 TS 同形）。

生成命令：

```powershell
node --experimental-strip-types games/third-winter/scripts/godot-dnieper-opening-data.mjs 'D:/war game/OCS各作数据库/OCS第三个冬天'
node --experimental-strip-types games/third-winter/scripts/godot-dnieper-terrain.mjs 'D:/war game/OCS各作数据库/OCS第三个冬天'
```

伏尔加格边目前只核 TEC 基线：渡口、冰面与工程桥由 `ttwVolgaMovementCost` 单独定价，尚未原生迁移；01 的回合流程与铁路/工事等专规仍待接。

## 2026-11-29 剧本 01 初设盘面进入原生地图

数据层之后，01 先接通「可进入、可看到印刷初设」这一段：

- `godot-dnieper-opening-data.mjs` 的 `view` 增补 `model`（合版图 `4-Map-Composite-Final.png`，11815×7590）与 `hexLayout`（8680 个可玩格的实测 `center_px`，格距中位数 109.5，算子缩放 1.1799）。合版图底边半格行的格心落在图外（y=7639），`scripts/view/campaign_layout.gd` 与 08 的裁边行同法收进图内并缩小算子，命中判定复用同一锚点。
- 新增 `scripts/view/dnieper_view.gd` 与 `works/third-winter/scenarios/01-dnepr-battles/opening.gd`：初设记录原样保留 units/pieces/dumps/airBases/hedgehogs/fortresses/rvgkMarkers/railheads/hexControl/weather，不抽警戒；投影只给 `frame.mapStacks` 与选中格，`phaseId` 为 `opening`。
- `scorpion_view.map_stacks` 接受外部格心布局；补给堆优先读 `dump.hex`（01 的 id 形如 `supply:axis:D28.32`），初设工事从 `opening.hedgehogs` 数组实体化，08 的 `state.hedgehogs` 键表保持原行为。
- `local_session.gd` 按 `scenarioId` 分派 01，初设阶段只允许选格；任何回合命令返回 `dnieper_rules_pending`，不推进修订。`menu.gd` 的 01 条目改为 `bridge: "view"`，进入时设置 `OCS_NATIVE_DATA`/`OCS_NATIVE_SAVE` 并打开 `main-native.tscn`；`native_bridge.gd` 按剧本选存档名并解析相对数据路径。
- `tests/cases/dnieper_session_cases.gd` 从真实包开局，校验地图尺寸、每格格心、全部地面/指挥部算子与地图内飞机上盘、18 处工事、59 处机场强度、地图内补给堆落在自己的格，且所有叠层坐标在图内；再以 `D59.29` 格心点击命中、拒绝回合命令。
- 地图初始倍率给到 0.32 并把镜头落在盘面算子重心（合版图几何中心是空白的西岸）；同格超过四枚算子时点击该格翻页，侧栏显示当前页。08 的适配倍率高于该下限，行为不变。

当前六参数 Godot 无头回归 **4117/4117**，全仓 `npm run check` 通过，第三冬 TS **689/689**。01 仍是只读初设盘面：战役回合、补给 trace、铁路/换轨、VP、RVGK/STE/KG、伏尔加渡口与工事施工均未原生实现；RVGK/Railhead 依赖印刷图面，暂不另画算子。

## 2026-11-29 剧本 01 铁路轨距与当前 Railhead

在接补给 trace 之前，先把 01 的铁路状态做成可复用规则层：

- 新增 `works/third-winter/rules/dnieper_rail.gd`。`edge(graph, ledger, from, to)` 复刻 `campaignRailEdge`：先确认邻接、印刷 `rail` 与 Kherson 铁路轮渡排除，再用当前 `ledger` 覆盖印刷轨距；返回 `gauge`（`standard`/`broad`）与 `multiTrack`。`can_trace` 按 `ttwRailGauge` 归一后判断阵营。
- `railheads(graph, junctions, ledger)` 复刻 `campaignRailheads`：从 ledger 端点和初设 8 个 Railhead 标记出发遍历连通铁路，只有“同时接触两种轨距、且至少一种轨距仅一条边到达”的格才是当前端头。空 ledger 在 01 实盘推出 **15** 个端头（含 `B50.1`/`B54.0`/`B59.0` 等缝边格），与 TS 逐格逐轨一致；初设标记只作起点，不当作当前位置。
- `supply_trace.gd` 新增公开 `rail_can_trace`，`_gauge` 把 01 的 `standard`/`broad` 归一为 `axis`/`soviet` 再与 side 比较；08 数据里的 `axis`/`soviet` 原样通过，行为不变。此前 01 的 `railCanTrace` 因轨距名与阵营名不同会恒为 false。
- `tests/cases/dnieper_rail_cases.gd`：校验 1831 条铁路边（1478 单线/353 复线、1545 标准轨/286 宽轨）、每条铁路边都有轨距且轨距表不夹非铁路边；逐条比对 15 个端头的邻轨；验证宽轨/标准轨/轮渡/无铁路边的 trace 判定与 08 回归；再用单边换轨 ledger 验证端头会从 `B43.20` 移到 `B44.19`。

六参数 Godot 无头回归 **4156/4156**（较上一切片 +39），全仓 `npm run check` 通过，第三冬 TS **689/689**。下一段才是铁路工兵 13.3f-B 整格换轨、铁路运输与 01 补给 trace facts；当前只完成只读轨距/端头判定，未接会话命令。

## 2026-11-29 剧本 01 开局补给 trace

铁路之后，把 01 开局补给态势接到原生 `SupplyTrace`，逐枚对照 TS：

- 新增 `works/third-winter/rules/dnieper_supply.gd`。`facts()` 生成 01 的`边缘补给源 + 初设控制 + HQ 投送/Kessel + 敌战斗格 + 未抵消敌 ZOC`；`detrainable_hexes()` 只取 Minor/Major City 与书明 Railhead（`D55.5`/`D55.9` 这类 Village 上的 Railhead 仍可卸载，普通 Village 不算）；`network()` 把 01 的逐边取费、轨距判定、Kherson 铁路轮渡和可卸载格一起注入 `SupplyTrace`。
- `terrain_cost.gd` 新增 `campaign_trace_step_cost`：只接受 dry/freeze/mud，伏尔加格边返回 null，其余复用 01 的“只结算目的格”普通取费；`SupplyTrace.network` 增加可选的 `trace_cost`、`rail_can_trace`、`rail_neighbors`、`detrainable` 四个钩子，08 不传时保持原行为。
- `godot-dnieper-opening-data.mjs` 的 `view` 增补 `supply` oracle：从 `dnieperGroundMovementBoard.traceSupply` 逐枚计算 824 个 boolean。原生 `dnieper_supply_cases.gd` 全量比对，轴心 **323/334** 在补给、苏军 **238/490** 在补给，0 差异；同时校验 59/21 个边缘源、158/52 个初设控制格、27/27 个可投送 HQ、62 个可卸载格与轴心 Kessel 源。

六参数 Godot 无头回归 **4173/4173**（较上一切片 +17），全仓 `npm run check` 通过，第三冬 TS **689/689**。当前只覆盖开局快照：补给阶段掷骰、移动后的 transient 补给重算、铁路换轨/运输与侧栏补给徽标仍未接。

## 2026-11-29 剧本 01 铁路工兵整格换轨

补给 trace 之后，把 13.3f-B 的换轨判定做成纯规则：

- 新增 `works/third-winter/rules/dnieper_rail_conversion.gd`。`refusal()` 按 TS `railConversionRefusal` 顺序检查原始敌 ZOC、战斗面（DG 例外）、`converted + 1 > min(4, 当前 MA)` 与“新换轨当回合不可接力”；`is_repair_unit()` 只认算子 `abilities` 里的 `rail_repair`。
- `plan()` 在进入铁路格时改该格**全部**相邻铁路边，而不是调用方选定的子集；选定连接必须真实存在，否则 `rail-edge-not-convertible`；同格已全为本方轨距时同样拒绝，防止刷计数。返回新 `ledger`、`changed` 与目标 `gauge`，不改输入状态。
- `tests/cases/dnieper_rail_conversion_cases.gd`：真实 `Sov 4.Ukr Rail Repair`（`campaign-setup:5`）与同格普通苏军 `campaign-setup:4` 的资格对照；拒绝原因矩阵；`D54.5` 从 `D55.5` 进入时同时改 `D53.5|D54.5` 与 `D54.5|D55.5`；轴心反向改回标准轨；无铁路格/坏连接/重复换轨拒绝。

六参数 Godot 无头回归 **4195/4195**（较上一切片 +22），全仓 `npm run check` 通过，第三冬 TS **689/689**。换轨目前只是规则层，尚未接移动命令、回合计数与端头标记刷新。

## 2026-11-29 剧本 01 铁路运力与路线检查

换轨之后，把 13.3a/e/f 的运力与路线合法性做成纯规则：

- 新增 `works/third-winter/rules/rail_transport.gd`。`transport_equivalent()` 按 4.7a-c 算 RE 当量（步行 MA 1–6 折半，SP/运输点按点数）；`capacity_factor()` 把破路区 ×2 与全程复线 ×0.5 相乘；`capacity_cost()` 汇总整笔货载。`inspect_route()` 复刻 `inspectRailRoute`，逐格按“铁路边→敌战斗格→控制阻断→敌 ZOC”顺序拒绝，并同时返回 `entirePathMultiTrack` 与 `hasTrainbustingZone`。
- 新增 `works/third-winter/rules/dnieper_rail_transport.gd`。`capacity()` 硬编码 TTW_Soviet_OOA：轴心全程 10，苏军第 1–5 回合 7、6–23 回合 7.5、24–57 回合 8、58–63 回合 8.5，越界返回 -1。`route_board()` 用 `DnieperRail.edge` 的当前 ledger 轨距与复线标记生成路线板，四个阻断集合由调用方给。
- `tests/cases/dnieper_rail_transport_cases.gd`：运力逐档、RE 当量与复线/破路倍率；真实宽轨 `D55.5→…→D55.9` 全程单线可通；标准轨 `D54.5→D53.5` 轴心可通、苏军拒；`D55.5→D54.5` 双向错轨；无铁路边、单格路线、敌 ZOC/战斗格/控制阻断、破路区只记倍率；`A10.26→A10.25→A11.25` 全程复线。

六参数 Godot 无头回归 **4231/4231**（较上一切片 +36），全仓 `npm run check` 通过，第三冬 TS **689/689**。铁路运输只完成运力表与路线检查；登车/卸货、货载占用、城内出城限制与 2.3b/c HQ 特例仍未迁移。

## 2026-11-29 剧本 01 首回合预回合（天气 / 事件）

在只读盘面上接出第一组真实回合命令：

- 新增 `works/third-winter/rules/campaign_weather.gd`，逐行对照 TTW 1.4b/1.8：九段地面天气表、按地面状态三分的飞行表、连续 freeze/thaw/april-mud 计数、冰面与融雪时机。`resolve()` 接受掷骰回调，剧本首回合的 `dry/normal` 走 prescribed 分支，不消耗骰。
- 新增 `works/third-winter/rules/dnieper_campaign.gd`。`create_record()` 把 01 初设包升为带 `turn/when/cursor/rng/weather/weatherHistory/preTurnRolls` 的战役记录，首光标为 `{phase:"pre-turn",segment:"weather"}`；`submit()` 走 `CommandLog` 的修订与回执。`determine-campaign-weather` 用初设 `dry/normal` 推进到 `random-event`；`roll-campaign-event` 按 1.9 掷分类骰，6 无事件并进入 `aircraft-refit`，其余再掷两位代码骰并保留 `{table,code}` 待结算。
- 掷骰记录对齐 TS `preTurnDice`：连续同 check 合并成一条 `preTurnRolls`，保留 `before/after` 与 faces/total；weather 不写记录，事件分类与代码分别成条。
- `dnieper_view.gd` 把 `phaseId` 改为 `pre-turn/weather`、`pre-turn/random-event`、`aircraft-refit`，标题带回合/日期；侧栏只在天气与无事件时给“确定天气”“掷随机事件”两个按钮，按钮内联动作直接进 `LocalSession._run`。`local_session.gd` 的 01 分支改走 `DnieperCampaign.submit`，不再一律返回 `dnieper_rules_pending`。`opening.gd` 把 seed 透传给战役记录。
- `dnieper_campaign_cases.gd`：prescribed 天气不掷骰；10/15、11/15、融雪、四月第三次泥泞、融雪时机；seed 2 分类骰 6 无事件、光标到苏军 `aircraft-refit`、只耗一骰；seed 3 抽 rare-43、三骰与合并记录；过期修订、预回合关闭、事件重复掷的拒绝。`dnieper_session_cases.gd` 的旧“只读初设”断言改成预回合入口。

六参数 Godot 无头回归 **4265/4265**（较上一切片 +34），全仓 `npm run check` 通过，第三冬 TS **689/689**。事件效果、飞机整备、增援开局/日程、补给掷骰/放置、补员/重建、突破与移动仍未迁移；抽到事件时只停在待结算。

## 2026-11-29 剧本 01 飞机整备关闭与增援开局

预回合之后，先把 01 的首个玩家回合阶段机推进两格：

- `dnieper_campaign.gd` 接 `complete-campaign-refit`：只在 `aircraft-refit` 且当前席位行动时可用，推进到 `{phase:"reinforcement"}` 并写 `reinforcement:{stage:"opening"}`，清掉 `refittedBases`。非行动方返回 `campaign_refit_wrong_side`，其它阶段返回 `campaign_action_unavailable`。
- 接 `complete-campaign-reinforcement-opening`：01 初设包已按预设落完可选初设，本版开局没有待决义务；关闭后写 `reinforcement:{stage:"ordinary", window:{settledOrders:[], segment:"scheduled", rolls:[]}}`，停在日程段。重复关闭返回 `campaign_reinforcement_opening_closed`。
- `dnieper_view.gd` 在飞机整备给“完成飞机整备（2.2）”，在增援开局给“完成增援开局（1.7）”；进入常规增援后只显示“增援 · 常规”，暂不提供日程令操作。
- `dnieper_campaign_cases.gd` 扩展 seed 2 主线：天气 → 无事件 → 结束整备 → 关闭增援开局；校验光标、修订 3/4、错误席位、重复关闭与阶段命令拒绝。

六参数 Godot 无头回归 **4277/4277**（较上一切片 +12），全仓 `npm run check` 通过，第三冬 TS **689/689**。增援日程令、补给掷骰/放置、补员/重建、突破与移动仍未迁移；常规增援段只停在只读状态。

## 2026-11-29 剧本 01 突破段与普通地面移动

增援收口进入 `movement/breakout` 后，先把突破段和步行移动接到真实地图与会话：

- 新增 `works/third-winter/rules/dnieper_movement.gd`。`complete-campaign-breakout` 只在当前行动方的 `movement/breakout` 可用，把 `movementSegment` 切到 `movement` 并清空 `groundMovement`；`move-campaign-ground` 接受单枚 `movers[0].id` 与 `path`，逐格调用 `terrain_cost.campaign_ordinary_step_cost`，只结算目的格，支持最低移动、`all` 横渡、解冻禁行与敌战斗格阻挡；轮式进入敌方控制区按 TS 停车，步行按 TS 不受该停车限制；成功后写回 `opening.units`、已有控制格归属与 `groundMovement.moved`。机械化/轮式/履带在燃油命令未接前返回 `movement_fuel`。
- `complete-campaign-ground-movement` 从普通移动段进入 `movementSegment:"barrage"`，侧栏标签为“移动 · 炮击准备”；炮击/战斗本身仍未迁移。
- `dnieper_campaign.gd` 在 `movement` 阶段转交 `DnieperMovement.apply`；`local_session.gd` 恢复 01 的选子与“点目标格”走子，移动后保留选中算子，点击本方单位可重新选择；`dnieper_view.gd` 投射苏军地面战斗算子名册、选中格堆叠、突破段“结束突破段（6.0）”与普通移动段“结束移动段（6.0）”。
- `tests/cases/dnieper_movement_cases.gd`：真实 `campaign-setup:1` 从 `D59.29` 走到 `D59.30`，校验突破收口、名册、二次移动拒绝、未加油履带拒绝、敌方战斗格阻挡、解冻禁行、错误席位、失败不改盘、真实会话点选走子与结束移动进入炮击准备；`dnieper_rebuild_cases.gd` 的旧“移动只读”断言改为突破入口。

六参数 Godot 无头回归 **4431/4431**（较上一切片 +30），全仓 `npm run check` 通过，第三冬 TS **689/689**。堆叠/战略模式/浮桥/进格应答、机械化燃油支付、炮击与战斗仍未接。

## 2026-11-29 剧本 01 单枚燃油

机械化/轮式/履带单位现在能在移动阶段付 1T 离开出发格：

- 新增 `works/third-winter/rules/dnieper_fuel.gd`。`fuel-campaign-unit` 只在本方 `movement` 阶段可用，校验地面战斗算子、非步行、未 `fueled`、未被编队/HQ 批量油覆盖；来源只接受 `dump:<hex>` **具象补给站**，从 `supplyDumps` 扣 1T；`edge:` 抽象边缘源不是可支付补给，直接拒绝。直拖按 12.3a/12.3c 校验：补给站须在单位 5 MP 内或与其相邻。付油后写 `opening.units[id].fueled=true`。
- `DnieperSupply.debit_dump()` 同步扣减 `supplyDumps` 与 `opening.dumps`，堆耗尽时同时删除两处记录，避免地图仍显示旧库存。
- `dnieper_campaign.gd` 在 `movement` 分支优先分派燃油命令；`dnieper_view.gd` 在选中未加油机械化单位时只列该单位 12.3a/12.3c 拖得到的具象补给站，付油后该单位不再列油源，结束突破/移动入口保留。
- `tests/cases/dnieper_fuel_cases.gd`：真实 `campaign-setup:8` 从 `D53.25` 具象补给站付油后可通过 `D54.24` 移动校验；覆盖重复付油、步行拒绝、无效来源、失败不改盘、抽象边缘源拒收、5 MP 外补给站拒收、侧栏油源与真实会话提交。

六参数 Godot 无头回归 **4454/4454**（较上一切片 +23），全仓 `npm run check` 通过，第三冬 TS **689/689**。堆叠/战略模式/浮桥/进格应答、编队/HQ 批量油、炮击与战斗仍未接。

## 2026-11-29 剧本 01 同格堆叠行军

同格多枚单位现在可以一次走同一路线：

- `dnieper_movement.gd` 的 `move-campaign-ground` 接受 `movers` 多枚，新增 `check_stack`：先验同格，再逐枚复用单枚 `check`，每枚各付 MP；任一未加油、超 MP 或不同格，整次移动拒绝且不改盘。
- 成功后所有成员落到目的格，`groundMovement.moved` 同时记入全部成员；进格控制只改一次。
- `dnieper_view.gd` 在选中单位所在格有至少两枚可动同方地面单位时给“整堆移动（N 枚）”开关；`local_session.gd` 的 `_begin_stack` 只改选择态，下一次点目标格才整堆提交。
- `tests/cases/dnieper_stack_cases.gd`：真实 `campaign-setup:336/337` 从 `B15.14` 整堆走到 `B16.14`，覆盖未加油整堆拒绝、一枚未加油整堆拒绝且不改盘、重复成员、不同格拒绝、侧栏整堆开关和真实会话点格整堆走子。

六参数 Godot 无头回归 **4478/4478**（较上一切片 +24），全仓 `npm run check` 通过，第三冬 TS **689/689**。战略模式、浮桥/进格应答、编队/HQ 批量油、炮击与战斗仍未接。

## 2026-11-29 剧本 01 燃油只取具象补给站

按 OCS 12.3a/12.3c 与 12.5c 收口燃油来源：

- `dnieper_fuel.gd` 不再接受 `edge:<hex>`。地图边缘补给源是抽象 trace 源，不能当具象油款；`sources()` 只列 `supplyDumps` 中库存大于 0 的具象补给站。
- 新增 `_drawable()`：付油前用当前盘面网络校验补给站到单位的 5 MP 直拖或相邻关系；`sources(state,data,side,unit_id)` 同步过滤，侧栏不会再给出拖不到的站。
- 测试改真实 `campaign-setup:8` 从 `D53.25` 取油；新增抽象边缘源拒收、5 MP 外补给站拒收、库存不变断言；堆叠测试改从 `B13.17` 为 `campaign-setup:336/337` 付油。

六参数 Godot 无头回归 **4481/4481**（较上一切片 +3），全仓 `npm run check` 通过，第三冬 TS **689/689**。战略模式、浮桥/进格应答、编队/HQ 批量油、炮击与战斗仍未接。


## 2026-11-29 剧本 01 地面模式与战略行军

在燃油来源修正后，把 5.4/5.8 的地面模式接进 01：

- `dnieper_movement.gd` 新增 `movement_profile()`：按单位当前 `mode` 从 `view.catalog.definitions` 的 `moveProfile` / `moveFaceProfile` 取当面前 MA 与机动类型；`combat` 用战斗面，`move` 用移动面，`strat` 用移动面且 MA ×2。`check()` 不再读算子上的静态 `allowance`，改按当前模式取 MA；履带/轮式仍须先付油。
- 新增 `set-campaign-mode`：只在本方 `movement/普通移动段` 可用；已移动、铁路修理过、混乱进战略、敌方 ZOC 内进战略均拒绝；切换本身不耗 MP。`mode_options()` 给视图同一套可切换模式。
- 战略行军在 `check()` 中逐格拒绝进入敌方 ZOC，并要求路线终点有补给 trace；普通移动面/战斗面仍按原 6.0 规则走。
- `dnieper_view.gd` 选中地面单位时先列可切换模式，再列该单位可拖到的具象补给站；名册投 `mode` 与按面 MA。`local_session.gd` 在模式切换后保留选中算子，便于连续操作。
- `tests/cases/dnieper_mode_cases.gd`：真实 `campaign-setup:8`（`D55.25`）战斗面 6 / 移动面 14 / 战略 28；12 MP 路线在移动面与战略模式通过、战斗面不足；战略终点无 trace 拒绝；真实 `campaign-setup:84` 邻格 `D47.25` 的敌方 ZOC 拒绝；已移动、铁路修理、混乱与 ZOC 内切换拒绝；侧栏模式行与真实会话模式切换。

六参数 Godot 无头回归 **4514/4514**（较上一切片 +33），全仓 `npm run check` 通过，第三冬 TS **689/689**。浮桥/进格应答、编队/HQ 批量油、移动后补给阶段、炮击与战斗仍未接。


## 2026-11-29 剧本 01 HQ 投送与燃油取油

按 12.3a/12.3b-C/12.5c 把 HQ 的拖取与投送接到 01：

- `dnieper_supply.gd` 的 `facts()` 不再复用初设缓存的 `headquarters.throwRange`（那只是战斗面值）：按单位当前 `mode` 从 `view.catalog.definitions` 的 `combatStats.dropRange` / `moveStats.dropRange` 重算——`Sov HQ 44th Army` 战斗面 10、移动面 7。战略模式的 HQ 直接不进投送清单（12.3b-C）；Kessel HQ 标 `selfContained`，仍走自己的自足源。
- `dnieper_fuel.gd` 的单枚取油从“只能直拖”改为 12.6f 的直拖或 HQ 投递：单位可在任何本方 HQ 的当前面投送范围内经该 HQ 取具象补给站的 T；来源仍限定 `dump:`，抽象边缘源继续拒收。5 MP 距离按单位自身机动类型取，不再固定 `truck`。
- `tests/cases/dnieper_hq_cases.gd`：`campaign-setup:661`（`D50.11`）战斗面 10 / 移动面 7 / 战略不投送；`D51.21` 单位在战斗面经 HQ 可用 `D51.15`、移动面不可；真实会话切面后投送同步收窄；`campaign-setup:8` 直拖够不到 `D51.15`，但经 HQ 可付油并从堆扣 1T，侧栏同名出行。

## 2026-11-29 剧本 01 移动阶段收口

按 `playerPhases` 与 `campaign-match` 把移动阶段的关闭接上：

- `dnieper_movement.gd` 新增 `complete-campaign-movement-phase`：只能在 `movementSegment == "barrage"` 时关闭（普通移动段先结束）；关闭时清 `movementSegment / khersonFerryPhase / supplyPhase / breakdownAbsorb` 与炮击、攻击账本，再按 `advancePlayerTurn` 推进到 `supply`。
- `dnieper_view.gd` 在 barrage 段给出“结束移动阶段（进入补给）”一行；普通移动段仍只有“结束移动段”。
- `dnieper_campaign.gd` 对 `supply` 阶段动作显式返回 `campaign_supply_unavailable`：01 的 `supplyPhase` 盘面在 TS 侧未配置（`dnieper-ground-movement.ts` 只有 `reAfterLoss: () => undefined`），补给阶段需要先补 `currentRe` / `printedSteps` 与 13.5a 折算表，不能凭空造事实。
- `tests/cases/dnieper_phase_cases.gd`：未结束普通移动段时关闭被拒；barrage 后关闭进入 `supply` 并保持行动方；补给动作显式拒绝；侧栏入口按段位切换；非行动方关闭被拒。

六参数 Godot 无头回归 **4553/4553**（较上一切片 +39），全仓 `npm run check` 通过，第三冬 TS **689/689**。



## 2026-11-29 剧本 01 印刷步数与当前 RE 折算

上一节把“缺 13.5a 折算表”写成了阻塞，这个判断已更正：**OCS 4.3「4.6 团级当量」正文就给了折算口径**——「一个多军力单位每损失 1 点军力，其 RE 规模便减一（9.11）。所有其他战斗单位在承受军力损失时，都视为只有 1 点军力」。所以损失后的 RE 是整数递减，不是按剩余步比例折算。

- 导出器 `godot-dnieper-opening-data.mjs` 新增 `printedSteps`（`source.faces.move` 非空即 2 步，与 `kirovograd-air-strike-board.ts` 同口径）与 `currentRe = max(0, printedRe - stepsLost)`。01 实测：743 枚双面多步、81 枚单面单步（含 `air-army-hq`/`luftflotte-hq` 两类无步数的盒内指挥标记）；41 枚已有步损，例如 `campaign-setup:459` 4 RE / 2 步 / 损 2 → 当前 2 RE。
- `dnieper_supply.gd` 新增 `current_re(unit, extra_losses)`：在数据包的当前 RE 上继续按 4.6 递减，减到 0 表示不再保有 RE（应进 Dead Pile）；单步单位损失即整枚消灭。
- `tests/cases/dnieper_steps_cases.gd`：全量校验 `printedSteps ∈ {1,2}` 且与定义 move 面一致、所有步损单位都是多步、`currentRe` 全量等于 `printedRe - stepsLost`，并用 `campaign-setup:38/131/459` 与 `current_re` 的 0/1/2 递减作锚点。
- 口径边界：TTW 两本玩家手册里的 Rebuild Chart（`TTW_Soviet_Booklet.pdf` p3、`TTW_Axis_Booklet.pdf` p3）给的是 **Pax/Eq 重建成本（per step）**，例如步兵师 2x Pax per step、坦克营 1x Eq；它管 13.5 重建，不能拿来当 RE 折算。RE 折算唯一依据是通规 4.6 / 9.11。

六参数 Godot 无头回归 **4570/4570**（较上一切片 +6），全仓 `npm run check` 通过（TS 689/689、Godot 向量一致）。

## 2026-11-30 剧本 01 补给阶段：恢复与喂食窗口

`playerPhases` 的 supply 段按 `campaign-supply-phase.ts` 分四步（恢复 → 喂食 → 损耗 → 收口），本轮落地前两步的入口：

- 新模块 `dnieper_supply_stage.gd`（与管增援补给表的 `dnieper_supply_phase.gd` 分开）：`position()` 只纳入本方战斗面且仍保有 RE 的地面单位，源由具象堆（`dump:<hex>`，带 T）与地图边缘源（`edge:<hex>`，无限）组成，可用性统一走 `SupplyNetwork.can_use_dump`。
- 内部补给恢复（12.6）：成本 `max(1, RE) × 2`，多步单位按当前 RE。01 数据包没有 `internalStocks`，义务为空，所以 `complete-campaign-stock-recovery` 直接结算并打开喂食窗口。
- 喂食窗口（12.6f）：为每个单位存 `trace(hex, mobility)` 选项，编队只有在「全成员共享同一锚点」时才算自带 trace，否则列出待选锚点；`has_trace()` 区分直取 `direct:<源>` 与经 HQ `hq:<总部>`。
- `dnieper_campaign.gd` 的 supply 分支改走本模块；`dnieper_view.gd` 在恢复段给出「完成内部补给恢复（12.6）」。喂食付款、损耗掷骰与 assign 仍返回 `campaign_supply_feeding_unmigrated`。
- `tests/cases/dnieper_supply_stage_cases.gd`：恢复前收口被拒、非行动方被拒、恢复后打开喂食窗口且 trace 覆盖每个单位、重放被拒、分段视图与侧栏入口切换。

六参数 Godot 无头回归 **4586/4586**（较上一切片 +16），全仓 `npm run check` 通过。

## 2026-11-30 剧本 01 补给阶段：喂食、损耗与收口

- 编队锚点：`choose-campaign-formation-trace` 只能在喂食开始前选定，锚点必须在该编队的候选里。
- 喂食（12.6f）：每笔付款带 source + portions，受喂单位必须未喂、无 trace、非战略模式且能用到该源；每单位必须覆盖全部当前 RE；每源收 `ceil((已喂+RE)/2) − ceil(已喂/2)` 点 SP，具象堆扣 T、边缘源不记账。
- 损耗（12.8b）：无 trace 且未喂的堆标 `outOfSupply`，逐堆掷两骰，AR 取堆内最高（战略模式且未混乱按 0），`steps ≥ 5` 加 3；A/R 表按 `packages/series/src/attrition.ts` 的阈值表落地。骰序 before/after 记进结果。
- 分配：只能给当前第一堆，步数之和必须等于本堆损失；单位全损时置 `deadPile` 并离开地图（2.4d 损耗不生成残部），否则按 4.6 折减 `stepsLost/currentRe`。
- 收口：`complete-campaign-supply` 清 `supplyPhase`、`lateTurnSegment = movement`、`cursor.phase = reaction`（reaction 由非行动方行动，见 `actingSide`）。
- **重要修正**：`printedSteps` 不能只按 `faces.move` 判。01 里 512 枚 1 RE 的两面算子只有 1 步，只有 `faces.move` 且 RE ≥ 2 才是多步；修正后 231 多步 / 593 单步，41 枚已有步损全部落在多步单位里。
- `tests/cases/dnieper_supply_stage_cases.gd` 追加整段驱动：选完全部编队锚点 → 检查损耗（断言每堆掷两骰、drawCount +2×堆数）→ 逐堆分配 → 收口进入 reaction。

六参数 Godot 无头回归 **4671/4671**，全仓 `npm run check` 通过。

## 2026-11-30 Godot 存档续档：迁移、写锁与槽位列表

- 信封 `VERSION` 升到 2，新增 `savedAt`。`native_store.gd` 的 `migrate()` 把 v1 及更早的档补齐 `version/scenario/seriesRules/savedAt`（旧档时间取文件修改时间），高于当前版本的档返回 `save_version` 明确拒绝；`restore()` 先迁移再走原有指纹/回执/骰序/格号校验。
- 写盘前在存档同目录取 `<档>.lock`，内容是 pid、时间与 token。存活进程持有且未超 120 秒的锁拒绝写入（`save_locked`）；过期或进程已退出的锁视为残留可接管。临时文件 rename 落盘后按 token 释放锁，覆盖写不残留锁。`native_bridge.gd` 遇到 `save_locked` 只跳过本次落盘，后续命令继续尝试。
- `NativeStore.slots(dir)`/`metadata(path)` 只列可解析、可迁移且带 `record` 的槽位，返回 `name/scenario/revision/fingerprint/savedAt`，按时间倒序；坏档、锁与临时文件不出现。
- 菜单主页面在有可续档位时出现唯一「继续对局」入口；存档页只列 08/01 的已知槽位（剧本、修订、时间），点击按槽位路径设置 `OCS_NATIVE_SAVE` 并带 `OCS_NATIVE_RESUME=1` 进入原生场景；不可用槽位不出现，页内不放描述文字，说明收进右下 `?`。
- `save_resume_cases.gd` 新增迁移（缺字段补齐、上一版补齐、更高版本拒绝、非法版本拒绝）、写锁（持锁拒写、被拒不改原档、过期锁接管、写后释放）与槽位列表（元信息、修订、时间、坏档跳过、倒序）用例；先红后绿。

六参数 Godot 无头回归 **5406/5406**，第三冬 `npm test` **710/710**，仓根 `npm run check` 通过。
