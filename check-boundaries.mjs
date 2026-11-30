import { existsSync } from 'node:fs'
import { readdir, readFile } from 'node:fs/promises'
import { dirname, join, posix, relative, resolve, sep } from 'node:path'

const root = resolve('.')
const shared = new Set(['@ocs-eastern/series', '@ocs-eastern/match-core'])
const layout = await Promise.all(['games', 'packages'].map(async (area) => ({
  area,
  entries: await readdir(join(root, area), { withFileTypes: true }),
})))
const violations = []
// 三层边界：剧本 > 专规 > 通规。低层不得反向依赖高层，剧本之间互不依赖。
const ttwLayerRestrictions = new Map([
  ['ttw', new Set(['match', 'view'])],
  ['import', new Set(['match', 'view'])],
  ['match', new Set(['view'])],
  ['work', new Set(['match', 'view', 'scenarios', 'import'])],
  ['scenarios', new Set(['match', 'view', 'import', 'ttw'])],
])

function allowedLocalImport(unit, path, specifier) {
  const target = resolve(dirname(path), specifier)
  if (!target.startsWith(unit + sep)) return false
  if (unit !== join(root, 'games', 'third-winter')) return true
  const parts = relative(unit, path).split(sep)
  const targetParts = relative(unit, target).split(sep)
  const [, sourceLayer] = parts
  const [targetArea, targetLayer] = targetParts
  if (targetArea !== 'src') return false
  if (sourceLayer === 'scenarios' && targetLayer === 'scenarios' && parts[2] !== targetParts[2]) return false
  return !ttwLayerRestrictions.get(sourceLayer)?.has(targetLayer)
}

async function inspect(directory, unit, allowedImports) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const path = join(directory, entry.name)
    if (entry.isDirectory()) {
      await inspect(path, unit, allowedImports)
      continue
    }
    if (!entry.name.endsWith('.ts')) continue
    const contents = await readFile(path, 'utf8')
    const imports = contents.matchAll(/\b(?:from\s+|import\s*\(\s*|import\s+)["']([^"']+)["']/g)
    for (const [, specifier] of imports) {
      const isLocal = specifier.startsWith('./') || specifier.startsWith('../')
      const dependency = specifier.split('/').slice(0, 2).join('/')
      const allowed = isLocal
        ? allowedLocalImport(unit, path, specifier)
        : allowedImports.has(dependency)
      if (!allowed) {
        violations.push(`${relative(root, path)} → ${specifier}`)
      }
    }
  }
}

async function inspectGodotSeries(directory) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const path = join(directory, entry.name)
    if (entry.isDirectory()) {
      await inspectGodotSeries(path)
      continue
    }
    if (!entry.name.endsWith('.gd')) continue
    const contents = await readFile(path, 'utf8')
    const resources = contents.matchAll(/\b(?:preload|load)\s*\(\s*["']res:\/\/([^"']+)["']/g)
    for (const [, resource] of resources) {
      const target = posix.normalize(resource)
      if (!target.startsWith('scripts/rules/series/') && !target.startsWith('scripts/core/')) {
        violations.push(`${relative(root, path)} → res://${resource}`)
      }
    }
  }
}

// 专规（works/<work>/rules）与剧本（works/<work>/scenarios/<id>）的依赖方向：
// 只许 series、core、data 与本作品；专规不得依赖剧本，剧本之间互不依赖。
async function inspectGodotLayer(directory, relWork, relScenario) {
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const path = join(directory, entry.name)
    if (entry.isDirectory()) {
      await inspectGodotLayer(path, relWork, relScenario)
      continue
    }
    if (!entry.name.endsWith('.gd')) continue
    const contents = await readFile(path, 'utf8')
    const resources = contents.matchAll(/\b(?:preload|load)\s*\(\s*["']res:\/\/([^"']+)["']/g)
    for (const [, resource] of resources) {
      const target = posix.normalize(resource)
      const where = `${relative(root, path)} → res://${resource}`
      if (target.startsWith('works/')) {
        if (!target.startsWith(`${relWork}/`)) {
          violations.push(`${where}（跨作品）`)
          continue
        }
        const scenariosPrefix = `${relWork}/scenarios/`
        if (target.startsWith(scenariosPrefix)) {
          if (relScenario === null) violations.push(`${where}（专规依赖剧本）`)
          else if (!target.startsWith(`${scenariosPrefix}${relScenario}/`)) violations.push(`${where}（跨剧本）`)
        }
        continue
      }
      if (!target.startsWith('scripts/rules/series/') && !target.startsWith('scripts/core/')
        && !target.startsWith('scripts/data/')) {
        violations.push(`${where}（越层依赖）`)
      }
    }
  }
}

async function inspectGodotWorkLayers() {
  const worksRoot = join(root, 'games', 'third-winter', 'godot', 'works')
  for (const work of await readdir(worksRoot, { withFileTypes: true })) {
    if (!work.isDirectory()) continue
    const relWork = `works/${work.name}`
    const rulesDir = join(worksRoot, work.name, 'rules')
    if (existsSync(rulesDir)) await inspectGodotLayer(rulesDir, relWork, null)
    const scenariosDir = join(worksRoot, work.name, 'scenarios')
    if (!existsSync(scenariosDir)) continue
    for (const scenario of await readdir(scenariosDir, { withFileTypes: true })) {
      if (scenario.isDirectory()) await inspectGodotLayer(join(scenariosDir, scenario.name), relWork, scenario.name)
    }
  }
}

for (const { area, entries } of layout) {
  for (const entry of entries) {
    if (!entry.isDirectory()) continue
    const unit = join(root, area, entry.name)
    const allowed = area === 'games' ? shared : new Set()
    await inspect(join(unit, 'src'), unit, allowed)
  }
}
await inspectGodotSeries(join(root, 'games', 'third-winter', 'godot', 'scripts', 'rules', 'series'))
await inspectGodotWorkLayers()
if (violations.length) throw new Error(`Disallowed imports:\n${violations.join('\n')}`)
console.log('Source boundaries passed.')
