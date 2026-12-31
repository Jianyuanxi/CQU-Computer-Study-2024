/**
 * 腕表配色：数据取自模型文件里的 KHR_materials_variants 材质表。
 */

/** 一处材质的取值：红、绿、蓝、金属度、粗糙度 */
export type Paint = number[];

export interface WatchSkin {
  name: string;
  accent: string;
  backdrop: string[];
  /** 依次对应 SKIN_TARGETS */
  paints: Paint[];
}

/** 受配色影响的部件：节点名 + 子网格序号 */
export interface SkinTarget {
  node: string;
  subMesh: number;
}

export const SKIN_TARGETS: SkinTarget[] = [
  { node: 'Band Carbon Fiber', subMesh: 0 },
  { node: 'Band Plastic', subMesh: 0 },
  { node: 'Bezel Frame', subMesh: 0 },
  { node: 'Button Metal', subMesh: 0 },
  { node: 'Button Plastic', subMesh: 0 },
  { node: 'Hand Hours', subMesh: 2 },
  { node: 'Hand Minutes', subMesh: 2 }
];

export const SKINS: WatchSkin[] = [
  {
    name: '午夜金',
    accent: '#E9B872',
    backdrop: ['#4A3F2F', '#1E1A15', '#0B0A09'],
    paints: [
      [1, 0.72, 0.315, 1, 0.4], [0.03, 0.03, 0.03, 0, 0.3], [1, 0.72, 0.315, 1, 0.3],
      [0.762, 0.743, 0.787, 1, 0.3], [0.03, 0.03, 0.03, 0, 0.3],
      [1, 0.72, 0.315, 1, 0.3], [1, 0.72, 0.315, 1, 0.3]
    ]
  },
  {
    name: '霜雪白',
    accent: '#DCE6F2',
    backdrop: ['#414B57', '#1B2026', '#0A0B0D'],
    paints: [
      [0.87, 0.87, 0.87, 0, 0.4], [1, 1, 1, 0, 0.3], [1, 1, 1, 0, 0.3],
      [0.762, 0.743, 0.787, 1, 0.3], [0.86, 0, 0, 0, 0.3],
      [0.86, 0, 0, 0, 0.3], [0.86, 0, 0, 0, 0.3]
    ]
  },
  {
    name: '松林绿',
    accent: '#7CCB98',
    backdrop: ['#2B4A3C', '#14211B', '#080C0A'],
    paints: [
      [0.03, 0.03, 0.03, 0, 0.4], [0.03, 0.03, 0.03, 0, 0.3], [0.175, 0.33, 0.2, 0, 0.3],
      [0.2, 0.2, 0.2, 1, 0.3], [0.03, 0.03, 0.03, 0, 0.3],
      [0.175, 0.33, 0.2, 0, 0.3], [0.175, 0.33, 0.2, 0, 0.3]
    ]
  },
  {
    name: '烈焰红',
    accent: '#F27A70',
    backdrop: ['#532A28', '#231414', '#0D0808'],
    paints: [
      [0.45, 0.075, 0.075, 1, 0.4], [0.87, 0.87, 0.87, 0, 0.3], [0.791, 0.074, 0.074, 0, 0.3],
      [0.05, 0.05, 0.05, 1, 0.2], [0.83, 0.83, 0.83, 0, 0.3],
      [0.791, 0.074, 0.074, 0, 0.3], [0.791, 0.074, 0.074, 0, 0.3]
    ]
  }
];
