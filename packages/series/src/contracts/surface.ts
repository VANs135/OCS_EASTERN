// OCS v4.3 通规对外面：能力点、拒绝码与判定链接口的唯一登记处。
// 能力点与 GDScript games/third-winter/godot/scripts/rules/series/ruleset.gd 的 RULES 同键、同来源、同窗口；
// 拒绝码按层登记，作品/剧本只追加本层前缀。判定链沿用 CompiledRuleSet.veto(hook, facts)：
// hook 是开放名（作品可自定义，本模块不做封闭枚举），facts 形状由判定实现与调用方共同约定。
// 本模块不依赖作品、剧本、文件读取或界面。

export interface SeriesCapability {
  /** 通规条款来源，与 Godot RULES[id].source 一致。 */
  readonly source: string
  /** 启用窗口，与 Godot RULES[id].window 一致。 */
  readonly window: string
  /** TypeScript 实现模块，位于 packages/series/src 下，不含扩展名。 */
  readonly module: string
}

export const SERIES_CAPABILITIES = {
  'ground.terrain-cost': {
    source: 'OCS v4.3 §6.1d、§6.2',
    window: '地面移动、追溯补给',
    module: 'ground-terrain',
  },
  'ground.modes': {
    source: 'OCS v4.3 §5.4–§5.10、§9.6',
    window: '地面移动、战斗与反应',
    module: 'modes',
  },
  'ground.stacking': {
    source: 'OCS v4.3 §4.8a',
    window: '移动阶段末、撤退与进击落点',
    module: 'stacking',
  },
  'supply.trace': {
    source: 'OCS v4.3 §12.3、§12.6',
    window: '补给追溯与 HQ 投送',
    module: 'supply-network',
  },
  'supply.attrition': {
    source: 'OCS v4.3 §12.8b–c、Charts p.2',
    window: '补给阶段断补损耗',
    module: 'attrition',
  },
  'naval.ships': {
    source: 'OCS v4.3 §18.1',
    window: '海军移动与堆叠',
    module: 'naval/ships',
  },
  'naval.carriers': {
    source: 'OCS v4.3 §18.2',
    window: '航母整备与炮击限制',
    module: 'naval/carriers',
  },
  'naval.combat': {
    source: 'OCS v4.3 §18.3',
    window: '海军轰炸、反舰与舰船 AA',
    module: 'naval/combat',
  },
  'naval.landing-craft': {
    source: 'OCS v4.3 §18.4',
    window: '登陆艇装载、DUKW 与 LST 港口',
    module: 'naval/landing-craft',
  },
  'naval.amphibious': {
    source: 'OCS v4.3 §18.5',
    window: '两栖登陆与 ALT',
    module: 'naval/amphibious',
  },
  'naval.beach-assault': {
    source: 'OCS v4.3 §18.6',
    window: '滩头突击结算',
    module: 'naval/beach-assault',
  },
  'naval.ports': {
    source: 'OCS v4.3 §19.0a–e',
    window: '港口容量、伤害、修理与补给源',
    module: 'naval/ports',
  },
  'naval.sealift': {
    source: 'OCS v4.3 §19.0f',
    window: '海运容量与两港限制',
    module: 'naval/sealift',
  },
} as const satisfies Record<string, SeriesCapability>

export type SeriesCapabilityId = keyof typeof SERIES_CAPABILITIES

export const SERIES_CAPABILITY_IDS: readonly SeriesCapabilityId[] = Object.freeze(
  Object.keys(SERIES_CAPABILITIES) as SeriesCapabilityId[],
)

export function isSeriesCapability(id: string): id is SeriesCapabilityId {
  return Object.hasOwn(SERIES_CAPABILITIES, id)
}

/** 规则集契约与清单校验的出处；这些不是规则书条款，不套用 § 编号。 */
export const SERIES_CONTRACT_SOURCE = 'OCS v4.3 规则集契约（三层架构设计 §4.6）'

export interface SeriesRuleCode {
  /** 失败条件。 */
  readonly mean: string
  /** 契约出处。 */
  readonly source: string
  readonly layer: 'series'
}

/** contracts/ruleset.ts 编译与判定链的固定拒绝码。 */
export const SERIES_RULESET_CODES = {
  'series:ruleset-version': {
    mean: '通规版本不是 OCS v4.3',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-layer': {
    mean: '覆盖层未知、缺少 id 或专规/剧本顺序颠倒',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-rule-missing': {
    mean: '覆盖项缺少条款来源',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-rule-prefix': {
    mean: '条款前缀与该层不符，或高层引用了通规条款',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-code-prefix': {
    mean: '拒绝码前缀与该层不符',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-unknown-constant': {
    mean: '覆盖了未登记常量且未声明 add',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-constant-add-forbidden': {
    mean: '对已登记常量使用 add，或 add 与 value 同时出现',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-constant-missing': {
    mean: '常量覆盖缺少 value',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-override-forbidden': {
    mean: '覆盖项不在该层的白名单内',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-table-unknown': {
    mean: '覆盖了未登记的通规表',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-judge-duplicate': {
    mean: '同层重复注册同一否决链',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-missing-provide': {
    mean: '开局缺少必需提供项',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
  'series:ruleset-unknown-key': {
    mean: '读取未登记的通规常量或表',
    source: SERIES_CONTRACT_SOURCE,
    layer: 'series',
  },
} as const satisfies Record<string, SeriesRuleCode>

export type SeriesRulesetCode = keyof typeof SERIES_RULESET_CODES

/** contracts/manifest.ts 的拒绝码前缀；后缀是校验失败的字段路径。 */
export const SERIES_MANIFEST_CODE_PREFIX = 'series:manifest-'

export const SERIES_MANIFEST_CODE_MEAN = '清单字段 <field> 校验失败'

export function manifestCode(field: string): string {
  return `${SERIES_MANIFEST_CODE_PREFIX}${field}`
}
