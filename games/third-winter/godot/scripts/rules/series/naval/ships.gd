extends RefCounted

## OCS v4.3 §18.1 通用海军：补给、堆叠、地形、移动阶段、速度与 DG 清理。
## 只接收规范化事实；全海域格／沿海格的定义由地图数据注入（留白 sea-hex-definitions）。
## 状态写入（apply*）留在 match／作品层，本模块只给判定与计算。
## TypeScript 对照：packages/series/src/naval/ships.ts。
