// 第三冬 TEC/战斗地形使用的中立地形标识。
// 专规只接收这些字面量；导入层负责把扫描资料归一化成同名字面量，专规不反向依赖 import 类型。
export const terrainKinds = ['Open', 'Hills', 'Woods', 'Forest', 'Rough', 'Mountain', 'Swamp',
  'Village', 'Minor City', 'Major City'] as const
export type Terrain = (typeof terrainKinds)[number]
