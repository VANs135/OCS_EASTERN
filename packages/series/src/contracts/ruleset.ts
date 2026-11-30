import { SERIES_CONSTANTS, SERIES_TABLES, type ConstantValue, type SeriesConstant, type SeriesTable } from '../constants.ts'

// OCS v4.3 通规规则集：三层覆盖（剧本 > 专规 > 通规）的一次性编译与来源追溯。
// 契约要点：
// 1) 每个生效值都是 {value, layer, rule}；拒绝是 {code, message, layer, rule}。
// 2) 覆盖只认已登记键或显式 add；rule 前缀必须与层一致；剧本不得改通规表。
// 3) 编译即冻结；缺 provide 或版本不符在开局失败，不做运行期兜底。
// GDScript 镜像：games/third-winter/godot/scripts/rules/series/contracts/compiled_ruleset.gd。

export type Layer = 'series' | 'work' | 'scenario'

export interface Sourced<T> {
  readonly value: T
  readonly layer: Layer
  readonly rule: string
}

export interface RuleRefusal {
  readonly code: string
  readonly message: string
  readonly layer: Layer
  readonly rule: string
}

export type VetoJudge = (facts: unknown) => { code: string; message: string } | null

export interface ConstantOverride {
  /** 覆盖既有值；不能与 add 同时出现。 */
  readonly value?: ConstantValue
  /** 新增本层常量；只对未登记键有效。 */
  readonly add?: ConstantValue
  readonly rule: string
}

export interface TableOverride {
  readonly value: unknown
  readonly rule: string
}

export interface JudgeOverride {
  readonly veto: VetoJudge
  readonly rule: string
}

export interface Overlay {
  readonly layer: 'work' | 'scenario'
  /** 作品 id（专用）或剧本 id（如 08-korsun-pocket）。 */
  readonly id: string
  /** 条款前缀，如 `TTW SR`、`TTW S08`。 */
  readonly rulePrefix: string
  /** 拒绝码前缀，如 `ttw:`、`s08:`。 */
  readonly codePrefix: string
  readonly constants?: Readonly<Record<string, ConstantOverride>>
  readonly tables?: Readonly<Record<string, TableOverride>>
  readonly judges?: Readonly<Record<string, JudgeOverride>>
  readonly provides?: Readonly<Record<string, unknown>>
}

export interface RuleSetInput {
  readonly seriesVersion: string
  readonly work?: Overlay | null
  readonly scenario?: Overlay | null
  /** 数据层装载的通规表值；缺省时 table() 返回 null。 */
  readonly seriesTables?: Readonly<Record<string, unknown>>
  readonly requiredProvides?: readonly string[]
}

export interface RuleSetDescription {
  readonly seriesVersion: string
  readonly workId: string | null
  readonly scenarioId: string | null
  readonly constants: Readonly<Record<string, { layer: Layer; rule: string }>>
  readonly tables: Readonly<Record<string, { layer: Layer; rule: string }>>
  readonly judges: Readonly<Record<string, readonly { layer: Layer; rule: string }[]>>
  readonly provides: readonly string[]
}

export interface CompiledRuleSet {
  readonly seriesVersion: string
  constant<T = ConstantValue>(key: string): Sourced<T>
  table<T = unknown>(id: string): Sourced<T>
  veto(hook: string, facts: unknown): RuleRefusal | null
  describe(): RuleSetDescription
}

export const SERIES_VERSION = '4.3'
const SERIES_RULE_PREFIX = 'OCS v4.3'

export class RuleSetError extends Error {
  readonly code: string

  constructor(code: string, message: string) {
    super(message)
    this.code = code
    this.name = 'RuleSetError'
  }
}

function fail(code: string, message: string): never {
  throw new RuleSetError(code, message)
}

interface ResolvedConstant {
  value: ConstantValue
  layer: Layer
  rule: string
  added: boolean
}

interface ResolvedTable {
  value: unknown
  layer: Layer
  rule: string
}

interface JudgeEntry {
  layer: Layer
  rule: string
  codePrefix: string
  veto: VetoJudge
}

const LAYER_ORDER: Readonly<Record<Layer, number>> = { series: 0, work: 1, scenario: 2 }

function overlayRule(overlay: Overlay, rule: unknown, key: string): string {
  if (typeof rule !== 'string' || rule.trim() === '') {
    fail('series:ruleset-rule-missing', `${overlay.layer} 覆盖 ${key} 缺少条款来源`)
  }
  if (!rule.startsWith(overlay.rulePrefix)) {
    fail('series:ruleset-rule-prefix', `${overlay.layer} 覆盖 ${key} 的条款 "${rule}" 不属于 ${overlay.rulePrefix}`)
  }
  if (rule.startsWith(SERIES_RULE_PREFIX)) {
    fail('series:ruleset-rule-prefix', `${overlay.layer} 覆盖 ${key} 不得引用通规条款 ${rule}`)
  }
  return rule
}

function validateOverlay(overlay: Overlay, previous: Layer | null): void {
  if (overlay.layer !== 'work' && overlay.layer !== 'scenario') {
    fail('series:ruleset-layer', `未知覆盖层 ${String(overlay.layer)}`)
  }
  if (typeof overlay.id !== 'string' || overlay.id.trim() === '') {
    fail('series:ruleset-layer', `${overlay.layer} 覆盖缺少 id`)
  }
  if (previous !== null && LAYER_ORDER[overlay.layer] <= LAYER_ORDER[previous]) {
    fail('series:ruleset-layer', `覆盖层顺序必须是 专规 → 剧本，收到 ${previous} → ${overlay.layer}`)
  }
  if (typeof overlay.rulePrefix !== 'string' || overlay.rulePrefix.trim() === ''
    || overlay.rulePrefix.startsWith(SERIES_RULE_PREFIX)) {
    fail('series:ruleset-rule-prefix', `${overlay.layer} 覆盖的条款前缀 "${String(overlay.rulePrefix)}" 非法`)
  }
  const expectedCodePrefix = overlay.layer === 'work'
    ? /^[a-z]{2,8}:$/
    : new RegExp(`^s${overlay.id.slice(0, 2)}:$`)
  if (typeof overlay.codePrefix !== 'string' || !expectedCodePrefix.test(overlay.codePrefix)) {
    fail('series:ruleset-code-prefix', `${overlay.layer} 覆盖 ${overlay.id} 的拒绝码前缀应为 ${overlay.layer === 'work' ? '作品缩写:' : `s${overlay.id.slice(0, 2)}:`}`)
  }
}

export function compileRuleset(input: RuleSetInput): CompiledRuleSet {
  if (input.seriesVersion !== SERIES_VERSION) {
    fail('series:ruleset-version', `通规版本 ${String(input.seriesVersion)} 不受支持，当前仅支持 OCS v${SERIES_VERSION}`)
  }

  const constants = new Map<string, ResolvedConstant>()
  for (const [key, entry] of Object.entries(SERIES_CONSTANTS) as [string, SeriesConstant][]) {
    if (!entry.rule.startsWith(SERIES_RULE_PREFIX)) {
      fail('series:ruleset-rule-prefix', `通规常量 ${key} 的条款 "${entry.rule}" 缺少 ${SERIES_RULE_PREFIX} 前缀`)
    }
    constants.set(key, { value: entry.value, layer: 'series', rule: entry.rule, added: false })
  }

  const tables = new Map<string, ResolvedTable>()
  for (const [id, entry] of Object.entries(SERIES_TABLES) as [string, SeriesTable][]) {
    if (!entry.rule.startsWith(SERIES_RULE_PREFIX)) {
      fail('series:ruleset-rule-prefix', `通规表 ${id} 的条款 "${entry.rule}" 缺少 ${SERIES_RULE_PREFIX} 前缀`)
    }
    tables.set(id, { value: input.seriesTables?.[id] ?? null, layer: 'series', rule: entry.rule })
  }

  const judges = new Map<string, JudgeEntry[]>()
  const provides = new Map<string, { value: unknown; layer: Layer; rule: string }>()
  const overlays = [input.work, input.scenario].filter((overlay): overlay is Overlay => overlay != null)
  let previous: Layer | null = null
  for (const overlay of overlays) {
    validateOverlay(overlay, previous)
    previous = overlay.layer

    for (const [key, override] of Object.entries(overlay.constants ?? {})) {
      const rule = overlayRule(overlay, override.rule, key)
      const current = constants.get(key)
      if (current === undefined) {
        if (override.add === undefined) {
          fail('series:ruleset-unknown-constant', `${overlay.layer} 覆盖 ${key} 未登记且未声明 add`)
        }
        if (override.value !== undefined) {
          fail('series:ruleset-constant-add-forbidden', `${overlay.layer} 覆盖 ${key} 不能同时给 value 与 add`)
        }
        constants.set(key, { value: override.add, layer: overlay.layer, rule, added: true })
        continue
      }
      if (override.add !== undefined) {
        fail('series:ruleset-constant-add-forbidden', `${overlay.layer} 覆盖 ${key} 已存在，不能 add`)
      }
      if (override.value === undefined) {
        fail('series:ruleset-constant-missing', `${overlay.layer} 覆盖 ${key} 缺少 value`)
      }
      const registered = current.added ? undefined : (SERIES_CONSTANTS as Record<string, SeriesConstant>)[key]
      const allowed = registered !== undefined
        ? (registered.overridableAt ?? []).includes(overlay.layer)
        : current.layer === 'work'
      if (!allowed) {
        fail('series:ruleset-override-forbidden', `${overlay.layer} 不得覆盖 ${key}（${current.layer} 已定值）`)
      }
      constants.set(key, { value: override.value, layer: overlay.layer, rule, added: current.added })
    }

    for (const [id, override] of Object.entries(overlay.tables ?? {})) {
      const rule = overlayRule(overlay, override.rule, id)
      const current = tables.get(id)
      if (current === undefined) {
        fail('series:ruleset-table-unknown', `${overlay.layer} 覆盖未登记的表 ${id}`)
      }
      const registered = (SERIES_TABLES as Record<string, SeriesTable | undefined>)[id]
      if (registered === undefined || !(registered.overridableAt ?? []).includes(overlay.layer)) {
        fail('series:ruleset-override-forbidden', `${overlay.layer} 不得覆盖通规表 ${id}`)
      }
      tables.set(id, { value: override.value, layer: overlay.layer, rule })
    }

    for (const [hook, judge] of Object.entries(overlay.judges ?? {})) {
      const rule = overlayRule(overlay, judge.rule, hook)
      const chain = judges.get(hook) ?? []
      if (chain.some((entry) => entry.layer === overlay.layer)) {
        fail('series:ruleset-judge-duplicate', `${overlay.layer} 重复注册否决链 ${hook}`)
      }
      chain.push({ layer: overlay.layer, rule, codePrefix: overlay.codePrefix, veto: judge.veto })
      judges.set(hook, chain)
    }

    for (const [name, value] of Object.entries(overlay.provides ?? {})) {
      provides.set(name, { value, layer: overlay.layer, rule: overlay.rulePrefix })
    }
  }

  for (const name of input.requiredProvides ?? []) {
    if (!provides.has(name)) {
      fail('series:ruleset-missing-provide', `开局缺少必需提供项 ${name}`)
    }
  }

  const workId = input.work?.id ?? null
  const scenarioId = input.scenario?.id ?? null

  function sourcedConstant<T>(key: string): Sourced<T> {
    const entry = constants.get(key)
    if (entry === undefined) fail('series:ruleset-unknown-key', `未登记的通规常量 ${key}`)
    return Object.freeze({ value: entry.value as T, layer: entry.layer, rule: entry.rule })
  }

  const compiled: CompiledRuleSet = {
    seriesVersion: SERIES_VERSION,
    constant: sourcedConstant,
    table<T>(id: string): Sourced<T> {
      const entry = tables.get(id)
      if (entry === undefined) fail('series:ruleset-unknown-key', `未登记的通规表 ${id}`)
      return Object.freeze({ value: entry.value as T, layer: entry.layer, rule: entry.rule })
    },
    veto(hook: string, facts: unknown): RuleRefusal | null {
      for (const judge of judges.get(hook) ?? []) {
        const outcome = judge.veto(facts)
        if (outcome === null) continue
        if (!outcome.code.startsWith(judge.codePrefix)) {
          fail('series:ruleset-code-prefix', `拒绝码 ${outcome.code} 缺少 ${judge.layer} 前缀 ${judge.codePrefix}`)
        }
        return Object.freeze({ code: outcome.code, message: outcome.message, layer: judge.layer, rule: judge.rule })
      }
      return null
    },
    describe(): RuleSetDescription {
      const constantEntries: Record<string, { layer: Layer; rule: string }> = {}
      for (const [key, entry] of constants) constantEntries[key] = { layer: entry.layer, rule: entry.rule }
      const tableEntries: Record<string, { layer: Layer; rule: string }> = {}
      for (const [id, entry] of tables) tableEntries[id] = { layer: entry.layer, rule: entry.rule }
      const judgeEntries: Record<string, { layer: Layer; rule: string }[]> = {}
      for (const [hook, chain] of judges) judgeEntries[hook] = chain.map((entry) => ({ layer: entry.layer, rule: entry.rule }))
      return Object.freeze({
        seriesVersion: SERIES_VERSION,
        workId,
        scenarioId,
        constants: Object.freeze(constantEntries),
        tables: Object.freeze(tableEntries),
        judges: Object.freeze(judgeEntries),
        provides: Object.freeze([...provides.keys()]),
      })
    },
  }
  return Object.freeze(compiled)
}
