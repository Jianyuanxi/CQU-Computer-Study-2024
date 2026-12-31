/**
 * 配色（与「方案五 · 多彩玻璃」样张一致）：主色鲜艳蓝 → 蓝紫渐变。
 * 规则：同一界面里同类元素用同一个颜色，颜色只用来区分类型——
 *   起点 绿、目的地 蓝、路上耗时 橙、游玩/停留 紫、打卡照片 粉、删除/冲突 红。
 */
export const INK: string = '#14182B';
export const INK2: string = '#4C5266';
export const INK3: string = '#6B7186';
export const LINE: string = '#E7EAF2';
export const GROUND: string = '#F3F5FA';
export const PANEL: string = '#FFFFFF';

export const BLUE: string = '#2F7BFF';
export const BLUE2: string = '#6A5CFF';
export const BLUE_D: string = '#1F63E0';
export const BLUE_T: string = '#E6EFFF';
export const GREEN: string = '#16B26B';
export const GREEN_D: string = '#0E9A5A';
export const GREEN_T: string = '#E1F7EC';
export const ORANGE: string = '#FF8A1F';
export const ORANGE_D: string = '#E0700A';
export const ORANGE_T: string = '#FFF0E0';
export const PURPLE: string = '#9B5CFF';
export const PURPLE_D: string = '#7D3EF0';
export const PURPLE_T: string = '#F1E8FF';
export const PINK: string = '#FF4D8D';
export const PINK_D: string = '#E0306E';
export const PINK_T: string = '#FFE5EF';
export const RED: string = '#F04438';
export const RED_T: string = '#FFE8E6';
export const GRAY_T: string = '#EEF0F5';
/** 距离类数据（总距离、里程） */
export const CYAN: string = '#0B9BC0';
export const CYAN_T: string = '#DFF5FA';

/** 主按钮、选中态的蓝紫渐变 */
export const GRAD_MAIN: Array<[ResourceColor, number]> = [[BLUE, 0], [BLUE2, 1]];
/** 拍照打卡按钮的粉色渐变 */
export const GRAD_PINK: Array<[ResourceColor, number]> = [['#FF6A88', 0], [PINK, 1]];
/** 攻略页头部卡片 */
export const GRAD_HERO: Array<[ResourceColor, number]> = [[BLUE, 0], [BLUE2, 0.6], ['#B05CFF', 1]];

// 旧名字保留为别名，未重写的页面（相机、行程列表）自动换成新配色
export const PINE: string = BLUE;
export const PINE_D: string = BLUE_D;
export const PINE_T: string = BLUE_T;
export const CINNABAR: string = PINK;
export const CINNABAR_D: string = PINK_D;
export const CINNABAR_T: string = PINK_T;
export const AMBER: string = ORANGE;
export const AMBER_T: string = ORANGE_T;
export const LOCATION_BLUE: string = BLUE;

/** 地图折线用的 ARGB 数值色 */
export const ROUTE_ARGB: number = 0xFF2F7BFF;
export const ROUTE_LIGHT_ARGB: number = 0xCC6A5CFF;
export const WHITE_ARGB: number = 0xFFFFFFFF;
