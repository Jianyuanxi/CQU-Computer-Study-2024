/**
 * 根据天气数据生成「一句话结论」和生活建议（纯本地规则）。
 */
import { WeatherData } from '../model/WeatherModels';
import { isWet } from './WeatherCode';

/** 一条生活建议 */
export class LifeTip {
  icon: Resource;
  title: string;
  text: string;

  constructor(icon: Resource, title: string, text: string) {
    this.icon = icon;
    this.title = title;
    this.text = text;
  }
}

/** 未来 2 小时是否有降水 */
export function rainSoon(d: WeatherData): boolean {
  return d.minutely.some((v: number): boolean => v >= 0.1);
}

/** 今天剩余时段最大降水概率 */
function maxPopToday(d: WeatherData): number {
  let m: number = 0;
  for (let i = 0; i < d.hours.length && i < 12; i++) {
    m = Math.max(m, d.hours[i].pop);
  }
  return m;
}

/** 今天是否需要带伞（与 headline 的判断一致） */
export function needUmbrella(d: WeatherData): boolean {
  return isWet(d.current.code) || d.current.precipitation > 0 || rainSoon(d) || maxPopToday(d) >= 50;
}

/** 首页最上方的一句话结论：先回答要不要带伞，再补一条最值得注意的信息 */
export function headline(d: WeatherData): string {
  const c = d.current;
  if (isWet(c.code) || c.precipitation > 0) {
    // 找降水停止的时刻
    let stopIdx: number = -1;
    for (let i = 0; i < d.minutely.length; i++) {
      if (d.minutely[i] < 0.1) {
        stopIdx = i;
        break;
      }
    }
    return stopIdx >= 0 ? `正在下${c.code >= 71 && c.code <= 86 ? '雪' : '雨'}，约 ${stopIdx * 15} 分钟后停，出门带伞。`
      : '降水持续中，未来两小时不会停，出门带伞。';
  }
  if (rainSoon(d)) {
    let startIdx: number = 0;
    while (startIdx < d.minutely.length && d.minutely[startIdx] < 0.1) {
      startIdx++;
    }
    return `约 ${startIdx * 15} 分钟后开始下雨，记得带伞。`;
  }
  const pop: number = maxPopToday(d);
  if (pop >= 50) {
    return `未来两小时无降水，但今天晚些时候降水概率 ${pop}%，建议带伞。`;
  }
  if (d.days.length > 0) {
    const today = d.days[0];
    const diff: number = today.tMax - today.tMin;
    if (today.uvMax >= 6 && c.isDay) {
      return `今天不用带伞。紫外线强，出门注意防晒。`;
    }
    if (diff >= 10) {
      return `今天不用带伞。早晚温差 ${diff}°，注意增减衣物。`;
    }
    if (d.days.length > 1 && Math.abs(d.days[1].tMax - today.tMax) >= 5) {
      const up: boolean = d.days[1].tMax > today.tMax;
      return `今天不用带伞。明天${up ? '升温' : '降温'} ${Math.abs(d.days[1].tMax - today.tMax)}°。`;
    }
  }
  return '未来两小时无降水，今天不用带伞。';
}

/** 生活建议：穿衣、带伞、防晒、运动、洗车 */
export function lifeTips(d: WeatherData): LifeTip[] {
  const t: number = d.current.feelsLike;
  const wet: boolean = isWet(d.current.code) || rainSoon(d) || maxPopToday(d) >= 50;
  const uv: number = d.days.length > 0 ? d.days[0].uvMax : d.current.uv;
  const tomorrowWet: boolean = d.days.length > 1 && d.days[1].pop >= 50;
  const cloth: string = t < 0 ? '羽绒服' : t < 10 ? '大衣、毛衣' : t < 18 ? '夹克、卫衣' : t < 26 ? '长袖衬衫' : '短袖';
  return [
    new LifeTip($r('app.media.ic_shirt'), '穿衣', cloth),
    new LifeTip($r('app.media.ic_umbrella'), '带伞', wet ? '需要带伞' : '无需带伞'),
    new LifeTip($r('app.media.ic_uv'), '防晒', uv >= 6 ? '涂 SPF30+' : uv >= 3 ? '适当防晒' : '无需防晒'),
    new LifeTip($r('app.media.ic_run'), '运动', wet || t < 0 || t > 33 ? '宜室内' : '适宜户外'),
    new LifeTip($r('app.media.ic_car'), '洗车', wet || tomorrowWet ? '不宜' : '适宜')
  ];
}

/** 把时间戳显示成「16:30」 */
export function hhmm(ts: number): string {
  const dt: Date = new Date(ts);
  const h: string = dt.getHours().toString().padStart(2, '0');
  const m: string = dt.getMinutes().toString().padStart(2, '0');
  return `${h}:${m}`;
}
