/**
 * 时间与距离格式化工具。时间统一为「当天分钟数」。
 */

/** 分钟数 → "08:05"；超过 24 小时显示 "次日 01:10" */
export function hm(minutes: number): string {
  const m: number = Math.round(minutes);
  const day: number = Math.floor(m / 1440);
  const inDay: number = ((m % 1440) + 1440) % 1440;
  const h: number = Math.floor(inDay / 60);
  const mm: number = inDay % 60;
  const text: string = `${h < 10 ? '0' : ''}${h}:${mm < 10 ? '0' : ''}${mm}`;
  return day > 0 ? `次日 ${text}` : text;
}

/** 时长 → "1小时42分" / "35分" */
export function duration(minutes: number): string {
  const m: number = Math.max(0, Math.round(minutes));
  const h: number = Math.floor(m / 60);
  const mm: number = m % 60;
  if (h === 0) {
    return `${mm}分`;
  }
  return mm === 0 ? `${h}小时` : `${h}小时${mm}分`;
}

/** 紧凑时长 → "1时42分"，用于统计卡片 */
export function durationShort(minutes: number): string {
  const m: number = Math.max(0, Math.round(minutes));
  const h: number = Math.floor(m / 60);
  const mm: number = m % 60;
  return h === 0 ? `${mm}分` : `${h}时${mm}分`;
}

/** 米 → "850 m" / "2.1 km" */
export function distanceText(meters: number): string {
  if (meters < 1000) {
    return `${Math.round(meters)} m`;
  }
  return `${(meters / 1000).toFixed(1)} km`;
}

/** 当前时刻对应的分钟数，向后取整到 5 分钟 */
export function nowRounded(): number {
  const d: Date = new Date();
  const m: number = d.getHours() * 60 + d.getMinutes();
  return Math.ceil(m / 5) * 5;
}

/** 毫秒时间戳 → "11-28 09:03" */
export function stamp(ms: number): string {
  const d: Date = new Date(ms);
  const p = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
  return `${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`;
}
