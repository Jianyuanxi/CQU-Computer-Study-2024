import { Vec3 } from '@kit.ArkGraphics3D';

/**
 * 拆解时一个部件的位移：部件节点名 + 位移向量。
 */
export interface PartOffset {
  node: string;
  offset: Vec3;
}

/**
 * 展品资料：一个对象对应一个 glb 模型。
 */
export interface ModelInfo {
  /** 展品标识 */
  id: string;
  /** 展品名 */
  title: string;
  /** 展品英文名 */
  subtitle: string;
  /** 切换按钮上的短名称与图标 */
  tab: string;
  symbol: Resource;
  /** rawfile 中的模型文件 */
  file: Resource;
  /** 相机注视点，取模型包围盒中心 */
  target: Vec3;
  /** 相机初始距离 */
  distance: number;
  /** 相机初始偏航角、俯仰角（度） */
  homeYaw: number;
  homePitch: number;
  /** 主题色与背景渐变色（中心、过渡、边缘） */
  accent: string;
  backdrop: string[];
  /** 自带动画的说明 */
  motion: string;
  /** 拆解方案与拆解后的视角 [偏航, 俯仰, 距离] */
  parts: PartOffset[];
  explodeView: number[];
  /** 模型统计 */
  triangles: number;
  vertices: number;
  meshes: number;
  materials: number;
  textures: number;
  /** 模型作者与许可 */
  author: string;
  license: string;
}

/** 腕表 */
export const WATCH: ModelInfo = {
  id: 'watch',
  title: '计时腕表',
  subtitle: 'CHRONOGRAPH WATCH',
  tab: '腕表',
  symbol: $r('sys.symbol.watch_fill'),
  file: $rawfile('ChronographWatch.glb'),
  target: { x: 0.1, y: -0.1, z: -1.1 },
  distance: 20.5,
  homeYaw: -14,
  homePitch: -12,
  accent: '#E9B872',
  backdrop: ['#4A3F2F', '#1E1A15', '#0B0A09'],
  motion: '秒针走动',
  parts: [
    { node: 'Bezel Frame', offset: { x: 0, y: 0, z: 2.9 } },
    { node: 'Button Metal', offset: { x: 0, y: 0, z: 3.7 } },
    { node: 'Hands', offset: { x: 0, y: 0, z: 1.3 } },
    { node: 'Watch Face', offset: { x: 0, y: 0, z: 0.2 } },
    { node: 'Button Plastic', offset: { x: 0, y: 0, z: -0.2 } },
    { node: 'Backplate Khronos', offset: { x: 0, y: 0, z: -1.1 } },
    { node: 'Band Plastic', offset: { x: 0, y: 0, z: -1.6 } },
    { node: 'Band Carbon Fiber', offset: { x: 0, y: 0, z: -2.2 } },
    { node: 'Clasp DGG', offset: { x: 0, y: 0, z: -3 } }
  ],
  explodeView: [-52, -16, 36],
  triangles: 100002,
  vertices: 104765,
  meshes: 13,
  materials: 29,
  textures: 8,
  author: 'Darmstadt Graphics Group、Eric Chadwick，原作 graphiccompressor',
  license: 'CC BY 4.0'
};

/** 盆栽 */
export const PLANT: ModelInfo = {
  id: 'plant',
  title: '萤火盆栽',
  subtitle: 'FIREFLY PLANT',
  tab: '盆栽',
  symbol: $r('sys.symbol.leaf_fill'),
  file: $rawfile('PlantScaled.glb'),
  target: { x: 0, y: 0.4, z: 0 },
  distance: 2.85,
  homeYaw: 24,
  homePitch: -14,
  accent: '#9BD77A',
  backdrop: ['#2F4A38', '#141F19', '#080C0A'],
  motion: '萤火虫飞舞',
  parts: [
    { node: 'leaves', offset: { x: 0, y: 0.26, z: 0 } },
    { node: 'dirt', offset: { x: 0, y: 0.1, z: 0 } },
    { node: 'pot', offset: { x: 0, y: -0.2, z: 0 } }
  ],
  explodeView: [24, -10, 4.1],
  triangles: 68409,
  vertices: 50369,
  meshes: 9,
  materials: 3,
  textures: 7,
  author: 'Darmstadt Graphics Group、Eric Chadwick，原作 Rico Cilliers',
  license: 'CC BY 4.0'
};

/** 展品清单 */
export const MODELS: ModelInfo[] = [WATCH, PLANT];
