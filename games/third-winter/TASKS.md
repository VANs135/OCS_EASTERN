# 《第三冬》研发任务清单

本清单持续更新。2026-11-21 的引擎缺项盘点已归档，见[归档索引](docs/archive/README.md)；本表部分组合待办包含已完成的子项，开发前按代码和当前门禁核对。Godot 六参数无头回归的第 6 个参数必须是 `08-arrivals.json`，不能传 `08-air.json`（后者由 `air_cases.gd` 自动读取），传错会得到偏低的假绿。

后续实现遵循仓库的[开发规范](../../AGENTS.md)。新增规则接到正常命令入口后，按实际可结算范围记录进度。

当前优先完善规则引擎，先做到全景剧本可运行。旧档迁移和面向玩家的存档验收排在该里程碑之后。
开发期间验证单项机制和数据。全剧本测试由用户在最终阶段统一安排。2026-11-27 用户裁定：全机制验收以剧本 01「第聂伯河之战」为准，09 只作子集回归；验收阶梯见[剧本01全机制验收基线](docs/2026-11-27-剧本01全机制验收基线.md)。

代码分工与规则窗口见[规则三层分工与优先级](docs/2026-11-26-规则三层分工与优先级.md)，阶段／环节／步见[全回合流程矩阵](docs/2026-11-21-全回合流程矩阵.md)；历史模块化方案已归档到[archive](docs/archive/README.md)。

从斯摩棱斯克提取通规的批次、接点和验收标准见[通规移植方案](docs/2026-11-22-斯摩棱斯克通规移植方案.md)。全景已接到增援的整编、换装、抽象补员点数重建（核心），以及普通地面移动、图内铁路运输和主动改轨。飞机合并可独立提交。下一步是重建表成本装配、特殊替换与 HQ 免费重建，以及铁路正式剧本装配及其余专规运输方式。剩余通规与专规按子系统依赖排序的补全路线见[通规专规补全方案](docs/2026-11-26-通规专规补全方案.md)。该方案已于 2026-11-26 复审：条款号与模块归属按通规章节标题、斯摩棱斯克条文索引和专规条款表更正，现状按代码核对，新增批次 6b（拆分与吸收）。批次 6 战斗地基核心（炮击环＋地面战斗环）已接通并 push，剩余子机制与批次 6b 见方案进度。

按[全回合流程矩阵](docs/2026-11-21-全回合流程矩阵.md)接通阶段、环节和步。该表含各阵营应答、独立检定和后续 TODO。增援的详细时点见[全景增援阶段流程](docs/2026-11-21-全景增援阶段流程.md)。

首个交付剧本为瓶中蝎（Scorpion）。验收目标是两名异地玩家在 Windows 安装版中完成初设、互相应答、断线续局和终局结算，并能用同一规则内核进行本地热座。

规则依据为 OCS v4.3 通规及图表、《第三冬》Living 专规和瓶中蝎剧本册、小地图。斯摩棱斯克已实现的通规优先提取到 `packages/series` 复用，第三冬专规留在本作。术语采用「射击」统称炮击、轰炸、低空扫射，overrun 为「突袭」，9.14d 为「延补队崩溃」。

## 已通过核验

- [x] 2026-12-01，09 接入补给段（12.6/12.8/12.10e）：`complete-movement` 后由 `dnieper_supply_stage.gd` 接管，内部补给恢复 → trace/喂食锚点 → 检查断补损耗 → 逐堆分配 → 收口进入 reaction；之后 `ground-move` 以 `movement_phase` 拒绝，未接的反应动作以 `unsupported_action` 拒绝。真实 09 包：73 个补给单位、4 个源、0 个编队锚点、26 堆断补、36 步损耗、27 个 `outOfSupply`，收口进入 reaction。Godot **7392/7392**；仓根 `check` 通过。

- [x] 2026-12-01，接缝重叠格按 canonical 合并（`SEAM1023`）。上下图对同一物理格/同一条接缝边各印一次，地图库数据保持最新版原样；map index 把同组开放边并入对应的规范格边，公路/铁路按并集连通，不再把两边的印刷差异计为待裁定。新增用例覆盖双生格只算一个节点、`D56.33 ↔ B57.0` 跨图相邻与铁路连通、开放边不再重复计入图外接口。实测 01–09 审计的 `seamTransportDisagreements`、`seamGroupsWithDifferentEndpoints`、`mismatchedHexTwins`、`disputedConnections` 均为 0（`seamMergedGroups=1102`）；其余 exit 1 仅来自既有的 `family-choice` 等非接缝项。第三冬 npm **741/741**；仓根 `check` 通过。

- [x] 2026-12-01，`Truck Points` 族选择定为 `Axis Truck`：别名族内恰有一个本方 `Axis `/`Sov ` 前缀规范名时直接取它，不再落到 `family-choice`。实测 01/02/03/05/07 的 `family-choice` 与 `pendingOrders` 均归零；02 仍 exit 1 仅因既有的 3 条 `ambiguous-loss-source`。第三冬 npm **742/742**；仓根 `check` 通过。

- [x] 2026-12-01，`organic_truck:true` 按编内卡车理解，`ttw_truck_067` 不删：它不是通用运输点，而是某个编队 TO&E 的运输点，删掉会丢失归属信息。通用名解析现在先排除 `organic_truck` 成员，`Truck Points` 只解析到 `Axis Truck`，不会落到编内条目。区别：`Axis Truck`（`tp_003`，无编内归属）可作剧本通用运输点；`Ge Truck`（`ttw_truck_067`）及 `Ge Truck 2/45`、`3/45`、`4/45`、`5/45`（`ttw_truck_066`、`068–070`）都是编内卡车，只能给所属编队使用。

- [ ] 编内卡车归属缺口：上述 5 个 Ge Truck 行的 `formation`/`parent_fmt`/`parent_unit` 均为空，`formation_groups.json` 的 `members`/`organic_truck` 也没有指向它们，OOB/剧本不按名引用。现有 v2 字段没有「编内归属 + 仅本编队可用」的位置。结构建议：在 `units_transport.json` 的编内行加 `organic_of`（编队 code）与 `usage: "owner-only"`，由编成数据回填；找不到归属的保持空并登记。待确认后再改库。2026-12-01 现状：外部 `units_transport.json` 已无这 5 行（14 条），但 `meta.count` 仍为 19、`units_manifest.json` 仍引用它们，导致 `audit:campaign` 加载算子库即失败；删或留须先定夺并同步计数。

- [x] 2026-12-01，`audit:campaign` 剩余 exit 1 归因，先修可解项：
  - 已修渠道契约：03 `any army or army group hq (on map C or D)` 按 C/D 图幅解析；04 `at specified hex A62.20` 按 `fixed-hex` 解析。实测 `pendingOrders` 03 **4→3**、04 **78→31**；`unresolvedReferences` 不变。第三冬 npm **734/734**，仓根 `check` 通过。
  - 待裁定／数据缺口（未放宽审计、未造数）：① `river=pending` 是外部地图库 `map_edges.meta.river_state=pending`（3454 条 `river_class_status=auto_pending_visual`），需用户逐边目检封版；② 04/05/06 `victory.sourceRows=0` 与剧本「不使用 VP 累计」一致，审计要求 ≥1 条 `vpSources` 属过严，需补机器可读契约字段（如 `usesVp=false`）后再豁免；③ 02/03/05 `ambiguous-loss-source`（如 `one is -1 step` 未指明哪个单位减员）需原文或用户裁定；④ 01/02/03/05/07 的 `Supply Point`/`Truck Points`/`Wagon Points`/`8th Air Army HQ Marker` 等 marker 不在单位库别名，属数据缺口；⑤ 04 城市渠道 `Uman`/`Lvov`/`Vinnitsa`、07 `A1.22 or A1.24` 与「东缘 / xx.25 行」渠道、01/02 `variable`、02 `special arrival` 空组需规则或原文裁定；⑥ 06 的 13 个初设单位位于 C 幅 row34/35 接缝行，canonical 归到 A/B 后落在 `panels C` 之外，需裁定 C 幅是否包含接缝行，并让 map index 暴露面板归属。

- [x] 2026-12-01，将九个剧本的 Godot 开局包纳入版本库：`dist/godot/01–09-opening-data.json` 共 16,728,300 字节，以 `git add -f` 跟踪，其余 `dist` 产物仍忽略。包内 `view.model.imageDirectory` 保留生成机素材路径，地图与辅助卡图片仍需外部素材根。

- [x] 2026-12-01，收口 Godot 剧本可玩性登记：新增 `godot/works/third-winter/scenarios/registry.json`、`scenario_registry.gd`、`tests/cases/scenario_registry_cases.gd`。九行登记 `playable/dataStatus/playArea/victory/events`；01–09 均已接通作品层入口，02–07 接初设盘面，09 接原生初设与首回合天气，均标 `playable=true`、`dataStatus=wired`。用例修正静态调用并交叉核对 09 声明。Godot 六参数 **7211/7211**；第三冬 npm **730/730**；仓根 `check` 通过。`audit:campaign` 对 02–07 的 `playArea` 已于 2026-12-01 改为读 `scenarios/<id>/scenario.json` 后全部 `configured`，见[九剧本数据盘点](docs/2026-11-30-九剧本数据盘点.md) §15.2。

- [x] 2026-12-01，Godot 作品层接入剧本 07「胡贝口袋」。新增 `works/third-winter/scenarios/07-hubes-pocket/`（`opening.gd`、`hube_match.gd`、`hube_rules.gd`），复用 01–06 的战役引擎；`scripts/godot-hube-opening-data.mjs` 读 `scenarios/07-hubes-pocket/scenario.json` 的 `playArea`（仅 A 图）生成 `dist/godot/07-opening-data.json`（2,232 格、281 枚地面算子 + 28 条编成/Kessel/KG 初设条目、0 架在盘飞机 + 31 架待放置、15 处机场、1 处工事、6 处铁路端点、19 个补给堆共 66 SP、43 条增援令，包内指纹 `ae59cd88…`，文件指纹 `sha256:7ce1bcbe94959aed`）；`local_session.gd`、`menu.gd`、`native_bridge.gd` 增加 07 分支与 `hube-07.json` 存档；`scenario.json` 升 `playable`、`work.json` 登记。Godot 六参数 **7138/7138**；第三冬 npm **730/730**；仓根 `check` 通过。数据缺口见[九剧本数据盘点](docs/2026-11-30-九剧本数据盘点.md) §14.3。

- [x] 2026-12-01，Godot 作品层接入剧本 06「罗马尼亚终局」。新增 `works/third-winter/scenarios/06-rumanian-finish/`（`opening.gd`、`rumanian_match.gd`、`rumanian_rules.gd`），复用 01–05 的战役引擎；`scripts/godot-rumanian-opening-data.mjs` 读 `scenarios/06-rumanian-finish/scenario.json` 的 `playArea`（仅 C 图）生成 `dist/godot/06-opening-data.json`（2,108 格、382 枚地面算子 + 26 条编成/Kessel/KG 初设条目、2 架在盘飞机 + 43 架待放置、13 处机场、6 处工事、4 处铁路端点、20 个补给堆共 30 SP、24 条增援令，包内指纹 `00499747…`，文件指纹 `sha256:e61ac21d2d7bd210`）；`local_session.gd`、`menu.gd`、`native_bridge.gd` 增加 06 分支与 `rumanian-06.json` 存档；`scenario.json` 升 `playable`、`work.json` 登记；第 2 方面军 HQ 因初设格 C29.35 超出 C 图网格以 `hqId=null` 保留姿态并登记缺口。Godot 六参数 **7066/7066**；第三冬 npm **730/730**；仓根 `check` 通过。数据缺口见[九剧本数据盘点](docs/2026-11-30-九剧本数据盘点.md) §13.3。

- [x] 2026-12-01，Godot 作品层接入剧本 05「第 II SS 装甲军反击」。新增 `works/third-winter/scenarios/05-ii-ss-pz-corps-strike/`（`opening.gd`、`ii_ss_match.gd`、`ii_ss_rules.gd`），复用 01–04 的战役引擎；`scripts/godot-ii-ss-opening-data.mjs` 读 `scenarios/05-ii-ss-pz-corps-strike/scenario.json` 的 `playArea`（仅 A 图）生成 `dist/godot/05-opening-data.json`（2,232 格、321 枚地面算子 + 27 条编成/Kessel/KG 初设条目、0 架在盘飞机 + 49 架待放置、26 处机场、9 处工事、5 处铁路端点、15 个补给堆共 28 SP、64 条增援令，包内指纹 `5b125d89…`，文件指纹 `sha256:7a6c7fbdba4c91de`）；`local_session.gd`、`menu.gd`、`native_bridge.gd` 增加 05 分支与 `ii-ss-05.json` 存档；`scenario.json` 升 `playable`、`work.json` 登记；天气阶段沿用 `randomEvents=false` 跳过随机事件。Godot 六参数 **6993/6993**；第三冬 npm **730/730**；仓根 `check` 通过。数据缺口见[九剧本数据盘点](docs/2026-11-30-九剧本数据盘点.md) §12.3。

- [x] 2026-12-01，Godot 作品层接入剧本 04「曼施坦因的救火队」。新增 `works/third-winter/scenarios/04-mansteins-fire-brigade/`（`opening.gd`、`fire_brigade_match.gd`、`fire_brigade_rules.gd`），复用 01/02/03 的战役引擎；`scripts/godot-mansteins-opening-data.mjs` 读 `scenarios/04-mansteins-fire-brigade/scenario.json` 的 `playArea`（仅 A 图）生成 `dist/godot/04-opening-data.json`（2,232 格、245 枚地面算子 + 19 条编成条目、0 架在盘飞机 + 41 架待放置、18 处机场、6 处工事、2 处铁路端点、11 个补给堆共 25 SP、88 条增援令，包内指纹 `41104e7f…`，文件指纹 `sha256:aa62807c01edc555`）；`local_session.gd`、`menu.gd`、`native_bridge.gd` 增加 04 分支与 `manstein-04.json` 存档；`scenario.json` 升 `playable`、`work.json` 登记；天气阶段在 `randomEvents=false` 时跳过随机事件。Godot 六参数 **6932/6932**；第三冬 npm **730/730**；仓根 `check` 通过。数据缺口见[九剧本数据盘点](docs/2026-11-30-九剧本数据盘点.md) §11.3。

- [x] 2026-12-01，Godot 作品层接入剧本 03「红色雷霆」。新增 `works/third-winter/scenarios/03-red-thunder/`（`opening.gd`、`red_thunder_match.gd`、`red_thunder_rules.gd`），复用 01/02 的 `DnieperCampaign` / `DnieperView` / `DnieperVictory`，只参数化场景号、日期、回合数、首回合天气、方面军姿态与胜利阈值；`local_session.gd`、`menu.gd`、`native_bridge.gd` 增加 03 分支与 `red-thunder-03.json` 存档；`scripts/godot-red-thunder-opening-data.mjs` 读 `scenarios/03-red-thunder/scenario.json` 的 `playArea`（A/C 双图）生成 `dist/godot/03-opening-data.json`（4,340 格、761 枚地面算子、2 架在盘飞机 + 89 架待放置、39 处机场、15 处工事、9 处铁路端点、58 SP 盘面补给、88 条增援令，包内指纹 `1dc0e132…`，文件指纹 `sha256:60a4298ce2dcd42c`）；`scenario.json` 升 `playable`，`work.json` 登记。Godot 六参数 **6878/6878**；第三冬 npm **730/730**；仓根 `check` 通过。数据缺口 12 条见[九剧本数据盘点](docs/2026-11-30-九剧本数据盘点.md) §10.3。

- [x] 2026-11-30，Godot 作品层接入剧本 02「诸神的黄昏」。新增 `works/third-winter/scenarios/02-gotterdammerung/`（`opening.gd`、`gotterdammerung_match.gd`、`gotterdammerung_rules.gd`），复用 01 的 `DnieperCampaign` / `DnieperView` / `DnieperVictory`，只参数化场景号、日期、回合数；`local_session.gd`、`menu.gd`、`native_bridge.gd` 增加 02 分支与 `gotterdammerung-02.json` 存档；`scripts/godot-gotterdammerung-opening-data.mjs` 生成 `dist/godot/02-opening-data.json`（8677 格、936 地面算子、4 在盘飞机 + 99 待放置、345 条增援令，指纹 `c42c61a6…667e`），可玩区域读 `scenarios/02-gotterdammerung/scenario.json` 的 `playArea`；`scenario.json` 升 `playable` 并补 `reinforcements`，`work.json` 登记；首回合跳补给表/补员表做成 `skip-campaign-supply-tables` / `skip-campaign-replacement-tables`。Godot 六参数 **6557/6557**。数据缺口逐条见[九剧本数据盘点](docs/2026-11-30-九剧本数据盘点.md) §9.3。
- [x] 2026-12-01，消除 `audit:campaign` 的 `playArea` 差异：`src/ttw/campaign/play-area.ts` 收敛为纯校验/裁剪，新增 `src/ttw/campaign/play-area-files.mjs` 读 `scenarios/<id>/scenario.json` 的 `playArea`；删除 01/09 的硬编码分支。01–07、09 全部 `configured`（01 `all-map/8677`、02 `all-map/8677`、03 `panels A,C/4340`、04/05/07 `panels A/2232`、06 `panels C/2108`、09 `panel-window D/403`），08 由脚本显式拒绝。第三冬 npm **733/733**；仓根 `check` 通过（边界、typecheck、各 workspace）。

- [x] 2026-11-30，§15.2–§15.4、§13.8d 机场施工作品命令接通。新增 `works/third-winter/rules/airfield_work.gd`，按工事命令同形接入 `{type:"work-airfield", operation, hex, unitIds, payments}`；`scorpion_match.gd` 分派，`scorpion_view.gd` 在移动阶段右键菜单列出新建/升级/降级/跑道与 4T／3T／1T 付款行。阶段门、工程单位与格内 1 RE 资格事实、费用扣除、施工后等级写回及 `airfieldCapacityChoice` 均在作品层，资格与拒绝码复用 `scripts/rules/series/airfield_work.gd`。新增 `tests/cases/session_airfield_cases.gd`（新建、降级、跑道、拒绝路径与菜单）。Godot 六参数 **5786/5786**；第三冬 npm **728/730**（仅已知 307、369 外部库漂移）；仓根 `check` 的边界检查与 typecheck 通过，third-winter 测试失败同为上述两项。
- 数据缺口（只登记，不改地形库与地图素材库）：08 数据包 `view.catalog.definitions` 只有 `Air Strip 1–4` 的美术映射，没有跑道 marker 定义；实库 `build-strip` 会以 `airfield-strip-pool-empty` 拒绝。数据包补齐 marker 定义后，作品命令与菜单即可直接使用。

- [x] 2026-11-30，§15.2–§15.4、§13.8d 机场施工判定上提 Godot 通规。新增 `scripts/rules/series/airfield_work.gd`：修建/升级/降级/简易跑道的拒绝码、运输点费用与施工后等级；三级上限与 4T／3T／1T 取 `constants.gd` 的 `airbase.*` 契约常量，不在模块内写字面量。条款登记 `airbase.work`（`ruleset.gd` `CLAUSES`）。新增 `series_airfield_work_cases.gd`。Godot 六参数 **5486/5486**；第三冬 npm **726/730**（4 项均为外部数据库城市数/轨距/专规族计数漂移，本次只改 GDScript）；仓根 `check` 的 series **78/78**、probe-mini **6/6** 与边界检查通过，仅 third-winter 外部数据失败。

- [x] 2026-11-30，§13.7a 编队追溯判定上提 Godot 通规。新增 `scripts/rules/series/formation.gd`：同编队成员没有全员共用来源时生成待选分组，保留成员顺序并排序来源；作品 `supply_phase.open_window` 只收集成员与 `direct:`／`hq:` 来源名，`splits` 由通规返回，删除作品内的共同来源枚举。条款登记 `formation.splitSources`（`ruleset.gd` `CLAUSES`）。新增 `series_formation_cases.gd`。Godot 六参数 **5450/5450**；第三冬 npm **727/730**（同 3 项外部数据城市数/轨距计数漂移）；仓根 `check` 的 series **78/78**、probe-mini **6/6** 通过，仅 third-winter 外部数据 3 项失败。

- [x] 2026-11-30，§13.9 合并判定上提 Godot 通规。新增 `scripts/rules/series/consolidation.gd`：多步单位资格、同格同面同步分组键、留存步数与溢出损失、§13.9-2/3 编成互换、§13.9-4/§14.1b 飞机合并均为纯判定；作品 `dnieper_rebuild.gd` 只保留错误码、死堆/RVGK/档案检查与状态写入，`_consolidation_groups` 改用通规组键，`_consolidate` 改用通规留存步数。条款登记 `ground.consolidation`（`ruleset.gd` `CLAUSES`）。新增 `series_consolidation_cases.gd`。Godot 六参数 **5438/5438**；第三冬 npm **727/730**，3 项失败为外部数据库城市数 211≠210 与 01 轨距计数漂移，本次只改 GDScript；仓根 `check:boundaries` 通过。

- [x] 2026-11-30，阶段 5 最小第二作演练与通规对外面固化。新增 `packages/series/src/contracts/surface.ts`（`77e744a`）：5 个能力点与 Godot `RULES` 同键同来源，13 个 `series:ruleset-*` 拒绝码与 `series:manifest-<field>` 前缀登记，判定链沿用 `veto(hook, facts)`；`surface.test.mjs` 校验能力点、拒绝码与第三冬清单一致，series **78/78**。接入文档与四份模板见[通规对外面与接入清单](../../docs/2026-11-30-通规对外面与接入清单.md)（`00ff448`）。新增真实工作区 `games/probe-mini`（`f18f6c4`）：1 个 `work.json`、1 个 `00-smoke` 剧本、专规 1 条 `add` 常量与 1 个 judge、剧本 1 条覆盖与 1 个 judge，3 格地图与双方各 1 单位；只引用 `packages/series` 对外面，未改 `packages/series`。演练覆盖三层来源（series/work/scenario）、`pbm:`/`s00:` 否决链、8 阶段×双方 16 次推进后回合收口、补给义务 recovery→feeding→attrition→complete；probe-mini **6/6**，第三冬 npm **709/709**，Godot 向量一致，仓根检查通过。本轮未做战斗结算、存档/续档与 Godot 侧第二作接入。

- [x] 2026-11-30，阶段 4 机制去重收口（A1–A7）。A1 堆叠 `226d0db`、A3 工事 `465e0f0`、A4 延伸器 `b000fa6`、A5 运输队缴获 `8cc0339`、A6/A7 Godot 01 燃油取值与损失分配 `9257ea6`：只改判定调用，动作 `type`、存档字段与导出名未动。A5 的 08 缴获骰表与 `settleScorpionTransports` 结算留在作品层；A6 只复用 `single_unit_tokens()`，取油距离与具象补给站口径保留 01（通规没有单枚燃油窗口函数，`bulk_window_open` 仅覆盖 12.5c-A/B，不改用）；A7 逐点均摊改走 `combat_loss_order.gd`，01 的 HQ 歼灭 VP、残部与 Kessel 返还在作品层。A2 核对后 01 已在用 `series/combat.combatLossAllocation`，降为 B 类。B 类（损耗、燃油、拆解/吸收、补给阶段、堆叠入口）两侧同源，仅入口名不同，按清单只登记不改名。Godot 六参数 **5387/5387**，第三冬 npm **709/709**，series **73/73**，仓根检查通过。

- [x] 2026-11-30，战斗损失分配与燃料付款判定上提（`a16c608` 及本次提交）。§9.11c 逐点均摊与首点领导判定在 `scripts/rules/series/combat_loss_order.gd`，作品 `combat_losses.gd` 只核对参战资格；12.5c 批量油窗口、付款合计与油源数在 `series/fuel.gd`，作品 `fuel.gd` 只取事实，付款算术不再留第二份。

- [x] 2026-11-30，地面堆叠归位并入（专线 `d361620`）。通规 `scripts/rules/series/stacking.gd` 是唯一实现，作品 `works/third-winter/rules/stacking.gd` 只做转发；契约键 `stacking.combatReLimit`（§4.8a，10 RE）已在 `constants.gd` / `constants.ts` 登记，并作为 `ground.stacking` 能力点写入 Godot `ruleset.gd`、`work.json` 与 01/08/09 剧本清单；TS `campaign-stacking/combat/breakdown` 改取 `@ocs-eastern/series/stacking`，不再保留字面量 10 的第二入口。

- [x] 2026-11-30，阶段 0 通规规则集契约落地。`packages/series/src/contracts/{ruleset,manifest}.ts` 与 Godot `scripts/rules/series/contracts/{compiled_ruleset,manifest}.gd` 同键同错误码：三层覆盖（专规/剧本）、`{value, layer, rule}` 来源、拒绝码前缀校验与开局 fail-fast（版本、未知键、条款前缀、覆盖白名单、缺 provide）；`packages/series/src/constants.ts` 与 `constants.gd` 登记 10 个带 OCS 条款的通规常量，并由第三冬 npm 用例校验两侧镜像。新增 `work.json` 与 01/08/09 `scenario.json` 清单（数据指纹、剧本状态、所需通规能力）。`check:boundaries` 扩到 TS 的 work／scenarios 层与 Godot 的跨作品、专规依赖剧本、跨剧本三条。Godot 六参数 **5343/5343**，第三冬 npm **697/697**，series **73/73**，仓根检查通过。

- [x] 2026-11-30，Godot 的 08 与 01 采用同一份 OCS v4.3 通规声明。开局和会话恢复固定通规版本、实现版本及选项。地形取费、地面模式、补给追溯和断补损耗从同一份绑定取用，可通过 `describe-series-rules` 查询条款来源。08 正式存档记录通规版本与选项，旧信封按首版默认配置恢复。Godot 六参数 **5288/5288**，第三冬 npm **695/695**，仓根检查通过。OCS v4.3 §21.2 与 §21.10 默认关闭，启用能力待接。作品专规与剧本覆盖留待三层装配阶段验证。

- [x] 剧本 01 Godot 接通 TTW SR §3.4 方面军炮兵标记。苏军在增援阶段为在图集团军 HQ 指定隶属，移动阶段的空海军射击段按攻势姿态、就绪、相邻苏军战斗单位、指挥半径和 HQ 投送范围放置标记。地图可选择单炮、按 RE 射击或选相连火炮合射，守方照常选地形并分配损失。标记格及最多两个相邻格的炮击免付补给，同一炮兵战斗阶段仍可正常付费射击，标记在九回合后恢复。Godot 六参数 **5235/5235**，第三冬 npm **695/695**，仓根检查通过。TTW SR §3.3b 的方面军边界与编成下限需继续接入。

- [x] 剧本 01 Godot 按 OCS v4.3 §5.8、§12.8c 处理战略模式的移动、原始敌方 ZOC、追溯补给、零战力及零 AR。按用户裁定和 OCS v4.3 §4.8b、§5.4a、§5.7，预备按同方同格占用，分到不同格分别计数，部分单位释放时保留原格标记。初设追加、普通移动模式选择、拆堆超限、反应释放和侧栏额度已验证。Godot 六参数 **5217/5217**，第三冬 npm **695/695**，仓根检查通过。

- [x] 2026-11-30，剧本 01 Godot 按双方重建表 p.3 同时支付组合费用。德军 PG Rgt 和苏军 Mech Inf Bde 对应 1 Eq 加 1 Pax，按钮显示两项费用，缺任一点不扣账。苏军编内 Mort Rgt 仍按独立的 1 Eq 条目。Godot 六参数 **5202/5202**，第三冬 npm **695/695**，仓根检查通过。

- [x] 2026-11-30，剧本 01 Godot 事件表与 VP 账本接线。46 条 TTW SR §1.9 原文记录均经正常结算入口，可执行效果生效，仍需前置机制的效果写入 `campaign.events.pending`。TTW SR §5.0a 的两类 HQ 歼灭、波尔塔瓦定时分与事件 VP 变动共用 `campaign.vp`，突然死亡、63 回合和四月三连 Mud 读取该分数。Godot 六参数 **5196/5196**，第三冬 npm **695/695**，仓根检查通过。其余 11 条 VP 来源需要当前地图事实或对应机制。

- [x] 2026-11-30，剧本 01 Godot 统一补员点数。开局、TTW SR §1.7a/b 主表与特殊表、TTW S01 轴心到达日程和 TTW SR §1.9 的补员事件共用 `campaign.replacementPools`，支用与关窗从同账本处理，旧档按当前窗口折算。回合 4 固定 Eq4 和 Eq5 各 1，回合 57 掷 1d6−1 发 Eq5，核验日程与主表、事件奖励累加。C-35 是 B-25 算子到达，已登记待决入场。Godot 六参数 **5145/5145**，第三冬 npm **695/695**，仓根检查通过。

- [x] 2026-11-30，剧本 01 Godot 增援阶段的重建／整编窗口已接通。行动方可从侧栏选择图上或死堆单位，从侧栏或地图右键提交 TTW SR §1.7a 点数重建、§1.7b 特殊补员、OCS v4.3 §13.9-1 整编及 TTW SR §2.3b E、§2.3c G、§2.3d 的独立 HQ 免费回收。关窗结转 Pax／Ally，按死堆资格保留虎式额度并清理当期 Eq／Air 和其他特殊补员。Eq 限死堆，图上缩编原地恢复沿用当前口径。Godot 六参数 **5123/5123**，第三冬 npm **695/695**，仓根检查通过。补员点数来源合并、重建表成本逐行核对，以及 HH／Alert 特殊补员仍待办。

- [x] 2026-11-29 08 空运补给：`AirTransport`（`air_transport.gd`）按 `scorpion-airlift.ts` 接 `supplySource` 装载、`normal / double-capacity / extended` 三档运力、航程与总运力校验、目标机场 `2 × max(1, level)` 卸载容量、留场运输机选择与同阶段已用容量；补给落地走 `SupplyDumps.credit`，报告记录 `airlift.unloading`。`08-air.json` 扩为 **8 接受 / 8 拒绝**，新增 Li.2 从 `s18.07` 运 1T 至 `s18.11` 的 `airliftSupply`，以及三架 Li.2 运 3T、触发目标卸载超容并留场一架的 `airliftLanding`；两者均从侧栏选中格真实提交、逐步比对。Godot 六参数 **3960/3960**，全仓检查通过，第三冬 TS **689/689**。空投待接。

- [x] 2026-11-29 08 地面单位空运：新增 `GroundAirlift`（`ground_airlift.gd`）按 `scorpion-ground-airlift.ts` 校验移动面、步行 allowance ≤10、本段已用移动与 `airlifted`，以 `RE × 2/4` 运输当量装载；卸载落格、撤 `moved`、记入 `airlifted`，损失按 `CombatLosses` 剩余步数结算，空运后移动额度由既有 `GroundMove` 半额限制。`air_transport.gd` 支持补给/地面混装与 `choose-cargo`，侧栏新增“空运单位”行。`08-air.json` 扩为 **9 接受 / 8 拒绝**，`airliftGround` 两架 Li.2 从 `s18.07` 运 2T 步行单位至 `s18.11`，侧栏真实提交并比较新增 `ground` 快照。Godot 六参数 **4012/4012**，全仓检查通过，第三冬 TS **689/689**。空投仍待接。
- [x] 2026-11-29 08 空投与空投计划：新增 `drop_plan.gd` 接 `scorpion-drop-plan.ts` 的 `plan-air-drop` / `delay-air-drop` / `cancel-air-drop` 与 TTW `4301` 资格、提前两回合、非敌方初始补给源目标校验；新增 `phase_occupancy.gd` 在阶段推进时保存起点占位。新增 `airdrop.gd` 按 `scorpion-air-drop.ts` 统计 Active/Aborted 运输机运力、`drop / abort / lose` 处置支配、逐单位/逐 T 跳伞表、敌方战斗/仓库限制、落地 `dropTrace`、`GroundAirlift` 损失与补给记帐；`AirOperations` 接 `air-drop` 宣告、`choose-airdrop-cargo` 子步与返航报告，侧栏新增地面/补给空投行、计划/延后/取消行及处置菜单。`08-air.json` 扩为 **12 接受 / 10 拒绝**，`airdropGround`/`airdropSupply`/`airdropPlanLifecycle` 与拒绝例由 TS 生成并逐步比对；`08-opening-data.json` 的地面定义补 `sourceId`。Godot 六参数 **4033/4033**，全仓检查通过，第三冬 TS **689/689**。08 实库无 `4301`，空投用合成单位验证；反坦克筛选仍待接。
- [x] 2026-11-29 08 反坦克 Flak 损失筛选：`AirOperations` 的 Flak 损失栈按 TTW 2.2f(D) 只保留 `tankBuster` 面，再走 `Air.flak_loss_candidates` 缩圈/唯一直接损失；普通轰炸机不进入该栈。新增 `air_cases.gd` 合成探针（`Ge Hs.129` + `Ge Ju.87D` 直接调用 `_resolve_air_mission`），验证只损失坦克杀手。专规坦克杀手仅 `Hs.129`/`Ju.87G`；08 初设未编入，不生成实库夹具。Godot 六参数 **4036/4036**，全仓检查通过，第三冬 TS **689/689**。
- [x] 2026-11-29 08 空运保留货载全选项：`AirTransport.cargo_options` 按 TS `settleScorpionAirlift` 的 maximal 条件枚举地面单位子集与补给点数的全部合法组合；侧栏 `choose-airlift-cargo` 逐条列出并提交，不再只给贪心单行。`air_cases.gd` 合成容量不足状态验证 3 个 maximal 组合、菜单行和真实提交，并覆盖 `GroundAirlift.unload` 保留一单位/损失另一分支。Godot 六参数 **4040/4040**，全仓检查通过，第三冬 TS **689/689**。
- [x] 2026-11-29 08 反坦克空中炮击：`AirBarrage.prepare` 去掉 `air_barrage_unsupported`，按 TS 只允许 tank-buster 炮击地面单位、要求至少一个 tank-buster 轰炸点、邻格观察员与非贴地射击的移动收口；`execute` 只累计 tank-buster 面强度，目标无 `combatClass != other` 守军时不生成炮击。`Barrage` 对 tank-buster 加 1 点骰修正、把 `[1/2]/1/2/2/3` 覆盖为 `1`（先于半损骰），按印刷战斗面最高强度写 `lossCandidates`；`assign-barrage-loss` 拒绝非候选，侧栏损失菜单同样按候选过滤。专规坦克杀手仅 `Hs.129`/`Ju.87G`；08 初设未编入，`air_cases.gd` 用实际 `Ge Hs.129`/`Ge Ju.87D` 定义补合成探针。另从 `launch-air-mission` 入口验证坦克杀手仍走一般空军阶段/Active/基地/航程与 Flak、返航流程；侧栏不再把坦克杀手列入机场炮击或破路，地面炮击只在目标有黄/红符号单位时保留。Godot 六参数 **4058/4058**，全仓检查通过，第三冬 TS **689/689**。
- [x] 2026-11-29 08 破路地面效果：新增 `scripts/rules/series/trainbusting.gd`，按 OCS 14.8b-c 判定标记只妨碍对方，覆盖同格与步行外相邻格；`GroundMove.check` 在数值地形费上 +1 MP，`Overrun.check` 与突袭续走把 +1 计入 3 MP 进格门槛/余量；`PhaseFlow._complete_cleanup` 与 `Round.complete_cleanup` 按 14.8d 移除对方标记。`move_menu_cases.gd` 验证 +1、同格多枚不叠加、己方标记无效、地图标记与清理过滤；`overrun_cases.gd` 用真实 `s15.14 → s16.13` Rough 边验证 3 MP 突袭被破路推到门槛外。`scorpion_view.map_stacks` 按 `scorpion-map-counters.ts` 读取 `state.trainbusting` 画出轴心/苏军标记，`08-opening-data` 补两张标记面。Godot 六参数 **4066/4066**，全仓检查通过，第三冬 TS **689/689**。铁路运力侧的破路翻倍仍待接。

- [x] 2026-11-29 08 空军地图徽标：`scorpion_view.map_stacks` 按 `scorpion-map-counters.ts` 给任务中飞机标“飞”、待返航标“返”，非激活仍标“停”，并把执行任务/待返航的机计数器压到同格单位之上；`air_cases.gd` 从 `barragePatrol` 的起飞与炮击后状态分别验证“飞”“返”和叠层首位。Godot 六参数 **4069/4069**，全仓检查通过，第三冬 TS **689/689**。

- [x] 2026-11-29 08 油料地图徽标：`scorpion_view._ground_badges` 按 `scorpion-map-counters.ts` 给批量油覆盖的算子画 `misc_fueled`/`misc_fueled-Sv.png`，给单枚已加油算子标“油”；同时把无 `definition` 的合成单位改成容错读取，避免地图投影因测试态缺字段中断。`fuel_menu_cases.gd` 用真实 `setup:land:id:2703:1` 验证两种徽标。Godot 六参数 **4073/4073**，全仓检查通过，第三冬 TS **689/689**。

- [x] 2026-11-29 剧本 01 突破段与普通地面移动：新增 `works/third-winter/rules/dnieper_movement.gd`，`complete-campaign-breakout` 把 `movement/breakout` 收到 `movement/movement`；`move-campaign-ground` 按 TTW 6.0/6.1 与 TS `evaluateGroundStep` 结算步行单枚路线（只结算目的格、最低移动、`all` 横渡、解冻禁行、敌战斗格阻挡、轮式 ZOC 停车），成功后写回 `opening.units`、已有控制格归属与 `groundMovement.moved`；机械化/轮式/履带在燃油命令未接前明确拒绝；`complete-campaign-ground-movement` 进入 `barrage`。`dnieper_campaign.gd` 接移动分派，`local_session.gd` 恢复 01 选子/点目标格走子，`dnieper_view.gd` 投射苏军移动名册、突破/结束移动入口与“移动 · 炮击准备”标签。`dnieper_movement_cases.gd` 用真实 `campaign-setup:1` 从 `D59.29` 走到 `D59.30`，校验突破收口、名册、二次移动、燃油拒绝、敌战斗格、解冻、错误席位、原子性、真实会话点选与结束移动；`dnieper_rebuild_cases.gd` 改为给突破入口。Godot 六参数 **4431/4431**（+30），全仓检查通过，第三冬 TS **689/689**。堆叠/战略模式/浮桥/进格应答、机械化燃油支付与战斗仍未接。
- [x] 2026-11-29 剧本 01 重建段收口与进入移动：新增 `dnieper_rebuild_phase.gd`，完成重建/合并时把未花 PAX/Ally 写入 `replacementHoldings`，增援阶段转 `closing`；再关闭增援进入 `movement/breakout`。`dnieper_campaign.gd` 让 `closing` 继续走增援内核，`dnieper_view.gd` 给“完成重建/合并（1.7d）”“结束增援阶段”并投影“移动 · 突破”。`dnieper_rebuild_cases.gd` 校验入账、对方持有不污染、进入苏军突破；`dnieper_campaign_cases.gd` 主线扩到修订 12 与移动标签。Godot 六参数 **4401/4401**（+17）。实际重建候选/合并、损失与 dead pile 未接；移动操作未接。
- [x] 2026-11-29 剧本 01 补员表与特殊补员：新增通用 `campaign_replacement_tables.gd`（TTW 1.7a 双方主表、1.7b 轴心/SR 特殊表）与 01 胶水 `dnieper_replacement_phase.gd`：主表 2d6、特殊表 1d6、`replacementAward`/`specialReplacements`、无特殊直接进入 `rebuild-consolidate`、重复掷骰拒绝。`dnieper_reinforcement.gd` 在 `variable-replacements` 段转交补员模块；`dnieper_view.gd` 给“掷补员表”“掷特殊补员”入口。`dnieper_replacement_cases.gd` 校验双方表值、seed 4 轴心 Eq5 + Flak/Tiger、seed 5 无补员直入重建、seed 8 苏军 Eq3,3,4 + 炮兵；`dnieper_campaign_cases.gd` 主线扩到特殊补员与修订 10。Godot 六参数 **4384/4384**（+30）。重建/合并与换边未接。
- [x] 2026-11-29 剧本 01 补给表与落点：导出 `axisSupplyCities`（Vinnitsa/Uman/Lvov/Odessa 的城市格组），`DnieperSupply` 支持用当前 `units/hexControl` 重算 trace，并抽出 `credit_dump` 共用账/地图投影。新增通用 `campaign_supply_tables.gd`（轴心 1943/44、苏军 1943/44 的 1.7c 表与城市失守降骰）与 01 胶水 `dnieper_supply_phase.gd`：2d6 掷表、城市/集团军 HQ/方面军 HQ/机场/书明入口配额、轴心两城均分、精确净总量、断补债扣减与 `segment:"variable-replacements"`。`dnieper_view.gd` 给“掷补给表”“按配额放置补给”两个真实入口。`dnieper_supply_phase_cases.gd` 校验 seed 4 苏军 20 SP/轴心 5+10 SP、B16.28 56T、B2.35 未开放、Lvov/Odessa 城市格、轴心 60T 精确落格；`dnieper_campaign_cases.gd` 主线扩到掷表/落点/修订 8。Godot 六参数 **4354/4354**（+40）。
- [x] 2026-11-29 剧本 01 常规增援日程：导出器把 `prepareCampaignReinforcements` 的 274 组/672 条真实增援令、653 条逐条绑定、订单算子定义与首回合到达格 oracle 写入 `01-opening-data.json`；原文明确“N SP”的 5 条补给点保留 `sp` 注记。新增通用 `reinforcement_schedule.gd`（当窗/结算/状态）与 `campaign_arrivals.gd`（固定格、方面军 HQ、轴心集团军/集团军群 HQ、机场容量），01 胶水 `dnieper_reinforcement.gd` 接 HQ 分类、可卸载格与机场 trace。`dnieper_campaign.gd`、`local_session.gd`、`dnieper_view.gd` 接“先选令、再点格”的两步放置，关闭日程进入补给段；`dnieper_campaign_cases.gd` 用真实 Sov 193 Rifle Div 落 `B16.28`，`dnieper_reinforcement_cases.gd` 校验 672 令、首回合轴心 4 个 HQ 到达格逐格等于 TS oracle、B14.5 拒绝、到达算子继承印刷强度/AR/机动与装甲符号、4 SP 补给点落 16T、未结算不可关闭。Godot 六参数 **4314/4314**（+37），全仓检查通过，第三冬 TS **689/689**。撤编/转死堆、补给表、补员/重建、突破与移动未接。

- [x] 2026-11-29 剧本 01 飞机整备关闭与增援开局：`dnieper_campaign.gd` 接 `complete-campaign-refit`（仅 `aircraft-refit` 且当前席位，推进到 `reinforcement` 并写 `stage:"opening"`，清 `refittedBases`）与 `complete-campaign-reinforcement-opening`（01 初设可选件已按预设落盘，关闭开局写 `stage:"ordinary"`、`window.segment:"scheduled"`）。`dnieper_view.gd` 在整备给“完成飞机整备（2.2）”、在增援开局给“完成增援开局（1.7）”，常规增援只读。`dnieper_campaign_cases.gd` 扩 seed 2 主线到修订 4，校验错误席位、重复关闭与阶段命令拒绝。Godot 六参数 **4277/4277**（+12），全仓检查通过，第三冬 TS **689/689**。增援日程令、补给、补员/重建、突破与移动未接。

- [x] 2026-11-29 剧本 01 首回合预回合（天气/事件）：新增 `campaign_weather.gd`，逐行对照 TTW 1.4b/1.8 的九段地面表、三分飞行表、freeze/thaw/april-mud 连续计数与冰面/融雪时机；剧本首回合 `dry/normal` 走 prescribed，不耗骰。新增 `dnieper_campaign.gd`，把初设包升为带 `turn/when/cursor/rng/weather/weatherHistory/preTurnRolls` 的战役记录，首光标 `pre-turn/weather`；`submit()` 走 `CommandLog` 修订/回执。`determine-campaign-weather` 推进到 `random-event`，`roll-campaign-event` 按 1.9 掷分类骰（6 无事件并进 `aircraft-refit`，其余掷两位代码并保留 `{table,code}`）。掷骰记录按 TS `preTurnDice` 合并连续同 check。`dnieper_view.gd` 输出 `pre-turn/weather`、`pre-turn/random-event`、`aircraft-refit` 与两个内联按钮，`local_session._run` 的 01 分支改走 `DnieperCampaign.submit`。`dnieper_campaign_cases.gd` 验证 prescribed 天气、10/15、11/15、融雪、四月终局、融雪时机、seed 2 无事件（1 骰）与 seed 3 rare-43（3 骰、合并记录）、过期修订/阶段关闭/重复掷拒绝；旧初设只读断言改为预回合入口。Godot 六参数 **4265/4265**（+34），全仓检查通过，第三冬 TS **689/689**。事件效果、飞机整备、增援、补给、补员、重建、突破与移动未接。

- [x] 2026-11-29 剧本 01 铁路运力与路线检查：新增 `works/third-winter/rules/rail_transport.gd`，按 4.7a-c 算 RE 当量（步行 MA 1–6 折半）、破路 ×2 与全程复线 ×0.5 的相乘倍率；`inspect_route()` 逐格按“铁路边→敌战斗格→控制阻断→敌 ZOC”拒绝，并返回全程复线/破路区事实。新增 `dnieper_rail_transport.gd`，硬编码 TTW_Soviet_OOA 运力（轴心 10；苏军 7/7.5/8/8.5，回合越界 -1），并用 `DnieperRail.edge` 与调用方阻断集合生成路线板。`dnieper_rail_transport_cases.gd` 验证运力逐档、RE 当量、复线/破路倍率、真实宽轨 `D55.5→…→D55.9`、标准轨双向、错轨、无铁路边、敌 ZOC/战斗格/控制阻断与 `A10.26→A10.25→A11.25` 全程复线。Godot 六参数 **4231/4231**（+36），全仓检查通过，第三冬 TS **689/689**。登车/卸货、货载占用、2.4a 城内出城与 2.3b/c HQ 特例未接。

- [x] 2026-11-29 剧本 01 铁路工兵整格换轨：新增 `works/third-winter/rules/dnieper_rail_conversion.gd`，`refusal()` 按 TS 顺序判原始敌 ZOC、战斗面/DG、`converted+1>min(4,MA)` 与“新换轨不可接力”；`is_repair_unit()` 只认 `rail_repair`；`plan()` 进入铁路格改该格全部相邻铁路边，选定连接必须真实存在，同格已全为本方轨距时拒绝，返回新 ledger/changed/gauge 不改输入。`dnieper_rail_conversion_cases.gd` 用真实 `campaign-setup:5`/`campaign-setup:4` 对照资格，验证拒绝矩阵、`D54.5` 同时改 `D53.5|D54.5` 与 `D54.5|D55.5`、轴心反向改回标准轨、坏连接/无铁路格/重复换轨拒绝。Godot 六参数 **4195/4195**（+22），全仓检查通过，第三冬 TS **689/689**。尚未接移动命令、回合计数与端头刷新。

- [x] 2026-11-29 剧本 01 开局补给 trace：新增 `works/third-winter/rules/dnieper_supply.gd`，`facts()` 汇总边缘补给源、初设控制、HQ 投送/Kessel、敌战斗格与未抵消敌 ZOC；`detrainable_hexes()` 只认 Minor/Major City 与书明 Railhead（Village 上的 Railhead 仍可卸载）；`network()` 注入 01 逐边取费、轨距判定、Kherson 铁路轮渡与可卸载格。`terrain_cost.gd` 新增 `campaign_trace_step_cost`（dry/freeze/mud、伏尔加 null、只结算目的格），`SupplyTrace.network` 增加可选的取费/铁路/邻接/卸载钩子，08 不传时行为不变。01 导出器增补 `view.supply` oracle（TS `dnieperGroundMovementBoard.traceSupply` 逐枚结果）；`dnieper_supply_cases.gd` 全量比对 824 枚，轴心 323/334、苏军 238/490，0 差异，并校验 59/21 边缘源、158/52 控制格、27/27 HQ、62 可卸载格与 Kessel 源。Godot 六参数 **4173/4173**（+17），全仓检查通过，第三冬 TS **689/689**。补给阶段掷骰、移动后 transient 重算、换轨/运输与侧栏徽标未接。

- [x] 2026-11-29 剧本 01 铁路轨距与当前 Railhead：新增 `works/third-winter/rules/dnieper_rail.gd`，`edge` 复刻 `campaignRailEdge`（邻接、印刷 `rail`、Kherson 轮渡排除、ledger 覆盖、复线标记），`railheads` 从 ledger 端点与初设 8 个标记遍历连通铁路，按“双轨距 + 至少一侧单边到达”推出当前 15 个端头，与 TS 逐格逐轨一致；初设标记只作起点。`supply_trace.gd` 新增公开 `rail_can_trace`，把 01 的 `standard`/`broad` 归一成 `axis`/`soviet` 再比 side，修复此前 01 铁路 trace 恒 false，08 的 `axis`/`soviet` 原样保留。`dnieper_rail_cases.gd` 校验 1831 条铁路边（1478 单线/353 复线、1545 标准/286 宽轨）、15 个端头、宽轨/标准轨/轮渡/无铁路边判定、08 回归与单边换轨后端头迁移。Godot 六参数 **4156/4156**（+39），全仓检查通过，第三冬 TS **689/689**。换轨/铁路运输/01 补给 facts 仍待接。

- [x] 2026-11-29 剧本 01 初设盘面进入原生地图：01 导出器补 `view.model`（合版图 11815×7590）与 `view.hexLayout`（8680 格实测格心、格距 109.5、缩放 1.1799）；新增 `campaign_layout.gd`（底边半格收进图内并缩小、命中复用锚点）、`dnieper_view.gd`（只读初设投影）与 `01-dnepr-battles/opening.gd`。`scorpion_view.map_stacks` 接受外部格心，补给堆改读 `dump.hex`，初设工事从 `opening.hedgehogs` 实体化；`local_session` 按 `scenarioId` 分派 01 并拒绝未迁移命令，`menu.gd` 的 01 改为 `bridge: "view"` 并设置原生数据/存档环境变量，`native_bridge` 按剧本选存档名。`dnieper_session_cases.gd` 校验 824 枚地面/指挥部、地图内 105 架飞机、18 处工事、59 处机场强度、补给堆与全部叠层坐标在图内，并以 `D59.29` 验证点击命中与拒绝原子性。Godot 六参数 **4117/4117**，全仓检查通过，第三冬 TS **689/689**。01 仍为只读初设盘面，回合与专规未迁移。

- [x] 2026-11-29 剧本 01 原生验收底座（数据层）：新增 `godot-dnieper-opening-data.mjs`，从 TS `prepareDnieperBoard` 导出 `01-opening-data.json`（8680 格、25653 格边、824 枚地面/指挥部算子、105 架飞机、58 个 HQ、18 处初设工事、63 回合），包顶层沿用 08 契约，视图层按 01 裁到 catalog/mapGraph/supplySources/firstTurn/scenario；`scorpion_opening_data.gd` 改为 `read_for(path, scenario_id)`，08 的 `read(path)` 保持原行为。新增 `godot-dnieper-terrain.mjs` 导出三列 × 三机动共 **230877** 条逐边取费（数值取 TS `ttwOrdinaryTerrainCost`）。`terrain_cost.gd` 新增 `campaign_ordinary_step_cost`（只结算目的格与格边，出发格不设门槛；`scorpionStepCost` 的 null 门槛只属 08），并把 `ordinary_terrain_cost` 的格边加成对齐 TS：仅 `blocked` 计 null，其余未列名格边按 0。`dnieper_cases.gd` 校验同指纹、邻接双向对称、初设/工事/机场/补给全在可玩格与三列逐条取费。Godot 六参数 **4094/4094**，全仓检查通过，第三冬 TS **689/689**。伏尔加渡口/冰面取费与 01 会话、投影、回合流程未迁移。

- [x] 2026-11-29 08 工事地图标记：`scorpion_view.map_stacks` 按 `scorpion-map-counters.ts` 遍历 `state.hedgehogs`，用 `Hedgehog 1–4` 印刷面画 `hedgehog:<hex>` 标记，标签保留归属与等级；`08-opening-data` 补四张工事面，`move_menu_cases.gd` 验证 `s15.14` 的轴心 2 级工事可见且带贴图。Godot 六参数 **4071/4071**，全仓检查通过，第三冬 TS **689/689**。

- [x] 2026-11-29 08 空军掷骰重掷窗口：`Reroll.apply`（`reroll.gd`）把 `launch-air-mission`、`respond-interception`、`choose-air-aborts`、`choose-air-combat-unit` 纳入 `OFFER_ACTIONS`，Flak、空战与机场/破路设施表骰统一走 `resolve-reroll`；新增 `08-reroll.json` 的 `air-flak` 与 `air-combat` 场景，验证首窗站点 `flak`/`air-combat`、持有方归属、保留后继续设施骰或损失骰与返航，比较扩展 `pieces / airMission / airHistory / trainbusting / airfieldCapacityChoice`。Godot 六参数 **3950/3950**，全仓检查通过，第三冬 TS **689/689**。

- [x] 2026-11-29 08 原生机场炮击与破路：`Barrage` 新增设施表读取/单骰入口，`AirBarrage` 支持 `air-base` 与 `trainbusting`；机场损伤、驻机逐架损失骰与超容选择、破路标记去重均按 TS 同序结算。侧栏新增机场炮击与破路行；`08-air.json` 扩为 6 接受/8 拒绝，比较新增 `airBases`、`trainbusting` 与设施表结果。Godot 六参数 **3906/3906**，全仓检查通过，第三冬 TS **689/689**。空运/空投、反坦克筛选待接；空军重掷已由下一批接入。

- [x] 2026-11-29 08 空军 review 修复：侧栏起飞 action 改用规则层的 `mission` 键并走真实会话提交；`decision_side` 接 `AirOperations.pending_actor`/炮击 `barrage.defender`/超容归属，拦截与炮击守方可见且可应答；`barrage` 步骤只允许炮击应答，侧栏改为等待/结算行，普通阶段命令不再露出；盒外空军盒可作起飞 origin，也可作转场目的地；机场超容菜单枚举可换选子集；多轰炸机同基地仍给单机贴地射击。`air_cases.gd` 侧栏探针改为真实菜单提交、拦截归属、炮击锁盘、盒外转场、超容换选与贴地射击。Godot 六参数 **3890/3890**，全仓检查通过，第三冬 TS **689/689**。

- [x] 2026-11-29 08 原生空军任务切片：起飞宣告（战斗机扫荡 / 对地空袭 / 贴地射击 / 转场）、拦截应答、空战轮转（弃机、选攻、选守、掷骰）、Flak 与损失筛选、返航、机场超容、空中炮击交还航空层全部由 GDScript 结算并接会话与侧栏菜单。数据包为 16 条 aircraft 导出逐面 `air:{normal,reduced}`；对照夹具 `08-air.json` 4 接受/6 拒绝，含侧栏探针。Godot 六参数 3882/3882，全仓检查通过，第三冬 TS 689/689。空运/空投/机场炮击/破路/反坦克筛选与空军重掷待接，见[空军任务切片](docs/2026-11-29-08原生空军任务.md)。

- [x] 2026-11-29 08 原生正式续档：新增 `native_store.gd` 对照桌面对 `store.mjs` 的信封/原子写入/续档校验，`LocalSession` 加 `save_to`/`resume`，原生桥支持续档启动与逐命令自动存档。校验拒绝剧本/版本/指纹不符、回执错位、骰序不可回放、算子在格号外与待决重掷坏骰序。修复 Godot `JSON.stringify` 默认键排序导致的续档后投影顺序漂移（改 `sort_keys=false`）。Godot 六参数 3851/3851，全仓检查通过，第三冬 TS 689/689。跨窗口锁、版本迁移与存档列表 UI 待接，见[08 原生交接 §70](docs/2026-11-27-08原生会话与开局投影.md#70-正式续档2026-11-29)。

- [x] 2026-11-28 08 可变补给、地面炮击与半步损失骰接入重掷。确认骰面后结算补给和警戒抽签，或写入炮击结果。断补与进格夺取按 TS 直接结算。持有方独享菜单应答，8 场景/28 步差分通过，Godot 3776/3776，全仓检查通过。后续接空军及续档。

- [x] 2026-11-28 08 原生战斗重掷窗口：TTW SR Common Event 41–42，保留原骰、重掷转交持有方、原命令逐骰重放、跨方菜单与待决守卫已接。3 场景/15 步与 TS 会话差分一致，覆盖错方/越序/坏骰序拒绝、原子性、同 ID 回执及菜单提交。Godot 六参数 3669/3669，全仓检查通过，第三冬 TS 689/689。此批只绑定战斗骰；补给/炮击/空军等随机入口及其重掷仍待迁，见[08 原生交接 §68](docs/2026-11-27-08原生会话与开局投影.md#68-战斗重掷待决窗口2026-11-28)。

- [x] 2026-11-28 继续纯 GDScript 迁移，08 新接运输装卸、暂停运输续走和部队储备恢复；卸货来源标记与通用支付账本衔接，保留同阶段禁回装、可立即支用、强制恢复优先与不足额扣除。新增 18 场景/42 步 TS 正常会话差分，验证菜单 apply、拒绝不变、同 ID 重试与过期修订。Godot 六参数 3530/3530；全仓门禁通过，TS 第三冬 689/689。下一批为重掷窗口、空军与正式续档，见[08 原生交接 §67](docs/2026-11-27-08原生会话与开局投影.md#67-运输装卸卸货来源与部队储备恢复2026-11-28)。

- [x] 2026-11-28 01 真实增援/补给装配：按双方原版辅助卡 p.2 接补给、主补员与特殊补员表；当前 HQ/机场、城市控制、轨距/trace 与日期生成落点，接 Army HQ ≤3 SP、每 Front HQ ≥2 SP、地图机场 1T/2T、城市两城均分及单城边缘回退。真实 Sov 193 Rifle Div 到达与双方落位、非法拒绝、撤编扣额、同 ID 重试、动态候选已验收。专项 29/29；全仓 `npm run check` 通过，第三冬 689/689。正式重建成本、19 条待核增援、全量实例绑定及罗马尼亚盒补给仍待接，见[交接第 12 节](docs/archive/2026-11-28-第三冬工程交接.md#12-真实增援补给与补员表接入2026-11-28)。

- [x] 2026-11-28 恢复本机 TypeScript 5.7.3 依赖与完整类型门禁，修复生产板中的算子引用、可空地形/MA/射程、延补队类型导入、可用格接口及整枚移除损失板接口。全仓 `npm run check` 通过，第三冬 **678/678**，Godot 基础向量与 TS 一致。

- [x] 2026-11-28 接手后核对 TTW S01 p.1 的 Soviet Railheads / Wrong Gauge Markers 原页，按书明连续铁路逐边应用德轨，修正 D50.35→B50.1 接缝别名。西南 B50.1—B49.1—B48.0—B47.0 的 3 条边改为标准轨，当前 286 broad/1545 standard；B54.09 东侧和 RVGK-2 的 B43.20 支线仍为宽轨。初始轨距 5/5，铁路/RVGK 专项 13/13。方向线路核到首个岔口，B20.28 单列边界及 B59.29 源数据歧义继续登记。更新后的施工计划见 [2026-11-28 工程交接](docs/archive/2026-11-28-第三冬工程交接.md#11-更新后的执行计划)。

- [x] 2026-11-27，建立剧本 01 全机制验收的数据覆盖门禁。新增 `scenario-01-coverage.test.mjs`，读取真实资料库锁定 774 条初设全部定位、104 架飞机、13 个初始工事、2 个 RVGK 标记、1 个 Kessel、4 个 KG、8 个 Railhead、7 个 Wrong Gauge、6 个 Pontoon、4 个 `front_hq`、3 个 `air_army_hq`、1 个 `luftflotte_hq`、4 个 `fortification`、274 组增援、14 个 VP 来源与 3 个结果档位；19 条待核增援保持显式。该门禁只证明数据面足以承载全机制，不替代 P2 局部实库夹具与 P3 逐机制完成性矩阵；按用户裁定不做整局对打或 63 回合全流程。
- [x] 2026-11-27，剧本 01 首轮机制完成性探针。`scenario-01-mechanism-probes.test.mjs` 用真实 `D35.29` 轴心 Level-1 工事与 `Sov 53 MC Rgt` 跑通 9.14e，用 `Sov 5.Gd Cav Truck` 验证非攻击单位不触发；用真实 `D60.19` 苏军 Supply Point 与 `Ge 302 Ers Bn` 跑通 9.14b 8T 夺取，用非攻击卡车验证不掷骰、dump 保留。该测试是 P2 局部夹具的第一组，不装配整剧本。
- [x] 2026-11-27，剧本 01 完整初设盘面落盘。新增 `dnieper-opening.ts` 的 `prepareDnieperBoard`，装载 774 条固定初设、104 架飞机、59 个机场强度、8 个 Railhead、13 个固定工事＋5 个可选工事、21 个固定 SP＋苏军 5 SP＋轴心 2 SP、12 Truck/14 Wagon、9 个 Alert、1 个罗军要塞、Poltava 要塞、2 个 RVGK 标记，共 914 枚计数器；`dnieper-ground-movement.ts` 接真实地图/地形/机动档与 9.14b/9.14e 进格夺取，并补 4.8a 段末 10 RE 检查。`scenario-01-opening-board.test.mjs` 5/5 通过；可选池已拆成玩家选择，默认一键预设不是历史唯一解。
- [x] 2026-11-27，初设选择层与一键预设。新增 `campaign-opening-choices.ts`，把固定初设与 `setup.pools` 的多格任意初设分开：生成 `CampaignOpeningChoice`（候选、预设、数量、唯一格约束、原文规则），`presetCampaignOpeningChoices` 给一键默认，`resolveCampaignOpeningChoices` 校验玩家自放。`prepareDnieperBoard(data,{placements})` 可只改其中一项，未提交项沿用预设；01 可改 5 工事/苏军 5 SP/轴心 2 SP/12 Truck/14 Wagon/罗军要塞。03 的 `any_front_hq` 已生成 `unit` 选择；02 的 supply/transport 池可解析，但 9 个 fortress 的 `place at fortifications per 4.0` 尚未核准，构建时显式阻塞，不把全部城市格冒充工事格。`scenario-opening-choices.test.mjs` 2/2 通过。
- [x] 2026-11-27，剧本 01 首回合烟测。`scenario-01-first-turn-flow.test.mjs` 在完整初设盘面上跑预回合天气/事件、refit、增援开局/日程/零 token 补给桩/零补员桩、重建、突破、移动 `Sov 31 Rifle Div` `D39.30→D38.29`，再收尾移动段进入补给阶段；只移动 1 枚算子。仍未接 01 真实补给 trace/表、补给阶段、战斗/反应/进击/清理，不能宣称第一回合全流程完成。
- [x] 2026-11-27，9.14c 运输点规则核心在 01 真库上跑通。`scenario-01-transport-capture.test.mjs` 用真实 `Truck Points` `B35.17`（2 点）和 `Wagon Points` `B16.28`（3 点）建组，验证组级取整、默认子集分配、原主选择校验与真实地图位移候选（卡车 10/马车 5 格）；尚未接进格暂停、原主交互窗、余部位移落点和移动阶段立即移动。
- [x] 2026-11-28，01 铁路初始控制与真实装载闭合。`prepareDnieperBoard` 只写聚落（可卸载/VP 城市格）的开局控制，普通铁路格与 Railhead 都不记账；Railhead 是书明苏军铁路端头/轨距变换点，不提供控制，聚落先取格内初设地面单位，空白聚落按双方初设地面单位最近格距判归、平局归轴心；`dnieperGroundMovement` 的 `detrainable` 为 Railhead＋Minor/Major City POI，普通铁路格仅按轨距/敌单位/ZOC 判通行。真实 `D55.5` 的 `campaignRailLoading` 从空列表改为返回真实 `campaign-setup:4/5`，剩余运力 7.5，战斗窗口仍拒绝。真实运输已验收：两枚单位沿宽轨 `D55.5→D56.5→D56.6→D56.7→D55.8→D55.9` 装运并卸载到 Railhead `D55.9`，扣 1.5 运力；普通铁路格 `D56.6` 作终点被 `rail-unloading-unavailable` 拒绝，标准轨 `D54.5` 被 `rail-wrong-gauge` 拒绝。生产 `railTransport` 接 `2.4a` 的 `exitRefusal`：Poltava 城内真实轴心单位城内两格间铁路移动合法，向城外 `B40.6` 返回 `fortress-city-no-exit`。`scenario-01-initial-gauge` 3/3、`scenario-01-rail-capacity` 4/4、`scenario-01-fortress` 2/2；全 third-winter 664/664。

- [x] 2026-11-27，Godot 客户端正式收编进仓库。`games/third-winter/godot/` 保存 `project.godot`、主场景、桥接和启动脚本；`bridge.config.json` 的仓库内路径改为相对路径（`engine_dir`/`tables`/`res://` 桥接），外部资料与 Node 可经 `OCS_NODE`/`OCS_DATA_ROOT`/`OCS_TABLES`/`OCS_SAVE` 覆盖；存档改 `user://`，不再写 E 盘。Godot AI 插件不随仓库分发，运行不依赖它。无头启动验证 `EASTERN Node 已启动`、`bootstrap 3111x1969`。当前桥接仍是 08 瓶中蝎控制器；09 战役桥接待下一项。
- [x] 2026-11-27，Godot 主页面、五模式入口与 01–09 剧本选择菜单落地。主场景改为 `menu.tscn`，新增 `AppState` 自动加载和会话级模式/剧本选择；剧本页按 08 可进入、01/09 夹具就绪、02–07 桥接待接显示，不伪造未接入口。地图侧栏显示“剧本 · 模式”并提供返回主页面。已实际点击验证模式切换、01 详情与 08 进入；进入 08 后地图与侧栏上下文正常，联机/PVE 仍为占位。`AppState` 不持久化，01/09 地图桥接仍待接。交接与纯 Godot 迁移评估见 [`docs/archive/2026-11-27-Godot主页面与纯Godot迁移交接.md`](docs/archive/2026-11-27-Godot主页面与纯Godot迁移交接.md)。
- [x] 2026-11-26，《通规专规补全方案》批次 1–13 规则层全部交付并 push；绑定层起步。规则层：姿态/方面军 HQ/边界/口袋 HQ/轴心 HQ/航空队 HQ（批次 10）、RVGK/STE/KG（批次 11）、胜利/罗马尼亚投降（批次 12）、通规 §12.5 燃料移植进 `packages/series/fuel.ts`（批次 13，复用斯摩棱斯克、可选闸门注入）。绑定层（均经正常命令入口结算＋只读 UI 投影）：战役燃料 `campaign-fuel.ts`（单单位/编队/HQ 法、fuelReady、换段/清理清除、`campaignFuelOptions`）、姿态指定＋`campaignFrontPostureOptions`、RVGK 盒 `campaign-rvgk.ts`（入盒≤20/释放≤5/强制出盒≤3、`campaignRvgkOptions`）、KG 战斗群 `campaign-kg.ts`（创建/解散/成员派生/空标记回池、`campaignKgOptions`）；STE 绑定＋投影批次 8 已有。立绑定层通则：每机制留 `*Options` 只读投影供极简 UI。门禁 480 全绿。待决：释放预备永久摘标记需补朝向数据模型（5.7b，权威注释与代码张力已记录）；姿态战斗钩子注入待边界几何 Q07。剩余绑定：HQ 免费加油 12.5e、KG/RVGK 免费加油钩子、HQ 位移/空运窗、RVGK 标记铁路/最低编成计数/盒内 trace、事件效果、VP 计分入口。

- [x] 2026-11-26，批次 6 子机制：§3.4 弹幕标记计时。新增 `spend-campaign-barrage-marker`（仅苏军空/海军炮击环节＋进攻姿态＋Ready），用后入轨 9 回合（复用 `barrageMarkerRecoveryTurn`），`campaignBarrageMarkerReady` 查询，目标几何经 `barrageMarkerTarget` 注入；合成 3 例；门禁 451 全绿。提交 `3275eb6` 已 push。#23 各机制（突袭返回移动/残部/HQ 恢复消费/守势炮击/弹幕标记/推进 3RE 记账）至此结清；真实进格夺取判定属绑定层与批次 12。

- [x] 2026-11-26，接通反应/进击移动窗与预备释放（通规 6.3a/7.0a/11.0a/5.7b，复用 series 模式合法性层）：计数器增 `released` 表示、`campaignCounterGroundMode` 纳入 exploit/released；`movementOpen` 按阶段路由（移动＝阶段玩家、反应＝非阶段玩家释放预备、进击＝阶段玩家进击/释放预备），`movementUnit` 用实际阶段 MA 倍率＋`canMoveInPhase` 逐单位资格；新增 `release-campaign-reserve` 动作（仅反应/进击）；换段/换阶段清除释放时点事实（`clearCampaignReserveRelease` 接 late-turn/exploitation 完成）；模式切换仍限移动阶段。合成 3 例；门禁 448 全绿。提交 `a9e0b1e` 已 push。#23 余弹幕标记计时（§3.4 绑定）与真实进格夺取判定（绑定层/批次 12）。

- [x] 2026-11-26，复用斯摩棱斯克通规模式合法性层：核实通用表格（CRT/炮击）已经 series 复用同一 v4.3 权威（G15），无需再接；将斯摩棱斯克 `src/engine/rules/modes.ts` 的通规 5.0–5.10 合法性层（模式切换/预备释放/阶段可动性/朝向翻转/状态不变量/ZOC·运输·工程·工事堆叠·战略结束补给派生/数值改写）移植进 `packages/series/src/modes.ts`，作品/剧本中立、专规闸门改注入式（`operationalLimit`），不内置斯摩棱斯克 2.3e/1.5/4.1a；修正已释放预备折回基础面与 MA 倍率。保留旧 API，门禁全绿（series 新增 5 例）。提交 `32c92db` 已 push。反应/进击移动窗接通待下一步（扩展计数器 released/exploit 表示＋阶段路由）。

- [x] 2026-11-26，批次 10 姿态子机制（§3.3c–e）：纠正"守势"术语为 Regrouping 二分；新建 `ttw/front-posture.ts` 规则层（3/9 回合计时、最多 2 进攻、Regrouping 战斗修改与守势炮击规格、弹幕标记仅进攻）；战斗环接入免防御补给＋战斗步 2 后免费守势炮击＋AR 修正＋攻击补给 2SP/回合上限；新增 `set-campaign-front-posture` 动作（增援阶段开始/末窗口）与 `campaignMustLeaveOffensiveFronts` 义务查询。合成 9 项用例（规则层 3＋战斗 3＋动作 3）；门禁 445 全绿。提交 `f7e09b7`/`9d2fb2e`/`44d3367` 已 push。边界/编属/指挥半径与弹幕标记计时待后续。

- [x] 2026-11-26，批次 6 子机制：G15 战斗/炮击表实值导入。核实通规 v4.3 实值表已随库提交（ocs-v43-crt/barrage/facility.json，PDF 抽取脚本产物），新建 `import/campaign-tables.ts` 结构校验导入（不改写表值）；合成 3 项用例对实值全格做 crtLookup→parseCombatResult 可用性遍历、炮击列成本与掷骰码校验、畸形表拒绝；门禁 436 条全绿。提交 `b7dfbc5` 已 push。绑定层经 loadCampaignTables 注入实值随 session 接通。

- [x] 2026-11-26，批次 6 子机制：进格夺取钩子。战斗环增 `resolveEntry`（镜像瓶中蝎 resolveScorpionEntry），推进/突袭进格 afterCombat=true、撤退进格 false，绑定层注入夺取/控制结算；合成 2 项用例以 series capturedAmount 验证调用时机与补给点夺取记账；门禁 433 条全绿。提交 `d841d45` 已 push。真实夺取判定随绑定层与批次 12 控制点接通。

- [x] 2026-11-26，批次 6b 时机合规修正（OCS 20.0a/d）：拆分创建窗口扩为开始移动/战后推进/战后撤退三时机；吸收改为仅段末义务窗，段末/阶段末 completion 先列减损母单位强制吸收义务（series `breakdownAbsorbObligations`），未结清开窗阻塞、结清后清窗推进；段中吸收拒绝。series 增时机常量与义务判定。合成 6 项用例；门禁 431 条全绿。提交 `aaf037a` 已 push。编成重建§13.9 已由 campaign-consolidation 覆盖；撤退/推进拆组已支持。批次 6b 结清。

- [x] 2026-11-26，批次 6 子机制：突袭返回移动续走（OCS 8.1）＋战斗账本边界清空。`move-campaign-ground` 在突袭进格后仅允许参与方以余量 MP 续走（allowance 覆盖为 `overrunMarch.remaining`），走毕扣减余量、记 moved；移动段结束清空返回窗口；`resetCampaignCombatLedgers` 于移动阶段结束/late 段推进/进击结束/清理边界清空 combatTargets/combatAttackers/overrunMarch/volgaAdvance，修正跨阶段跨回合残留。合成 3 项用例覆盖续走扣费/余量不足/非参与方拒绝/段末与回合边界清空；门禁 429 条全绿。提交 `2462d62` 已 push。反应/进击移动窗待本环开放后补齐其返回移动。

- [x] 2026-11-26，批次 6 子机制：§1.4c 跨伏尔加级河战斗侧绑定。战斗环增 `riverCrossing` 钩子与单位 `mobility` 事实；常规/突袭 declare 校验跨河攻击资格（完好/修复桥任何单位，其余仅 Leg 且冻结/炸桥/渡轮；赫尔松仅 Leg）；攻方强度乘渡轮×¼；撤退逐格按伏尔加撤退枚举（赫尔松不可撤）；推进记每河岸每阶段 ≤3RE（`volgaAdvance`，跨阶段重置）。合成 4 项用例覆盖攻击资格/无桥无渡轮/赫尔松/撤退冻结/推进账本与跨阶段重置；门禁 426 条全绿。提交 `321df59` 已 push。

- [x] 2026-11-26，批次 6 子机制：突袭（OCS 8.0/8.1）。`declare-campaign-overrun` 于移动/反应/进击的移动段声明：同格出发、canOverrun、本阶段未移动、余 MP≥3、进格取费≤3、非解冻、无进行中战斗/炮击/march。复用地面战斗环补给/AR/地形/战果序列，掷骰改 overrun 阈值（突袭≥9/≤6）、不授进击标记；目标清空且攻方未撤退⇒全员强制进格（advance 校验全选存活者），`overrunMarch` 记余量 MP 与 enteredHex 供返回移动；目标未清空则结束战斗保留 march。合成 3 项用例覆盖声明/进格/MP/取费/DG/已移动/错段/解冻/无进击标记；门禁 422 条全绿。提交 `f8d3fd4` 已 push。返回移动续走与突袭后拆分窗口待移动环接线。

- [x] 2026-11-26，批次 6 子机制：§2.4d 残部生成与重建闭环。共享损失入口 `applyCampaignCombatLosses` 增可选 `remnant` 钩子：16-4-3 步兵师战斗损失最后一步（非损耗/突围）且池有余、落点合法时自动生成残部营——落点经 `remnantDestinations`（恰 2 格以西、开放 Leg 路径、EZOC 可被友军抵消、堆叠 ≤10），继承被毁师指示物与模式。新建 `campaign-remnants.ts`：轴心增援重建窗口花 1 Pax、残部与 Corps/Army HQ 同格时移除残部并重建一步 16-4-3 于残部格，残部删除即回池。合成 4 项用例覆盖生成/继承/池尽/无落点/非母师/非最后一步/重建/同格/Pax/窗口/死堆校验；门禁 419 条全绿。提交 `d26a9bd` 已 push。

- [x] 2026-11-26，批次 6b 核心：全景拆分与吸收。新建 `match/campaign-breakdown.ts`，复用 series `breakdown.ts` 判定。detach 于普通移动开始前窗口：母单位须多步 other 战斗算子且最后一步留存、未开始移动；拆分算子须属母单位显式池（§1.6e 国籍/例外以池分配编码）、1 步、AR≤母单位、池 copies 上限（null＝不限量）；继承模式/DG/进击/断补/内部补给；堆叠上限 10。absorb 须同格同池、模式与标记一致（series 含拆分 AR≥母单位），回池删除物理实例并记 `breakdownReturns` 供身份复用。合成 4 项用例覆盖拆分/吸收/池上限/错池/最后一步/AR/移动门/模式一致/身份复用；门禁 415 条全绿。提交 `33a30e9` 已 push。编成重建（§13.9）、撤退/推进拆组、残部回池（§2.4d）待接。

- [x] 2026-11-26，批次 6 子机制：被毁 HQ 免费重建/Corps 恢复的增援环消费（TTW §2.3b E/c G/d）。新建 `campaign-hq-recovery.ts`，于轴心增援「重建与整编」窗口消费 `hqRecoveries` 的 free-rebuild 记录：集团军 HQ 落任意集团军 HQ 格、集团军群 HQ 落任意友方大/小城市格、军 HQ 掷骰 1–3 落任意集团军/集团军群 HQ 格、4–6 留死堆不免费重建；落点与满步事实由绑定层注入。被毁时按先手顺序记 `availableTurn`（下一个轴心增援回合），未到期拒绝。以 turn 级分支接 `applyCampaignReinforcementPhase`（先例 `complete-campaign-rebuilds`），不改动增援投影。合成 5 项用例覆盖三类落点、非法格、死堆结果、时序、窗口/错方/原子性；门禁 411 条全绿。提交 `3948edb` 已 push。

- [x] 2026-11-26，批次 6 战斗地基核心：全景炮击环与地面战斗环接通。通规判定提取到 `packages/series/src/combat.ts`（§9.10–9.13 损失分配/结果义务/进击资格/撤退逐格效果、§12.4 防御补给）与 `tables/barrage.ts` 的 `barrageVolleyStrength`（§10.0 齐射强度），瓶中蝎四处改调同一判定。倍率表上移 `ttw/combat-terrain.ts`（`combatStrengthFromFacts` 注入事实），新建 `ttw/combat-special.ts` 专规事实（§1.4c/1.6b–d/2.3c/2.4d/3.3d/3.4/4.3/4.4）。全景新建 `campaign-combat-losses.ts`（共享损失入口：减步/DeadPile、HQ 歼灭 VP＋恢复记录）、`campaign-barrage.ts`（declare/choose-terrain/assign-loss，射击环节、每阶段每格一次、观察员/密度移位、懒掷骰保骰序）、`campaign-combat.ts`（declare→防御补给→双方 AR→守方地形→掷骰→攻/守战果→推进；攻击每存活步 1T 或内部补给、防御整堆 1/2T、§9.11c 领导先吃逐轮均摊、§9.12 撤退路由＋ZOC DG＋第二格 DG、§9.13b 进击标记、堆叠上限 10）。修复观察员查错阵营真 bug。合成炮击 8 项＋地面战斗 8 项用例覆盖成功/拒绝/邻接/原子性；门禁 406 条全绿。提交 `9cb433f`/`d44328a`/`f52fa31`/`b7002ba`/`5584862` 已 push。剩余子机制：突袭独立序列、§1.4c 推进 3RE 记账与渡轮/赫尔松战斗侧接线、§3.3d B 守势炮击插入与姿态 AR（姿态属批次 10）、§3.4 弹幕标记计时、§2.4d 残部生成钩子、HQ 免费重建/Corps 恢复的增援环消费、突然死亡 §5.0b 与终局计分（属批次 12）、G15 战斗/炮击表实值导入（当前以注入接口＋合成表验证）。

- [x] 2026-11-26，规则三层分工与优先级显式化：AGENTS.md 写入「剧本 > 专规 > 通规」叠加覆盖原则，新建[规则三层分工与优先级](docs/2026-11-26-规则三层分工与优先级.md)逐机制审计批次 1–5 覆盖链（通规默认 → 专规例外 → 剧本数据），确认无通规写死作品/剧本例外的反向耦合；补齐批次 5 整备/清理交付记录。批次 1–5 通规均已提取接通，剩余 OCS 通规（战斗/空军/补给/燃料/工事/天气）依赖全景未接子系统，随对应子系统接入再提取。

- [x] 2026-11-26，批次 4 子机制：特殊替换单位类别免费重建（TTW §1.7b）。`apply-campaign-special-replacement` 在重建／整编环按序号消费窗口 `specialReplacements`，经 `CampaignRebuildBoard.specialCategoryOf` 匹配本方死堆算子免费重建（Arty/Assault/Flak/AA/HQ/Pontoon/Tiger），落点沿用 §1.7a，消费后结果移出窗口。合成 6 项用例覆盖免费重建、类别匹配、复合结果消费、苏军 RVGK、非法落点与投影；门禁 370 条全绿。HH 工事/Alert 池/Tiger 留存待工事/池模块；HQ 免费重建（§2.3b–d）与残部生成（§2.4d）待全景战斗子系统（当前全景无战斗/被毁钩子/战役 VP）。[增援接口](docs/2026-11-21-全景增援阶段流程.md#特殊替换免费重建)

- [x] 2026-11-26，通规移植批次 4 核心交付：抽象补员点数重建。`packages/series/src/rebuild.ts` 提取斯摩棱斯克 `5603e52` 的中立重建资格、步数恢复与余额算术；TTW 专规 `src/ttw/campaign/rebuild.ts` 落点数留存（Pax/Ally 跨回合、Air/Eq 当回合失效）、Eq 的 AR 门槛、Ally 仅罗/匈、Air 仅飞机与轴心 HQ／苏军 RVGK 落点。全景命令 `rebuild-campaign-unit` 接通重建／整编环，顶层 `replacementHoldings` 持久账本在环末转存 Pax/Ally 结余。合成 13 项用例覆盖支用、门槛、落点、原地恢复、转存与拒绝；门禁 364 条全绿。重建表成本（G05）与特殊替换/HQ/残部免费重建仍待接。[增援接口](docs/2026-11-21-全景增援阶段流程.md#抽象补员点数重建)

- [x] 2026-11-26，瓶中蝎初设导入把编队标记行（OCS 13.7，资料库称父显示计数器）登记为标题而不生成算子，并校验其格号、阵营和减员字段。新版资料库初设 161 行含 9 枚标记，部署仍为 155 枚地面算子、24 架飞机、101 条到达。实库导入审计和整局回归通过。
- [x] 2026-11-26，全景增援归类接入资料库新增的两个入场渠道，落位仍未实现。利沃夫或其 10 格内西图缘（TTW 4.1，第 58 装甲军，29 条）记为 `lvov-west-edge`。德匈混编一组按条目国籍拆分：匈牙利单位保留 A/B 图 HQ 限制，德军单位走普通集团军或集团军群 HQ（TTW 2.1b、2.5c）。v2 单位库的 `nation` 字段进入运行时单位定义。实库待分类由 56 条降至 19 条，余下为抽象补给和运输点 10 条、标记行 7 条、可变增援 2 条。
- [x] 2026-11-25，共享初设流程已支持按配置逐步摆放、有限实体池内无放回抽取和分座确认。全景开局会话使用同一命令记录接入既有回合入口，连续继承 RNG、修订号、已完成摆放及抽取日志。合成用例验证越序、错方、拒绝后原子性和按方投影。正式剧本指令映射仍需后续接入。[初设接口](docs/2026-12-01-第三冬工程交接.md#初设命令与回合交接)
- [x] 2026-11-25，共享补给网络按单盘面快照复用有向格边费用、相邻索引和搜索范围。索引最终一格邻接与 HQ 投送范围，具象补给查询无需初始化铁路及延补队连通。批量开局补给检查共用网络。合成 8,000 格、1,600 个查询位置的前后比对保持全部返回结果及顺序一致。见[性能复测说明](docs/2026-12-01-第三冬工程交接.md#补给网络性能)。
- [x] 2026-11-25，区分单位池默认数量与剧本指定数量（含显式 0）。新版库保留多份算子类别，08 导入六条拆分数量和残部共享池的默认/剧本数量，09 复用数量行校验。按用户最新口径，拆分单位只用剧本规定的数量上限，未规定时为不限量。其他池有默认上限，缺来源时登记待核。拆分命令和辅助卡均支持不限量库存，仍校验实体身份及资格。
- [x] 2026-11-25，核查斯摩棱斯克 `991419f` 的共享补给搜索策略。前向与反向的有界搜索共用稳定堆，大批通断查询按机动类别建立反向覆盖集，静态小地图成本按地图身份和天气缓存。最终邻接、方向费用、零消耗及全额消耗边通过等价验证。见[代码对照及复测](docs/2026-12-01-第三冬工程交接.md#斯摩棱斯克补给算法对照)。
- [x] 2026-11-25，共享对局基础设施新增单会话请求队列，并接入本地桌面控制器。同版本并发规则提交只产生一次有效结算，下一条请求按最新版本校验；关闭时先结清已排队请求，再释放资源。`packages/match-core` 有独立类型检查及并发用例。
- [x] 2026-11-25，共享骰序复算改为常数时间计算原有算法的内部状态。已验证连续检定、跨越 32 位循环、无效状态及非法候选数量的边界。原算法和已知种子的骰面序列保持一致。`packages/series` 有独立随机模块回归。
- [x] 2026-11-25，桌面阶段名称、射击提示和算子进击状态文案统一为「进击」「清理」，继续使用原英文协议 ID。
- [x] 导入新版瓶中蝎地图数据库和整理版单位库。校验初设引用、飞机部署、固定与可变增援、入场格和边缘补给源。
- [x] 接通玩家回合顺序、天气与飞行条件、先手、胜利分和突然死亡判定。实库回归从部署推进至第 2 回合。
- [x] 接通普通地面移动、单算子燃料、预备堆叠、反应与扩张、追溯补给、断补损耗和部队储备恢复。
- [x] 复用斯摩棱斯克的通规补给义务顺序和正常换边逻辑。用小盘面核验先恢复部队储备、再确认追溯补给、逐堆检查损耗，桌面只投影本次执行方的补给待办。
- [x] 接通正规战斗、突袭、炮兵对地和机场炮击，以及首回合苏军的两枚专属炮击标记。
- [x] 接通移动、战后推进和突袭进格时的补给堆、运输点与机场夺取。按用户裁定，幸存飞机可紧急位移到本方地图外空军盒。
- [x] 接通图上机场及地图外空军盒的飞机整备。用例验证付费、免费整备、激活容量、禁飞天气和 ZOC。
- [x] 接通基地转场与战斗机扫荡。按飞行条件、阶段、航程、苏军航空军分区检查起飞。扫荡进入双边空战并返航，转场进入敌方巡逻区时可被拦截并须检查防空。实库已验证飞机从空军盒起飞，在目标格显示、翻面及回盒。
- [x] 接通对地轰炸、机场轰炸和低空扫射。共用空战、拦截、防空、返航与地面射击结算，按剧本核对地图外起飞的短程修正。首回合实库演练苏军四枚飞机轰炸 `s17.04`，守军混乱，飞机回空军盒。
- [x] 接通运输破坏。设施表成功后放置标记，按敌方移动类别增加格内移动费并校验突袭门槛。实库验证标记在己方整理保留、敌方整理清除。铁路运力费用的通规已通过用例，瓶中蝎双方铁路运力均为零。
- [x] 接通地图外空军盒向图上友方机场的补给空运。补给从空军盒扣减，按加倍运力与机场卸载上限结算。实库第 2 回合已跑通增援入盒、装载、防空受损、卸载和返航。
- [x] 接通图上机场之间的补给空运。支持普通航程、半航程双倍运力、双倍航程留场，以及同阶段卸载补给的再次装运限制。受控实库盘面验证 He.111H 从 `s13.11` 向夺取后的 `s18.07` 运送 1T。
- [x] 接通战斗单位空运与补给混装。核对移动面、运输当量、起飞前和抵达后合计移动额度，运力受损时由所属方选择保留货物。受控实库盘面验证 Ju.52 运送德军 4-4-3 拆分团，并在卸载后继续移动。
- [x] 核对《第三冬》战斗单位空投资格。TTW 2.2d、3.2e 仅允许苏联第 1 近卫空降旅按预先规划空投，实库核验该旅的算子 ID 为 `4301`。
- [x] 接通预先空投计划、延期与取消、落地检定和损失。瓶中蝎实库在第 2 回合检验补给空投、地图显示及返航。空降旅未列入瓶中蝎编制，预先计划和落地使用受控盘面验证。
- [x] 接通编队、司令部与单算子燃料，以及运输点装载、卸载和移动中支用。瓶中蝎实库验证普通卡车从 `s5.16` 运送补给到 `s4.15`，第 5 近卫坦克军编内卡车用车载补给购买编队燃料。装载和燃料标记随盘面更新。
- [x] 接通同型运输点合并、拆分、普通延补队、追溯补给接力及延补队崩溃。轴心 20 MP 卡车延补队在 `s1.07` 的受控盘面验证原版算子翻面。
- [x] 开局战线只为铁路卸货格、补给源和剧本指定补给到达格确定控制，地面单位经过更新这些地点。轨距按格边，普通铁路格由战斗单位占据、控制区和轨距决定能否连通。读旧存档时忽略普通格控制。
- [x] 按用户裁定接通守方整堆具象战斗补给、多来源支付及逐枚使用部队储备。两枚各 1 RE 与单个多军力单位在只有 1T 时分别验证 12.10h 的保留和浪费。
- [x] 按 OCS 9.12f、9.14 接通撤退途中的特殊夺取。瓶中蝎在受控战果下验证部队经过 `s13.11` 自动夺取机场并继续撤退。
- [x] 按 OCS 16.0 和 TTW 1.1b 接通两级工事修筑、拆减、夺取与标记联动。验证夺取降级、易手、移除，以及等级参与战斗。
- [x] 按 TTW 2.4d 与瓶中蝎胜利条件接通 16-4-3 师损失、残部去向、两枚算子库存、胜利分及一步重建。实库用第 57 步兵师验证地图算子和死人堆联动。
- [x] 接通 TTW 通用事件 41–42 重掷算子，覆盖瓶中蝎适用骰组、持有方接力应答、续局和终局得分。实库第 2 回合验证增援补给重掷及桌面预览联动。
- [x] 用实库脚本从部署跑到终局，验证完整八回合、第 8 回合首次解冻提前结算和第 3 回合突然死亡。覆盖双方先手、解冻同步阶段、双方战斗损失和整理后读档标记联动。
- [x] 桌面预览按六角格分显示算子及其状态。回合、天气、飞行条件、胜利分、死人堆、离图空军和苏军炮击轨随局面联动。
- [x] 修正瓶中蝎小地图的格心与奇偶列错位。完整格以原图格心摆放，南北边缘裁切格在实际可见区域内居中缩放。
- [x] Windows 本地热座窗口已可启动，支持新建默认对局、从地图选单位和格子、开局部署、阶段推进、基础地面战斗与重掷应答。操作接入同一规则内核，实库验证自动存档和重开续局。
- [x] Windows 地图按左键选取、落位、选路和右键复杂动作操作。右键菜单按实际命中的算子或目标格生成，动作由第三冬规则引擎验证。阶段及待决应答保留在侧栏。
- [x] 按用户裁定将特殊夺取改为自动结算。实库验证移动经过机场时自动分配车辆与补给、位移飞机、继续移动，以及旧存档里的夺取应答自动恢复。
- [x] 接通普通战果的逐枚步损和地图撤退选路。实库验证行动值单位先扣步、同格参战堆叠逐格撤退，以及撤退途中经过机场自动夺取。
- [x] 新版第三冬算子库与指定的小地图数据库已接入本地窗口。实库验证零格战果可就地结算，并从苏军辅助卡点击实体炮击标记、选择中心格和提交方案。
- [x] 补给阶段可多选算子，查看各枚的抽象补给状态。对能使用同一补给堆或车载补给的待补算子，可一次确认具象补给并查看扣费与余量。
- [x] 地图和飞机整备使用左键逐枚点选，再点已选算子即取消。运输点拆合、货物分配、继续移动和残部营重建已接到右键菜单。
- [x] 用桌面操作入口自动完成固定种子的八回合整局。终局为苏军净胜利分 6 分平局，16 次整理后重开临时存档均恢复同一行动方和盘面。Windows 原生窗口回放 477 次界面操作，最终存档一致。战斗撤退、炮击标记回到恢复格及地图外飞机转场另用实库操作盘面验证。
- [x] 轴心和苏军离图卡、死人堆及回合天气卡接入同一对局状态。同格预备单位共用一枚实体标记，库内数量与地图同步。瓶中蝎 Kessel HQ 可由轴心离图盒入图、移除或战斗损失后按三回合回到可用盒。

## 瓶中蝎完整对局

- [x] 修复运输点拆分时旧序号与已有算子身份冲突导致覆盖的问题；新增身份保留回归用例。
- [x] Kessel 免移动点移动、机场建设与降级、轴心简易跑道建设接入右键菜单。跑道以同一算子身份在地图与轴心离图盒之间流转。用实库控制器验证右键提交、扣账和投影。

- [x] 普通运输点拆合和延补队转换接入可配置库存限制。界面可读取分面额使用数与上限，以及拆合菜单的结构化分配方案。
- [x] 将工程、加油、运输和补给阶段结算移入 [后勤命令模块](src/match/scorpion-logistics-actions.ts)。对局统一入口继续管理全局待决应答、骰序和命令回执。
- [x] 将正规战斗、突袭、守方应答、战果、撤退和推进交给 [地面战斗命令模块](src/match/scorpion-combat-actions.ts)，并检查会话是否接入全部已声明的命令。
- [x] 将空军与射击命令分开交给 [空军模块](src/match/scorpion-air-actions.ts) 和 [射击模块](src/match/scorpion-fire-actions.ts)。本地 UI 从规则层读取应答方和窗口，覆盖机场被轰炸后先返航、再处理驻场飞机超容量的情况。
- [x] 按通规 §9.2 对地面战斗开放唯一的当前应答命令。引擎拒绝越序或错方提交，桌面从同一机制读取应答。
- [x] 战斗单位拆分已接到普通移动开始的会话命令。通过剧本配置确定拆分池及物理库存，校验行动值、资格、最后一步和重复提交。
- [x] 正规战斗推进与撤退可在开始时拆分。阶段结束前由算子所属方结清强制吸收，按应答选择更新盘面和剩余库存。
- [x] 成功突袭后，确有可用拆分选项时由攻方决定。原参战单位全部进格并保留剩余移动点，拆出的独立单位留在出发格。
- [x] 普通移动右键菜单、正规战斗推进及撤退草稿可以提交拆分。桌面按显式配置加载拆分池和盒区，库存实体上图与吸收回盒共用身份。
- [x] 普通移动、正规推进与突袭推进可在桌面草稿中加选多枚或撤销选择。确认时统一校验各母单位步数及共享库存，提交一条命令。
- [ ] 08 拆分池的剧本数量已读入，继续绑定母单位资格、池归属与盒区，启用并验收两张拆分辅助卡。将残部共享池的已解析数量接到实体生命周期。其他需有限库存的池继续取得并绑定经确认的默认数量。
- [ ] 核对各运输点面额的实体副本数量并接入实库。夺取、初设与增援带来的库存变化要随数据核验。铁路转运和改轨随适用剧本接入。
- [ ] 逐项核对初设摆放选择、增援表和可选竞标。

## 桌面与互联网联机

- [x] Godot 迁移基础已通过无头对照。TypeScript 固定向量覆盖 RNG 和命令回执；08 实库对照包含部署、移动、拒绝、续档和跨方切换。原生 GDScript 已用同一指纹数据生成 374 格、155 枚地面算子的修订 0 初设记录，并比对 Alert 抽取和骰序。
- [x] 08 原生部署经 `scorpion_match.gd` 命令入口结算。按 TTW S08 pp.53–56 处理飞机部署、Alert、减员配对及双方确认，按 OCS v4.3 §14.2a 核对机场容量。以实库逐修订比对到修订 31 和苏军首回合飞机整备入口，覆盖错方、地面超堆叠、机场容量、重复确认与骰序。
- [x] 08 开局已接原生会话与按席位投影。`local_session.gd` 处理修订、席位、预演与命令，`scorpion_view.gd` 生成算子清单、合法动作、地图堆叠与选中格；无头测试用 TS 交互序列逐步对照修订 0–30 的地图/侧栏视图（788 项全过）。盒内清单、回合轨、辅助卡尚未投影，地图入口仍走 Node 桥。
- [x] 原生会话已接地图入口。`native_bridge.gd` 与 `engine_bridge.gd` 同信号契约，`bootstrap` 取数据包 `view.model` 并把地图解析成绝对路径；`main-native.tscn` 由配置开关启用，08 开局不再启动 Node。无头 797 项通过，窗口截图核对 3111×1969 地图、43 个盒区与开局算子/动作。
- [x] 开局视图已补盒区清单、回合轨、辅助卡、苏军辅助卡炮击标记、印刷运输面额与拆分库存，逐步对照通过。
- [x] 飞机整备收束已原生结算。`complete-refit` 按 OCS §4.8a 检查 10 RE 堆叠，推进到增援阶段并按剧本固定补给表（苏军第 1 回合 2 SP／`s22.02`）开出增援窗口；原生修订与 `cursor`/`window` 状态和 TS oracle 一致，无头 800 项通过。
- [x] 补给态势层已原生。`supply_position.gd` 复现 `scorpion-supply-position.ts`：§4.5a ZOC 投射（攻方能/战斗面/未断补/非预备）、印刷控制点归属、双方补给源、可卸货设施与 HQ/延补队；地图拓扑（1045 条格边、76 条铁路边轨距）入包。与 TS 态势对照逐字段一致，无头 806 项通过。
- [x] 原生迁移自审：运输面额改为按印刷 `moveProfile` 分桶（此前读盘上 `mobility`/`allowance`，换面或延补队后会错桶），阶段推进改为保留 cursor 附加字段（`simulcast`）。新增两条回归，无头 808 项通过。遗留：拆分回池身份、解冻堆叠豁免、对局阶段视图。
- [x] 格边取费已原生。`scripts/rules/series/ground_terrain.gd` 复现 OCS 6.2 的地形/格边选择，`works/third-winter/rules/terrain_cost.gd` 复现 TTW TEC 三列代价、次要/主要河流格边、路线取费与封冻取小；数据包新增 `view.mapGraph.terrains`（374 格）。`08-terrain.json` 覆盖 1045 条印刷边双向 × 三种机动 × 封冻/解冻共 12540 条 trace 取费，另 6270 条干地单列，逐条与 TS 一致（无头 813 项通过）。图算法（铁路连通、延补队、HQ 投送）仍未迁。
- [x] 补给 trace 图算法已原生。`scripts/rules/series/{trace_targets,trace_path,supply_network}.gd` 复现 OCS 12.3/12.6/12.7：稳定堆有界 Dijkstra、反向覆盖、铁路连通生长（断环不自封源）、延补队接力、5 MP 抽补、HQ 投送（末段格边不耗 MP）、Kessel 自足；`works/third-winter/rules/supply_trace.gd` 装配印刷轨距/卸货点/TTW 取费。顺带修掉两处前置缺陷：HQ 事实补齐 `mobility`/`dropRange` 整块透传、`sources` 保持印刷顺序。`08-trace.json` 覆盖双方 374 格 × 两套机动的选项列表与覆盖集（轴心 236 格、苏军 151 格），差异 0（无头 825 项通过）。
- [ ] 在已实现的 08 原生增援、移动、加油及部分战斗链路上，继续补运输装卸、部队储备恢复、空军任务、重掷与续档，逐步核对完整会话投影。延补队成形/拆回与数据导出仍待接。
- [ ] 在同一 Godot 会话上交付单人 SOLO、双人 PVP、多人 PVP、单人 PVE 和多人 PVE。多人 PVP 验证同阵营权限分工、并发提交与待答重连。
- [ ] 提供 Linux 无头 AI 和可选 LLM 指挥接口。用测试控制器和模型替身验收落子和失败恢复，外部团队负责训练。 [Godot 项目约束](../../docs/Godot项目约束.md)
- [ ] 用原生 Godot 独立导出核对平移缩放、格号命中、叠堆、状态标记、高 DPI、安装和断线续局。
- [ ] 补齐桌面对局操作。按真实命令驱动地图和辅助卡，支持格内分页、算子选择与合法路径、交战双边应答、各辅助卡上的算子位移、翻面和到期移动。用标定结果核对实物印刷格。
- [ ] 将编队、RVGK、补给堆、机场跑道、要塞、KG 和罗马尼亚空军盒接到各自规则与库存。核对对应剧本、盒区标定和可见性。
- [ ] 补齐玩家自行拆分撤退堆叠及编内卡车随撤、苏军辅助卡上的多目标方面军炮击。
- [ ] 建立权威裁判服务与持久化。覆盖邀请与席位、双方可见信息、命令去重、应答中途恢复、骰点一致、重连追赶和存档兼容。
- [ ] 交付 Windows 安装包、同机热座及互联网双人联机。用两台不同网络的电脑演示从安装和入局到完整终局，并在等待对手应答时断线后恢复。

## 资料核查与后续作品

- [x] 建立 A–D 格号及接缝索引，核对剧本 01 初设、增援和胜利资料的输入。见[全景剧本数据装配核对](docs/archive/2026-11-21-全景剧本数据装配核对.md)。
- [x] 建立 A–D 地图相邻格和格边查询，登记同一对格子的源边冲突，以及端点不一致的源接缝组。
- [x] 将 01 号剧本配置为 A–D 全图可用。范围查询支持其他剧本使用明确的格号清单，审计分别报告地图缺格与超出剧本范围的初设。
- [x] 装配 01 号剧本中可解析的初设记录、明确减员和随机抽取指令。减员标记误匹配、来源与引用不一致和 RVGK 记录单独待核。
- [x] 装配全景增援阶段的按回合与阵营查询，区分到达、撤编、转死人堆和待核行。保留源位置和备注。
- [x] 全景表列增援可执行。接通明确实体副本、指定格、常规 HQ、机场、直接转死人堆和指定实体撤编。撤编的部队储备恢复费计入下一批补给待扣账。整期表列义务结清后可关闭该窗口。
- [x] 核对并记录全景增援的通规四环、第三冬专规动作及已明确先后。表列环完成后可用本方补给表掷骰并预扣撤编费用，识别剧本 02 指定日例外。[全景增援阶段流程](docs/2026-11-21-全景增援阶段流程.md)
- [x] 分开全景增援的阶段、环节与步，提供按阵营投影。用已核准的计划落位补给，主／特殊替换各自从会话骰序取新骰并单独记录。
- [x] 移植 OCS §13.9-1 的多军力地面单位整编。合成盘面验证本方「重建／整编」环、同址双面等价、军力上限、RVGK 例外、阵营投影及回执去重。
- [x] 移植 OCS §13.9-2 至 4。编队换装接入全景增援，飞机合并接入玩家阶段的独立命令。合成盘面验证替入算子与死人堆、编内卡车载荷、独立编入、飞机的军力与激活状态，以及双方各自的候选投影。
- [x] 移植 OCS §4.5、§5.7–5.10、§9.12e 的模式修正与按动作 ZOC 判定。接入瓶中蝎移动、战斗、炮击、补给、整备、预备和撤退，以及全景突围对即时 ZOC 的查询。
- [x] 全景普通地面移动已接会话命令与按方投影。合成盘面验证可达格、路线预演、跨接缝、逐单位扣 MP、堆叠掉队、ZOC 停车与抵消、战略模式切换及终点追溯补给。普通移动环在收尾条件结清后进入空／海军射击环。
- [x] 接通伏尔加级河普通移动。按当前河况和桥况判断通行，读取本方普通渡口。每规范格边每阶段双向合计 3 RE，预演和命令共用跨越账。渡口位置随盘面与冰况投影。
- [x] 在全景普通移动的进格步接通 TTW §1.4a 首次炸桥应答。轴心决定，保留后不能再次炸桥。按桥况恢复原路线或用剩余 MP 预演并改道，已跨过的格边和 RE 额度保留。以小盘面验证双方权限、桥标记和命令重试。
- [x] 在全景移动阶段接通浮桥单位的伏尔加级河修桥与普通渡口部署／撤收。用阶段起点与阶段结束校验在位义务，用实际航渡记录限制撤收，以同一份进度和桥况投影施工中、修复及渡口标记。
- [x] 接通 Kherson 铁路渡口的单位及具象补给运输。验证阶段起点、两端原始 ZOC、同一格边的合计限额、到达锁定及铁路追溯补给联通。换方后运输候选从本方阶段起点重建。
- [x] 普通大河、小河的浮桥小径桥已接全景移动。按本方战斗朝向和即时位置生成取费与地图提示，验证 DG、印刷桥优先、离格或翻面失效、原桥离格例外和沼泽双向通行。
- [x] 全景可达格、路线预演与提交逐格更新同一套临时盘面。验证跨越额度不同的路线汇合后仍可分别试走，非法格号在普通移动和炸桥后改道时均返回拒绝。
- [x] 共享包已核验普通铁路的运输当量、路径阻断和运量修正。瓶中蝎已有的运输破坏运量算法使用同一修正。
- [x] 接通图内普通铁路的登车、运输和卸货。合成盘面验证登车前半额 MA、混装、阶段运量扣账、到达锁定、赫尔松已渡货物限制、回执去重及按方预演。
- [x] 铁路运输按本方轨距检查格边，地面移动沿铁路按小径取费并保留桥况和炸桥应答。铁路修理单位可在普通移动环进格改轨、在战斗面搭乘铁路，以及下车续走。端头投影与铁路运输读取同一份格边轨距。
- [x] 全景突围和战略移动的铁路追溯、铁路装卸资格及 TTW §1.2 苏军清理自动改轨读取同一份格边轨距。合成盘面验证清理开始快照、Kessel 例外、20 格临界值、跨清理阶段拓展和延补队的追溯／装运差异。
- [ ] 装配正式剧本运量、初始轨距与端头、苏军铁路网络起点、跨图直线格距、Kessel 补给归属、运输破坏区、控制点和装卸设施。补齐铁路炮兵、特殊 HQ、图外铁路及改道时重新指定改轨格边。将装车项、路径预演、余额和端头标记接到桌面。
- [ ] 将正式全景地形、双面移动属性、浮桥单位资格、燃料支付、追溯补给及收尾检查接到移动盘面。接入空／海军射击命令、浮桥小径桥的全景追溯补给与战斗输入，以及战斗造成的浮桥减员与撤退。后续把进格应答与跨越账接到其他适用阶段及战后推进，并接通进格自动夺取、RVGK 应答、突袭后返回移动和桌面操作。改轨和重建各自检查原始 ZOC。冰况下的铁路追溯口径待核。
- [ ] 装配正式整编所需双面印值、编制、编内卡车容量、飞机机型与数值、满编军力及图外盒类型。接入桌面选取和辅助卡联动。
- [x] 全景会话已从回合前天气、事件掷骰、先手进入飞机整备和增援。按小盘面验证段首、普通增援、段末和移动入口共用同一盘面、版本和骰序。天气触发的提前终局和渡口移除已接入。
- [x] 全景飞机整备接入己方机场、具象补给扣账、原始敌方 ZOC 的抵消、单机场整备次数及激活上限，并接 TTW §1.3 罗马尼亚空军盒免费整备。
- [ ] 接通全景随机事件效果和并行回合。装配正式机场及离图盒，并接罗马尼亚空军任务范围和强制回盒。用第三冬实际专规模块核定并结清增援段首段末义务。
- [ ] 01 地图补给落点规则与双方真实表格已接；继续接正式重建表成本/资格、替换支用、罗马尼亚空军盒补给、全量增援实例绑定。完成未接的表列渠道、同值撤编、各阵营专规块与辅助卡。分项见[全景增援后续 TODO](docs/2026-11-21-全景增援阶段流程.md#后续-todo)。
- [x] 全景命令接通突围资格、成败、死亡堆与到期返场，在合成盘面验收。轴心按 TTW §1.7a 和 §2.1b，苏军按 §3.1b。成败和成功后的返场分别取骰。
- [x] 全景突围已通过现有地图索引和规范化盘面接口实时检查可用格、接缝、敌军占格、ZOC 和抽象补给。直接拖取、HQ 投送、铁路和延补队连通与瓶中蝎共用算法。使用合成地图验证。
- [ ] 装配正式全景地形和跨图直线距离、补给源和轨距、各类 HQ 资格、编队来源选择及首次断补历史。合并的运输算子需拆到逐运输点判定。接入全景回合推进后验证跨回合返场与回合轨联动。

- [x] 08 瓶中蝎接入新版初设、印刷格、结构化减员、空军面与警戒池，区分补给、编队标题和增援算子。使用新版小地图从桌面加载入口验证到苏军首回合移动，3 枚首回合增援和 2 SP 固定补给成功入场。
- [x] 09 装甲防御接入 D 图裁切的格内与格边地形、初设算子、自由摆放候选、警戒抽签指令、离图空军、初设具象补给、固定增援和胜利资料。全程封冻、有限飞行走会话天气入口，省略天气骰。
- [x] 2026-11-25，09 实库绑定通用初设会话。按源数据的轴心／苏军顺序处理 8 次自由摆放、3 次独立警戒抽取和双方确认，保留 21 条明确减员、8 架飞机及初始具象补给，随后进入固定天气。11 枚警戒池实体和 13 条增援的实例各自独立，5 点普通卡车用 3 枚运输算子表示。审计核验到回合开始，未推进全剧本。
- [x] 2026-11-25，09 每回合固定补给及禁用补员骰接入增援阶段。表列到达完成后，补给环领取固定份额并按 HQ 配额分配，再直接进入重建／整编环。轴心第 8 集团军及各军 HQ 各获 4T，苏军五回合分别为 8/8/4/4/3T。双方视图提供固定补给步骤与落点计划，全部过程不增加随机骰记录。实库按各方各回合独立窗口验证，保留初设快照作为输入。
- [x] 2026-11-26，09 第 29 坦克军释放接入对局命令。初设把 7 个军属单位标记为不得移动，不能行军、不能乘火车，也不进入可移动名单。苏军战斗单位实际进入基洛沃格勒（按城市名从地图库解析为 `D16.28`，行军提前停步者只计停步前的路线），或有德军单位进入任一军属单位的 5 格范围，在地面移动、铁路机动落定及移动段结束时各检查一次，成立即全军释放并在本局内不再扣留。5 格范围沿地图库邻接逐格展开，实库上与网格公式逐格比对 178 格无差异，开局最近的德军在 10 格外。
- [x] 2026-11-26，09 胜负计分写成规则函数并核对实库。解放和终局控制各 1 分，轴心装甲或机械化多单位编队的单位每个 1 分，苏军多单位编队的坦克、机械化、摩托化单位每 2 个 1 分，轴心 HQ 每 2 个 1 分并按项目方裁定与专规 2.3b、2.3c 叠加。损失按歼灭事件计数。实库初设可计分算子为轴心装甲编队 22、苏军 26、集团军 HQ 1、军 HQ 3。空军出动回合的数值移入规则常量。
- [x] 2026-11-27，09 终局计分接入清理阶段与歼灭事件。`CampaignTurnState` 增 `controlEvents`、`destroyedUnits`、`scenarioVictory`；控制点记录器按易手写历史（解放后失守仍可计一次性 VP），`applyCampaignCombatLosses` 整算子入死堆时追加歼灭事件（重建后再毁可再计）；`completeCampaignCleanup` 在 `roundEnd` 判终局时调用 `scenarioVictory` 并写入状态；`prepareKirovogradOpening` 接五回合 `roundEnd` 与 `kirovogradScenarioVictory`（解放/终局控制/编队损失/2.3b-c HQ 叠加），并把基洛沃格勒开局归轴心、在移动盘面叠加城市控制记录。合成 4 例＋开局断言；第三冬门禁 579 全绿。
- [x] 2026-11-27，B9a 空军任务通规原子落 `packages/series`：七步序列、4 机上限、天气／阶段／射程／每阶段一次、任务目标类型、拦截、转场、Flak DRM 与击落线；09 飞机计数器写入 `availableThrough`，并由 `campaign-air-availability` 拦截。七步交互与打击结算仍待接。
- [x] 2026-11-27，B9b 接入 09 可用的地图外空袭子集：`campaign-air-strike` 支持 `barrage`／`hip-shoot`，从地图外盒起飞、按 `availableThrough` 限回合、按阶段／天气／Barrage Segment 限制作战，执行 Flak、空袭弹幕、损失分配与回盒；`campaign-match` 分发四个任务动作并在阶段末阻塞未完成任务；09 开局默认提供地图外盒免费整备；新增 `kirovogradAirStrikeBoard` 从实际机谱读取航程／轰炸／空战值，按 09 AA 单位 Combat Mode 的 +1／+2 DRM 取同格最高值。合成 Flak／弹幕／损失／返航、分发集成与 09 板绑定用例全绿。另移植斯摩棱斯克 `airMissionTargetCandidates`，09 板暴露 `targetHexes`，`campaignAirStrikeTargetCandidates` 可按任务类型列出可打击格并排除敌机/敌机场。
- [ ] B9 完整七步仍未接：拦截与空战多轮、`fighter-sweep`、`trainbusting`、空运、空投、基地转移、地图外盒通用返回。当前只覆盖 09 无对抗空袭。
- [x] 2026-11-27，09 铁路运力按 p.62 绑为 0。新增 `kirovogradRailBoard`，经共享 `campaignRailStatus`／`campaign-rail-transport` 返回容量 0，铁路机动无可分配运力；开局 `railTransport` 默认使用该板。
- [x] 2026-11-27，09 边缘补给源写入对局状态。`kirovogradEdgeSupplySources` 从 D 图可玩窗与铁路格边推导：轴心西缘 `D1.26`、苏军东缘 `D31.26`；`CampaignTurnState.edgeSupplySources` 随开局保存。`campaignPhysicalSupply` 把边缘源视为不限量抽取点，支付时不扣库存；`campaignTraceSupply` 将其并入补给源集合。
- [x] 2026-11-27，09 空军板默认随会话装配。`prepareKirovogradOpening` 若已收到 `barrage` 板，就用其 `BarrageTable` 与实际机谱自动构造 `kirovogradAirStrikeBoard`；显式 `airMission` 优先，仍不重复表源。新增开局装配测试。
- [x] 2026-11-27，09 初始轨距按苏联铁路端头标记绑定，并加初设战线侧别检查。`kirovograd-initial-gauge.ts` 读取 setup 中 `Railhead` 标记：以每个苏军端头为界，封住其西侧入边，东侧连通铁路组件全部记为苏式宽轨，其余为德式标准轨；同列南北弯线也属于东侧组件。`kirovograd-initial-front.ts` 用双方初设地面战斗单位的最近格距判定一个格是否在苏军战线一侧（平局归德军），东向追溯只穿过苏军侧格，包围圈内保留本地铁路、遇德军环即停。实库两个端头为 `D25.30`、`D29.24`，78 条铁路边中 22 条宽轨。开局把完整轨距表写入 `railGaugeByEdge`，并把同一份轨距接到 `CampaignRailNetwork`；新增合成端头、战线遮挡、包围与开局装配测试。
- [x] 2026-11-27，09 开局铁路端头只作为开局快照，不再当成固定不动产。`CampaignTurnState.initialRailheadMarkers` 保存 setup 的 `Railhead` 格与阵营（`D25.30`、`D29.24`），只供开局轨距推导；当前端头由 `campaignRailheads` 按 `railGaugeByEdge` 的轨距分界动态计算。参照斯摩棱斯克 `deriveRailheads` 的账本推导：以轨距边图找分界，支线各端出端头，交汇/中段不出、旧端头不残留；铁路工兵进入铁路格按 13.3f-B 做**整格**换轨，一次改该格全部铁路边，避免同一分界两侧各留一个假端头。铁路工兵转换后只改 `railGaugeByEdge`，端头随分界移动。开局 09 推导仍为 `D25.30`、`D29.24`。`markerSetup` 只保留双方预备标记。
- [x] 2026-11-27，09 真实地面移动基础板默认装配。新增 `kirovograd-ground-movement.ts`：用真实地图、地形/格边、`campaignMovementProfiles`、真实 `railNetwork` 和 `kirovogradReleaseRule` 组成 `CampaignGroundMovementBoard`；边缘补给源与铁路卸载点接入 `campaignTraceSupply`，普通地面移动、地形代价、铁路格转换和端头投影可在实盘跑通。HQ throw 补给、9.14b/9.14e 进格夺取已注入；9.14c 运输点、9.14f 机场与堆叠义务尚未注入，不能用本板冒充完整 09 规则。
- [x] 2026-11-27，09 常规 HQ 投送接入真实补给网。通规 12.3b 的判定继续由 `series/supply-network` 承担；新增 `campaign-hq-supply.ts` 只从算子库当前面读取印刷 `dropRange`，把在图、非战略模式、非 Kessel 的 HQ 作为 `headquarters` 事实注入 `kirovogradGroundMovementBoard`。Kessel 仍走 `campaign-kessel-trace` 的 self-contained 源；TTW §2.3b/c 的 Army/Army Group 额度、§3.3b 方面军边界不混入本函数，留给专规闸门。实库 09 得到轴心 4 个、苏军 3 个投送 HQ，双方 37/69 个地面单位开局均在 trace 内；合成 4 例覆盖当前面、战略禁投、Kessel 分流和离图 HQ。
- [x] 2026-11-27，09 进格 9.14b dump 夺取接入移动板。`campaign-movement-board` 增加非交互 `resolveEntry` 钩子，`campaign-ground-march` 在每次进格后调用；新增 `campaign-dump-capture.ts` 只按 series 9.14b 向量表掷骰、扣除原主 dump、把夺取部分加到进入方。9.14c 运输点需要原主选择余部位移，9.14f 机场需要机损窗口，均未用自动猜测混入本钩子。09 实库 09.14b 可在进入敌方 dump 格时结算；无可攻击单位进入时不触发、不掷骰，空 dump 格不消耗 RNG。
- [x] 2026-11-27，9.14e 工事夺取与 9.14b 组合为单一进格入口。`captureCampaignHedgehog` 只在敌方可攻击单位进入时触发：2 级工事降为进入方 1 级，1 级工事移除；友军进入、无可攻击单位、无工事均原样返回。`campaign-entry-capture.ts` 按 9.14b→9.14e 顺序组合，09 地面移动板与会话战斗板共用该入口；09 无印刷工事，当前不改变 09 开局，但通规夺取入口已补齐。3 例合成。
- [x] 2026-11-27，9.14c 通规组级规则下沉 `packages/series`。新增 `transport-capture.ts`：按 MA>10/≤10 分卡车/马车组、组内先合计再按 series 夺取向量表取整（SP/T 同比例）、组内子集优先分配、原主勾选校验（重复/未知算子拒绝，拼不出表值时 `exact=false` 如实报告）、位移候选按 10/5 格且不被敌情/地形过滤。该层只给规则与默认方案；09 的实际运输点算子窗口、原主选择和余部位移落点仍待接，不能用自动位移冒充。
- [x] 2026-11-27，01 铁路工兵换轨接入生产移动板。`dnieperGroundMovement` 的 `railNetwork` 新增 `isRepairUnit`，按真实算子定义 `abilities` 含 `rail_repair` 判定；`campaign-rail-conversion` 的 13.3f-B 整格换轨因此可用。实库 `D55.5` 的 `Sov 4.Ukr Rail Repair`（`campaign-setup:5`/`land:id:2497`）进入标准轨 `D54.5`，`D53.5|D54.5` 与 `D54.5|D55.5` 同时改宽轨；同格普通 `campaign-setup:4` 被 `rail-repair-unit-required` 拒绝。`tests/scenario-01-rail-capacity.test.mjs`。
- [x] 2026-11-28，01 通规 12.3b HQ 投送在真实盘面验收。`D51.15` 的 `Sov 15 AA Div`（`campaign-setup:19`/`land:id:2442`）无直接补给源，只能经 `D50.11` 的 `Sov HQ 44th Army`（`campaign-setup:661`）从 `D55.9` Railhead 投送；`trace` 返回 `kind:'hq'` 且 `canUseDumpVia` 为真。全部 HQ 改战略模式后该格失去 trace；`D55.25` 的真实 `Sov 74 Gd Rifle Div`（`campaign-setup:7`/`land:id:3085`）超出所有源与投送范围；`B16.28` 超出该 HQ 射程。`tests/scenario-01-hq-throw.test.mjs` 2/2。
- [x] 2026-11-28，01 专规 2.3a Kessel HQ 在真实盘面接入生产板。新增 `dnieper-kessel.ts`，`dnieperCampaignBoards` 返回 `kesselPlacement` 与 `kesselBoard`；`B42.6` 的真实 `Ge HQ 1 Pz Kessel`（`campaign-setup:654`/`hq:id:4150`）在轴心增援阶段移除后第 4 回合放回同格，恢复 `self-contained` 补给源；免费移动 1 格到 `B41.6` 合法，并消耗该 HQ 本阶段常规移动。早放、无友军战斗单位、向东、超 4 格、同回合第二次免费移动、战略模式自足源均被拒绝。`tests/scenario-01-kessel.test.mjs` 2/2。
- [x] 2026-11-28，01 专规 2.3b/c 轴心 Army/Army Group HQ 铁路特例接入生产 transport。`dnieperRailBoard` 接受可选 `hqRail`，`dnieperCampaignBoards` 由真实 HQ 定义注入 `campaignHqHooks`。`B14.5`（Village，非可卸载格）的真实 `Ge HQ 8 Army`（`campaign-setup:747`/`hq:id:4149`）可登车并在普通铁路格 `B14.4` 卸车，按 1 RE 计、扣 1 运力；`A42.11` 的真实 `Ge HQ AGS`（`campaign-setup:745`/`hq:id:4322`）到普通铁路格 `A43.12` 被 `rail-unloading-unavailable` 拒绝，仍要求可卸载终点。`tests/scenario-01-hq-rail.test.mjs` 2/2。
- [x] 2026-11-28，01 专规 3.5a RVGK 标记铁路移动接生产板并按统一轨距限制收口。`dnieperRvgkMarkerBoard` 使用 01 真实 railNetwork、可卸载格（城市/Railhead）与邻接 10 格判定；`railRoute` 只走苏军宽轨；用户随后修正 `B43.20` 属北缘苏军宽轨后，真实 `B43.20→B59.9` 23 段铁路移动成功，扣 5 RE 后剩 2；`D60.19→D56.18` 5 段宽轨但终点非可卸载，`D51.21` 在轴心战斗单位 10 格内，非苏军移动阶段均拒绝。`tests/scenario-01-rvgk-marker.test.mjs` 2/2。
- [x] 2026-11-28，按用户澄清收口 01 铁路端头语义：Railhead 不是控制点，而是书明苏军铁路端头/轨距变换位置；开局控制只写 210 个聚落格，Railhead-only 的 `D51.21`/`B32.18`/`B16.28` 不再有控制记录；`D55.5` 仍因是 Village 聚落而保留聚落控制。初始轨距按 B/D 东缘、B 北缘苏军铁路入口向图内追踪到 Railhead，289 broad/1542 standard；`B43.20` 的支线已落宽轨。`scenario-01-initial-gauge` 3/3、全量 676/676。
- [x] 2026-11-28，01 德军标准轨铁路运输验收。真实 `C25.20` Minor City 的 `campaign-setup:423` 沿标准轨一站到 `C26.20`，按 1 RE 扣轴心 10 运力；普通标准轨 `C26.21` 作终点被 `rail-unloading-unavailable` 拒绝。该例与苏军宽轨/端头侧形成对照，`tests/scenario-01-axis-rail.test.mjs` 1/1、全量 674/674。
- [x] 2026-11-28，01 真实 Army HQ「仅铁路」地面闸门验收。`B14.5` 的 `Ge HQ 8 Army`（`campaign-setup:747`/`hq:id:4149`）`railOnly=true`、地面 `moveProfile.ma=0`，不出现在 `campaignGroundMovementOptions` 的 `availableIds`；强行 `move-campaign-ground` 到 `B14.4` 被 `hq-rail-only` 拒绝。`tests/scenario-01-hq-rail-only.test.mjs` 1/1、全量 675/675。
- [x] 2026-11-28，按用户裁定统一铁路轨距限制：所有靠铁路移动或铁路运输的单位/标记只能用本方轨距。`campaign-rail-transport` 已有 `usableGauge=edge.gauge===ttwRailGauge(side)`；补充轴心真实例：`C25.20→C26.20` 标准轨边被改成宽轨后，轴心运输返回 `rail-wrong-gauge`。RVGK 标记 `dnieperRvgkMarkerBoard.railRoute` 同样只走苏军宽轨；用户随后修正 `B43.20` 属北缘苏军宽轨，真实 `B43.20→B59.9` 已成功。`scenario-01-axis-rail` 1/1、`scenario-01-rvgk-marker` 2/2、全量 676/676。
- [x] 2026-11-28，01 专规 2.3b E Army HQ 免费重建接生产落点板。新增 `dnieper-hq-recovery.ts`：army 可放回任一在盘 Axis Army HQ 格，army-group 限受控大/小城市格，corps 限 Army/Army Group HQ 格；`dnieperCampaignBoards` 返回 `hqRecovery`。以真实 `Ge HQ 8 Army`（`campaign-setup:747`/`hq:id:4149`）放入死堆模拟被毁，下一轴心增援重建窗口放回真实 `Ge HQ 6 Army` 格 `D35.13`，满步战斗面并消费记录；非 Army HQ 城市 `B41.6` 与未到回合均拒绝。`tests/scenario-01-hq-recovery.test.mjs` 1/1、全量 676/676。
- [ ] 09 剩余绑定：HQ throw 补给与进格夺取/堆叠等移动义务；资料库中 `Ge GD.PG Div`、`Ge Pz.Lehr Div`、`Ge 18.Art Div` 的编队编码为空，大日耳曼师 8 个算子暂不能按所属编队计分；铁路端头图标和双方预备库存接实际状态与 UI；完整 B9 七步仍不在本子集内。
- [x] 按确认口径，08 的 `s5.16` 和 `s21.04` 分别有 2 点、3 点卡车及 9 SP、10 SP。开局具象补给合计 126T，实库审计分别校验卡车运输点数和补给。
- [ ] 收敛其他地图接缝和河流数据待核。2026-11-25 的实库导入已不报 09 接缝缺失，仍有 135 条临时河边待目视确认，由项目方维护地图源。
- [ ] 继续登记原文表述不清及缺失数据。战役河流连续三个 Dry、Mud 或 Thaw 回合后的解冰生效时点仍待核。其他辅助卡接入时逐张校验标定与状态字段。
- [x] 全景补给会话接通部队储备恢复、编队抽象补给来源选择、具象补给及逐堆断补损耗。反应、战斗、进击按各自行动方和环节校验收束，清理结算标记并换方或进下一回合天气。
- [ ] 装配正式补给资格、军力和行动值，接通反应、战斗、进击各环的实际移动、射击与应答，补齐清理时的编队及 HQ 燃料状态和正式回合末胜负规则。
- [x] 全景已接 TTW §3.6 STE 部署、撤回、普通地面移动中的轴心进格和苏军清理回 Ready。实体同时供抽象补给与盒区投影读取。
- [ ] 绑定 STE 实库算子和辅助卡标定，将其他进格来源接到 STE 自动位移。
- [ ] 瓶中蝎首版验收后扩展第三冬战役。再将 TFB、克里米亚、列宁格勒各自作为 `games/` 下独立作品接入。共享通规、对局协议和桌面基础，逐作核对专规与资料。
