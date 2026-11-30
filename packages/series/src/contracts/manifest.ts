import { SERIES_VERSION } from './ruleset.ts'

// 作品包与剧本包的清单结构（work.json / scenario.json）。
// 清单只声明"谁、适用哪版通规、已接哪些规则点、数据指纹、剧本状态"，不承载规则实现。
// 开局按清单校验：版本不符、缺提供项、指纹不符即失败，不静默兜底。
// GDScript 镜像：games/third-winter/godot/scripts/rules/series/contracts/manifest.gd。

export const MANIFEST_SCHEMA_VERSION = 1

export type ScenarioStatus = 'playable' | 'declared'

export interface DataRef {
  readonly version: string
  readonly fingerprint: string
}

export interface ScenarioEntry {
  readonly scenarioId: string
  readonly path: string
  readonly status: ScenarioStatus
}

export interface WorkManifest {
  readonly schemaVersion: number
  readonly workId: string
  readonly name: string
  readonly series: { readonly version: string; readonly implementationVersion: number }
  readonly workRules: { readonly prefix: string; readonly version: string; readonly document: string }
  /** 已接通的通规规则点（与 ruleset 的 RULES 键一致）。 */
  readonly capabilities: readonly string[]
  readonly data: DataRef
  readonly scenarios: readonly ScenarioEntry[]
}

export interface ScenarioManifest {
  readonly schemaVersion: number
  readonly scenarioId: string
  readonly workId: string
  readonly name: string
  readonly status: ScenarioStatus
  readonly seriesVersion: string
  readonly implementationVersion: number
  readonly requiredSeriesRules: readonly string[]
  /** 剧本必须提供的数据块：weather / opening / reinforcements / victory / map / oob。 */
  readonly provides: readonly string[]
  readonly data: DataRef
}

export class ManifestError extends Error {
  readonly code: string

  constructor(code: string, message: string) {
    super(message)
    this.code = code
    this.name = 'ManifestError'
  }
}

function fail(field: string, message: string): never {
  throw new ManifestError(`series:manifest-${field}`, message)
}

function record(value: unknown, field: string): Record<string, unknown> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) fail(field, `${field} 必须是对象`)
  return value as Record<string, unknown>
}

function text(value: unknown, field: string): string {
  if (typeof value !== 'string' || value.trim() === '') fail(field, `${field} 必须是非空字符串`)
  return value
}

function strings(value: unknown, field: string, allowEmpty = false): string[] {
  if (!Array.isArray(value) || (!allowEmpty && value.length === 0)) fail(field, `${field} 必须是非空字符串数组`)
  return value.map((entry, index) => text(entry, `${field}[${index}]`))
}

function dataRef(value: unknown): DataRef {
  const entry = record(value, 'data')
  const fingerprint = text(entry.fingerprint, 'data.fingerprint')
  if (!/^[a-z0-9][a-z0-9._:-]*$/i.test(fingerprint)) fail('data.fingerprint', `数据指纹 ${fingerprint} 含非法字符`)
  return Object.freeze({ version: text(entry.version, 'data.version'), fingerprint })
}

function status(value: unknown): ScenarioStatus {
  if (value !== 'playable' && value !== 'declared') fail('status', `剧本状态必须是 playable 或 declared，收到 ${String(value)}`)
  return value
}

function schemaVersion(value: unknown): number {
  if (value !== MANIFEST_SCHEMA_VERSION) {
    fail('schema-version', `清单 schemaVersion 必须是 ${MANIFEST_SCHEMA_VERSION}，收到 ${String(value)}`)
  }
  return MANIFEST_SCHEMA_VERSION
}

export function validateWorkManifest(value: unknown): WorkManifest {
  const manifest = record(value, 'work')
  schemaVersion(manifest.schemaVersion)
  const workId = text(manifest.workId, 'workId')
  if (!/^[a-z][a-z0-9-]*$/.test(workId)) fail('workId', `workId ${workId} 必须是小写 kebab-case`)
  const series = record(manifest.series, 'series')
  if (series.version !== SERIES_VERSION) fail('series.version', `作品清单必须声明 OCS v${SERIES_VERSION}`)
  if (!Number.isInteger(series.implementationVersion) || (series.implementationVersion as number) < 1) {
    fail('series.implementationVersion', '实现版本必须是正整数')
  }
  const workRules = record(manifest.workRules, 'workRules')
  const capabilities = strings(manifest.capabilities, 'capabilities')
  const scenarios = Array.isArray(manifest.scenarios) ? manifest.scenarios : fail('scenarios', 'scenarios 必须是数组')
  const entries = scenarios.map((entry, index) => {
    const item = record(entry, `scenarios[${index}]`)
    const scenarioId = text(item.scenarioId, `scenarios[${index}].scenarioId`)
    if (!/^\d{2}-[a-z0-9-]+$/.test(scenarioId)) fail('scenarios.id', `剧本 id ${scenarioId} 必须是 两位序号-kebab`)
    const path = text(item.path, `scenarios[${index}].path`)
    if (path !== `scenarios/${scenarioId}/scenario.json`) {
      fail('scenarios.path', `剧本 ${scenarioId} 的清单路径应为 scenarios/${scenarioId}/scenario.json`)
    }
    return Object.freeze({ scenarioId, path, status: status(item.status) })
  })
  const ids = entries.map((entry) => entry.scenarioId)
  if (new Set(ids).size !== ids.length) fail('scenarios.id', '剧本 id 重复')
  return Object.freeze({
    schemaVersion: MANIFEST_SCHEMA_VERSION,
    workId,
    name: text(manifest.name, 'name'),
    series: Object.freeze({ version: SERIES_VERSION, implementationVersion: series.implementationVersion as number }),
    workRules: Object.freeze({
      prefix: text(workRules.prefix, 'workRules.prefix'),
      version: text(workRules.version, 'workRules.version'),
      document: text(workRules.document, 'workRules.document'),
    }),
    capabilities: Object.freeze(capabilities),
    data: dataRef(manifest.data),
    scenarios: Object.freeze(entries),
  })
}

export function validateScenarioManifest(value: unknown, workId: string, knownCapabilities?: readonly string[]): ScenarioManifest {
  const manifest = record(value, 'scenario')
  schemaVersion(manifest.schemaVersion)
  const scenarioId = text(manifest.scenarioId, 'scenarioId')
  if (!/^\d{2}-[a-z0-9-]+$/.test(scenarioId)) fail('scenarioId', `剧本 id ${scenarioId} 必须是 两位序号-kebab`)
  if (manifest.workId !== workId) fail('workId', `剧本 ${scenarioId} 的 workId 与作品清单不一致`)
  if (manifest.seriesVersion !== SERIES_VERSION) fail('seriesVersion', `剧本必须声明 OCS v${SERIES_VERSION}`)
  if (!Number.isInteger(manifest.implementationVersion) || (manifest.implementationVersion as number) < 1) {
    fail('implementationVersion', '实现版本必须是正整数')
  }
  const requiredSeriesRules = strings(manifest.requiredSeriesRules, 'requiredSeriesRules')
  if (knownCapabilities !== undefined) {
    for (const rule of requiredSeriesRules) {
      if (!knownCapabilities.includes(rule)) fail('requiredSeriesRules', `剧本 ${scenarioId} 要求未接通的规则点 ${rule}`)
    }
  }
  const declaredStatus = status(manifest.status)
  if (declaredStatus === 'playable' && requiredSeriesRules.length === 0) {
    fail('requiredSeriesRules', `可玩剧本 ${scenarioId} 必须声明所需通规能力`)
  }
  return Object.freeze({
    schemaVersion: MANIFEST_SCHEMA_VERSION,
    scenarioId,
    workId,
    name: text(manifest.name, 'name'),
    status: declaredStatus,
    seriesVersion: SERIES_VERSION,
    implementationVersion: manifest.implementationVersion as number,
    requiredSeriesRules: Object.freeze(requiredSeriesRules),
    provides: Object.freeze(strings(manifest.provides, 'provides')),
    data: dataRef(manifest.data),
  })
}
