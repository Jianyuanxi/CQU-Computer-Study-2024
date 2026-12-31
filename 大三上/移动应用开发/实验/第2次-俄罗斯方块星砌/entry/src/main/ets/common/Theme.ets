/**
 * 主题常量：星空配色、方块调色板、皮肤枚举。
 */
import { CELL_CORE, CELL_GARBAGE } from '../model/Piece';

/** 方块皮肤 */
export enum Skin {
  NEON = 0,
  PIXEL = 1,
  CANDY = 2
}

export const SKIN_NAMES: string[] = ['霓虹', '像素', '糖果'];

/** 页面背景渐变（深空） */
export const BG_TOP: string = '#070B1F';
export const BG_MID: string = '#141A45';
export const BG_BOTTOM: string = '#2A1650';

/** 强调色 */
export const ACCENT: string = '#7FE7FF';
export const ACCENT_WARM: string = '#FFC86B';
export const TEXT_MAIN: string = '#F2F5FF';
export const TEXT_SUB: string = '#A9B1D6';

/** 7 种星块的颜色，下标即方块类型（0 占位） */
const PIECE_COLORS: string[] = [
  '#000000',
  '#4FD8FF', // I 冰蓝
  '#FFD25A', // O 金
  '#B57BFF', // T 紫
  '#5CF2A6', // S 薄荷
  '#FF6B8A', // Z 珊瑚
  '#5B8CFF', // J 蓝
  '#FF9F43'  // L 橙
];

/** 取格子颜色 */
export function cellColor(v: number): string {
  if (v === CELL_GARBAGE) {
    return '#5A6080';
  }
  if (v === CELL_CORE) {
    return '#FFF3A0';
  }
  return PIECE_COLORS[v] ?? '#FFFFFF';
}

/** 把 #RRGGBB 转成带透明度的 rgba 字符串 */
export function withAlpha(hex: string, alpha: number): string {
  const r: number = parseInt(hex.substring(1, 3), 16);
  const g: number = parseInt(hex.substring(3, 5), 16);
  const b: number = parseInt(hex.substring(5, 7), 16);
  return `rgba(${r},${g},${b},${alpha})`;
}

/** 颜色加亮/变暗，amount 取 -1..1 */
export function shade(hex: string, amount: number): string {
  const r: number = parseInt(hex.substring(1, 3), 16);
  const g: number = parseInt(hex.substring(3, 5), 16);
  const b: number = parseInt(hex.substring(5, 7), 16);
  const f = (c: number): number => {
    const t: number = amount >= 0 ? c + (255 - c) * amount : c * (1 + amount);
    return Math.max(0, Math.min(255, Math.round(t)));
  };
  return `rgb(${f(r)},${f(g)},${f(b)})`;
}
