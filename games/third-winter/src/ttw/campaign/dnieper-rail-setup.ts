// TTW S01 p.1, Scenario Book updated 12 August 2021.
// Soviet Railheads 与 Wrong Gauge Markers。格号保留印刷值，由地图装配归一化。
export const dnieperSovietRailheads = [
  'D55.5', 'D55.9', 'D51.21', 'D55.26', 'B46.3', 'B32.18', 'B16.28', 'B16.35',
] as const

// TTW S01 p.1 Soviet Railheads / TTW SR §3.1a；沿用已核准的东缘与北缘入口。
export const dnieperSovietRailEntries = [
  'D62.6', 'D62.19', 'D62.27',
  'B62.16', 'B62.18', 'B62.31',
  'B24.35', 'B37.35', 'B41.35', 'B42.35', 'B55.35',
] as const

// TTW S01 p.1 Wrong Gauge Markers 中 B20.28 单列，没有附方向说明。
// 保留该点为追踪边界，其他标记按下列书明德轨段逐边处理。
export const dnieperWrongGaugePoints = ['B20.28'] as const

// TTW S01 p.1 Wrong Gauge Markers；中间格由当前实库的连续铁路核对。
// 方向描述先沿唯一铁路走到首个岔口，岔口以外由初始铁路网络决定。
export const dnieperGermanRailLines = [
  // “the line between these two hexes”：D57.01 — D56.04。
  ['D57.1', 'D56.1', 'D55.2', 'D55.3', 'D55.4', 'D56.4'],
  // “the line to the southwest”：D50.35 与 B50.1 为同一接缝格。
  ['D50.35', 'B49.1', 'B48.0', 'B47.0', 'D47.33', 'D48.32', 'D48.31',
    'D48.30', 'D48.29', 'D48.28', 'D47.28', 'D47.27', 'D46.26', 'D46.25', 'D45.25'],
  // “the line to the west”：B54.09 — 首个岔口 B42.06。
  ['B54.9', 'B53.10', 'B52.9', 'B51.10', 'B50.9', 'B49.9', 'B48.8',
    'B47.8', 'B46.7', 'B45.7', 'B44.6', 'B43.7', 'B42.6'],
  // “the line between these two hexes”：B20.30 — B18.35。
  ['B20.30', 'B20.31', 'B20.32', 'B20.33', 'B19.34', 'B19.35', 'B18.35'],
] as const

// TTW S01 p.1 Soviet Railheads；端头后未换轨的铁路边。
export const dnieperStandardRailCuts = [
  ['B32.18', 'B32.17'], // south towards B31.13 is not converted
  ['B16.28', 'B16.27'], // 只书明向东
  ['B46.3', 'B45.4'],   // 只书明回 B51.02 的东段
  ['D55.5', 'D54.5'],
  ['D51.21', 'D50.21'],
  ['D55.26', 'D54.25'],
] as const

// TTW S01 p.1 Soviet Railheads；两个端头之间的宽轨线路。
export const dnieperBroadRailLinks = [
  ['D55.5', 'D56.5', 'D56.6', 'D56.7', 'D55.8', 'D55.9'],
] as const
