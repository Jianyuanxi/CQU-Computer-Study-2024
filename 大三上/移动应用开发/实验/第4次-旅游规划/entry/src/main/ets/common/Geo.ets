/**
 * 几何计算：球面距离、出行方式速度、游览顺序优化（最近邻 + 2-opt）。
 */
import { TravelMode } from '../model/TripModels';

const EARTH_R: number = 6371008.8;

/** 两点球面直线距离（米，Haversine 公式） */
export function haversine(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const toRad = (d: number): number => d * Math.PI / 180;
  const dLat: number = toRad(lat2 - lat1);
  const dLng: number = toRad(lng2 - lng1);
  const a: number = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
  return 2 * EARTH_R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/** 各出行方式平均速度（米/分钟），路径规划不可用时估算耗时 */
export function speedOf(mode: TravelMode): number {
  if (mode === TravelMode.BIKE) {
    return 200;   // 12 km/h
  }
  if (mode === TravelMode.DRIVE) {
    return 500;   // 30 km/h，城区
  }
  return 75;      // 4.5 km/h
}

/** 直线距离换算成路面距离的经验系数 */
export const ROAD_FACTOR: number = 1.3;

export function modeName(mode: TravelMode): string {
  if (mode === TravelMode.BIKE) {
    return '骑行';
  }
  if (mode === TravelMode.DRIVE) {
    return '驾车';
  }
  return '步行';
}

/** 坐标点（优化算法只关心经纬度） */
export interface GeoPt {
  lat: number;
  lng: number;
}

/** 路线总长（起点 + 按 order 访问各点，不回起点） */
function pathLength(start: GeoPt, pts: GeoPt[], order: number[]): number {
  let sum: number = 0;
  let prev: GeoPt = start;
  for (const i of order) {
    sum += haversine(prev.lat, prev.lng, pts[i].lat, pts[i].lng);
    prev = pts[i];
  }
  return sum;
}

/**
 * 求较短的游览顺序（开放式旅行商问题）：
 * 1. 最近邻法得到初始解；2. 2-opt 反复翻转子段，直到不再变短。
 * 点数在几十个以内，计算量可忽略。返回新顺序下标。
 */
export function optimizeOrder(start: GeoPt, pts: GeoPt[]): number[] {
  const n: number = pts.length;
  if (n <= 2) {
    return pts.map((_p: GeoPt, i: number) => i);
  }
  // 最近邻
  const used: boolean[] = new Array<boolean>(n).fill(false);
  const order: number[] = [];
  let cur: GeoPt = start;
  for (let k = 0; k < n; k++) {
    let best: number = -1;
    let bestD: number = Number.MAX_VALUE;
    for (let i = 0; i < n; i++) {
      if (!used[i]) {
        const d: number = haversine(cur.lat, cur.lng, pts[i].lat, pts[i].lng);
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
    }
    used[best] = true;
    order.push(best);
    cur = pts[best];
  }
  // 2-opt
  let improved: boolean = true;
  let bestLen: number = pathLength(start, pts, order);
  while (improved) {
    improved = false;
    for (let i = 0; i < n - 1; i++) {
      for (let j = i + 1; j < n; j++) {
        const cand: number[] = order.slice(0, i).concat(order.slice(i, j + 1).reverse(), order.slice(j + 1));
        const len: number = pathLength(start, pts, cand);
        if (len + 1 < bestLen) {
          bestLen = len;
          order.splice(0, n, ...cand);
          improved = true;
        }
      }
    }
  }
  return order;
}

/** 按给定顺序计算总直线长度（米），用于显示「优化后节省多少」 */
export function orderLength(start: GeoPt, pts: GeoPt[], order: number[]): number {
  return pathLength(start, pts, order);
}
