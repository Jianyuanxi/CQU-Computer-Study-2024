/**
 * 听歌统计：按天记录总时长、每首歌的收听时长和播放次数，存 files/stats.json。
 * 周、月由天汇总（周一为一周起点）。一首歌本次连续听满 30 秒（短歌听满一半）算播放 1 次。
 * 界面观察 ver：时长每累计约 5 秒 ver+1，统计面板随之刷新，不会每帧重建界面。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** 一天的收听记录：总时长、每首歌的时长/次数、24 小时分布（均为毫秒或次数） */
export class DayRec {
  ms: number = 0;
  songMs: Record<string, number> = {};
  plays: Record<string, number> = {};
  hours: number[] = [];   // 24 个时段各听了多少毫秒（旧数据没有这一项）
}

/** 听歌时段的称号：按 24 小时分布里占比最大的时段给 */
export function hourTitle(h: number[]): string {
  let sum: number = 0;
  // 把 24 小时归并成四段累加，哪段最多就给对应称号
  const part: number[] = [0, 0, 0, 0];   // 深夜 0-5、早晨 5-11、午后 11-18、晚上 18-24
  for (let i = 0; i < 24; i++) {
    const v: number = h[i] ?? 0;
    sum += v;
    // 分界：0-5 点深夜、5-11 点早晨、11-18 点午后、其余晚上
    part[i < 5 ? 0 : (i < 11 ? 1 : (i < 18 ? 2 : 3))] += v;
  }
  // 总共听不到 1 分钟，数据太少不给称号
  if (sum < 60000) {
    return '';
  }
  const names: string[] = ['深夜电台', '早起听歌鸟', '午后漫游者', '夜晚收藏家'];
  let best: number = 0;
  for (let i = 1; i < 4; i++) {
    if (part[i] > part[best]) {
      best = i;
    }
  }
  return names[best];
}

/** 柱状图的一根柱子 = 一个时间段（某天 / 某周 / 某月） */
export class Period {
  label: string = '';     // 柱子下方的短标签
  title: string = '';     // 选中时的标题，如「12月10日」「本周」
  keys: string[] = [];    // 包含的日期键
}

/** 排行榜一项：歌曲 id、该时间段内累计时长和播放次数 */
export class RankItem {
  id: string = '';
  ms: number = 0;
  plays: number = 0;
}

/** 统计粒度：按天 / 按周 / 按月 */
export enum PeriodKind { DAY = 0, WEEK = 1, MONTH = 2 }

const WEEK_NAMES: string[] = ['日', '一', '二', '三', '四', '五', '六'];

/** 日期转 yyyy-MM-dd 键（补零后字符串排序等于日期排序） */
export function dayKey(d: Date): string {
  const m: number = d.getMonth() + 1, day: number = d.getDate();
  return `${d.getFullYear()}-${m < 10 ? '0' : ''}${m}-${day < 10 ? '0' : ''}${day}`;
}

/** 时长显示：不到 1 小时写「n 分钟」，否则「h 小时 m 分」 */
export function fmtListen(ms: number): string {
  const min: number = Math.floor(ms / 60000);
  if (min < 60) {
    return `${min} 分钟`;
  }
  return `${Math.floor(min / 60)} 小时 ${min % 60} 分`;
}

/** 听歌统计单例：按天累计收听时长，提供天/周/月时间段、排行、24 小时分布、打卡天数等查询 */
@ObservedV2
export class Stats {
  // 单例：播放器每个节拍循环往里累计时长，统计页只读
  private static inst: Stats | undefined = undefined;

  static get(): Stats {
    if (Stats.inst === undefined) {
      Stats.inst = new Stats();
    }
    return Stats.inst;
  }

  // 版本号：只有它是 @Trace，累计数据变化时 ver++，统计页以此为依赖刷新
  @Trace ver: number = 0;
  // 日期键 -> 当天记录，整体读写 stats.json
  private days: Record<string, DayRec> = {};
  private path: string = '';
  // 本次连续收听的歌曲 id、已累计毫秒、是否已计过一次播放（三者共同实现「听满 30 秒算 1 次」）
  private sessId: string = '';
  private sessMs: number = 0;
  private counted: boolean = false;
  private pendMs: number = 0;      // 距上次刷新界面累计的时长
  private unsaved: number = 0;     // 距上次写盘累计的时长

  /** 读取 <dir>/stats.json；文件损坏时清空重来，不让统计拖垮启动 */
  init(dir: string): void {
    this.path = `${dir}/stats.json`;
    try {
      if (fs.accessSync(this.path)) {
        this.days = JSON.parse(fs.readTextSync(this.path)) as Record<string, DayRec>;
      }
    } catch (e) {
      hilog.warn(0, 'Stats', 'load fail %{public}s', JSON.stringify(e));
      this.days = {};
    }
  }

  /** 播放中每个节拍循环调用：给歌曲 id 记 dt 毫秒；durMs 用来判断短歌的「播放 1 次」门槛 */
  add(id: string, dt: number, durMs: number): void {
    // 一次 tick 正常约 33ms；超过 2 秒说明是暂停恢复或卡顿，不能当作收听时长
    if (dt <= 0 || dt > 2000) {
      return;   // 刚恢复播放或卡顿的大跨度不算
    }
    const k: string = dayKey(new Date());
    let r: DayRec | undefined = this.days[k];
    if (r === undefined) {
      r = new DayRec();
      this.days[k] = r;
    }
    r.ms += dt;
    r.songMs[id] = (r.songMs[id] ?? 0) + dt;
    if (r.hours === undefined || r.hours.length < 24) {
      r.hours = new Array<number>(24).fill(0);
    }
    // 按当前钟点累计，用于「时段」分布和称号
    r.hours[new Date().getHours()] += dt;
    if (this.sessId !== id) {
      this.sessId = id;
      this.sessMs = 0;
      this.counted = false;
    }
    this.sessMs += dt;
    // 计次门槛：满 30 秒；歌不足 60 秒时取一半时长
    const need: number = durMs > 0 ? Math.min(30000, durMs * 0.5) : 30000;
    if (!this.counted && this.sessMs >= need) {
      this.counted = true;
      r.plays[id] = (r.plays[id] ?? 0) + 1;
      this.ver++;
    }
    this.pendMs += dt;
    // 每累计 5 秒刷新一次界面，避免统计页每帧重建
    if (this.pendMs >= 5000) {
      this.pendMs = 0;
      this.ver++;
    }
    this.unsaved += dt;
    // 每累计 15 秒写一次盘；暂停时 Player 也会调用 save，所以最多丢十几秒
    if (this.unsaved >= 15000) {
      this.save();
    }
  }

  /** 换歌时调用：下一首重新计算「连续听满 30 秒」 */
  newSession(): void {
    this.sessId = '';
  }

  /** 写盘；没有未保存的增量就直接返回，避免暂停反复触发空写入 */
  save(): void {
    if (!this.path || this.unsaved === 0) {
      return;
    }
    this.unsaved = 0;
    try {
      const f: fs.File = fs.openSync(this.path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, JSON.stringify(this.days));
      fs.closeSync(f);
    } catch (e) {
      hilog.warn(0, 'Stats', 'save fail %{public}s', JSON.stringify(e));
    }
  }

  /** 最近 n 个时间段（最后一个是今天 / 本周 / 本月） */
  periods(kind: number): Period[] {
    const out: Period[] = [];
    const now: Date = new Date();
    if (kind === PeriodKind.DAY) {
      for (let i = 6; i >= 0; i--) {
        const d: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i);
        const p: Period = new Period();
        p.label = i === 0 ? '今天' : WEEK_NAMES[d.getDay()];
        p.title = i === 0 ? '今天' : (i === 1 ? '昨天' : `${d.getMonth() + 1}月${d.getDate()}日`);
        p.keys = [dayKey(d)];
        out.push(p);
      }
    } else if (kind === PeriodKind.WEEK) {
      const back: number = (now.getDay() + 6) % 7;   // 距本周一的天数
      for (let w = 7; w >= 0; w--) {
        const mon: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() - back - w * 7);
        const p: Period = new Period();
        p.label = w === 0 ? '本周' : `${mon.getMonth() + 1}/${mon.getDate()}`;
        p.title = w === 0 ? '本周' : (w === 1 ? '上周' : `${mon.getMonth() + 1}月${mon.getDate()}日这周`);
        for (let i = 0; i < 7; i++) {
          p.keys.push(dayKey(new Date(mon.getFullYear(), mon.getMonth(), mon.getDate() + i)));
        }
        out.push(p);
      }
    } else {
      for (let m = 5; m >= 0; m--) {
        const first: Date = new Date(now.getFullYear(), now.getMonth() - m, 1);
        // 下个月 0 号 = 本月最后一天，取其日期得到本月天数
        const n: number = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate();
        const p: Period = new Period();
        p.label = m === 0 ? '本月' : `${first.getMonth() + 1}月`;
        p.title = m === 0 ? '本月' : `${first.getFullYear()}年${first.getMonth() + 1}月`;
        for (let i = 1; i <= n; i++) {
          p.keys.push(dayKey(new Date(first.getFullYear(), first.getMonth(), i)));
        }
        out.push(p);
      }
    }
    return out;
  }

  /** 时间段内累计收听毫秒 */
  totalMs(p: Period): number {
    let t: number = 0;
    for (const k of p.keys) {
      t += this.days[k]?.ms ?? 0;
    }
    return t;
  }

  /** 某天听了多少毫秒（打卡日历用） */
  dayMs(key: string): number {
    return this.days[key]?.ms ?? 0;
  }

  /** 24 小时分布：这段时间里每个钟点听了多少毫秒 */
  hours(p: Period): number[] {
    const out: number[] = new Array<number>(24).fill(0);
    for (const k of p.keys) {
      const h: number[] | undefined = this.days[k]?.hours;
      if (h !== undefined) {
        for (let i = 0; i < 24; i++) {
          out[i] += h[i] ?? 0;
        }
      }
    }
    return out;
  }

  /** 连续听歌天数（一天听满 1 分钟算打卡）；今天还没听就从昨天往前数，不算断 */
  streak(): number {
    const now: Date = new Date();
    let n: number = 0;
    // 今天已打卡从今天数起；今天还没听就从昨天数起，不算断签
    let i: number = this.dayMs(dayKey(now)) >= 60000 ? 0 : 1;
    while (this.dayMs(dayKey(new Date(now.getFullYear(), now.getMonth(), now.getDate() - i))) >= 60000) {
      n++;
      i++;
    }
    return n;
  }

  /** 这段时间里听过几天 */
  activeDays(p: Period): number {
    return p.keys.filter((k: string): boolean => (this.days[k]?.ms ?? 0) >= 60000).length;
  }

  /**
   * 往前数第 off 个时间段：DAY 是某一天，WEEK 是周一到周日，MONTH 是整月。
   * 子页面的「‹ 12月10日 ›」翻页用。
   */
  periodAt(kind: number, off: number): Period {
    const now: Date = new Date();
    const p: Period = new Period();
    if (kind === PeriodKind.DAY) {
      const d: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() - off);
      p.title = off === 0 ? '今天' : (off === 1 ? '昨天' : `${d.getMonth() + 1}月${d.getDate()}日`);
      p.label = `${d.getMonth() + 1}月${d.getDate()}日 周${WEEK_NAMES[d.getDay()]}`;
      p.keys = [dayKey(d)];
    } else if (kind === PeriodKind.WEEK) {
      // 周日 getDay()=0，+6 再取 7 的余数得到「距周一几天」，实现周一为一周起点
      const back: number = (now.getDay() + 6) % 7;
      const mon: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() - back - off * 7);
      for (let i = 0; i < 7; i++) {
        p.keys.push(dayKey(new Date(mon.getFullYear(), mon.getMonth(), mon.getDate() + i)));
      }
      const sun: Date = new Date(mon.getFullYear(), mon.getMonth(), mon.getDate() + 6);
      p.title = off === 0 ? '本周' : (off === 1 ? '上周' : `${mon.getMonth() + 1}月${mon.getDate()}日这周`);
      p.label = `${mon.getMonth() + 1}.${mon.getDate()} - ${sun.getMonth() + 1}.${sun.getDate()}`;
    } else {
      const first: Date = new Date(now.getFullYear(), now.getMonth() - off, 1);
      const n: number = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate();
      for (let i = 1; i <= n; i++) {
        p.keys.push(dayKey(new Date(first.getFullYear(), first.getMonth(), i)));
      }
      p.title = off === 0 ? '本月' : (off === 1 ? '上月' : `${first.getMonth() + 1}月`);
      p.label = `${first.getFullYear()}年${first.getMonth() + 1}月`;
    }
    return p;
  }

  /** 最早有记录的那天距今几天（翻页最多翻到这里） */
  firstDayAgo(): number {
    const ks: string[] = Object.keys(this.days).sort();
    if (ks.length === 0) {
      return 0;
    }
    const p: string[] = ks[0].split('-');
    const d0: Date = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
    return Math.max(0, Math.round((Date.now() - d0.getTime()) / 86400000));
  }

  /**
   * 演示数据：给最近 35 天随机生成听歌记录（统计页标题长按触发）。
   * 每天约八成概率听歌，晚上和午休多；歌曲按偏好权重抽，少数几首特别常听，像真实的人。
   */
  seedDemo(ids: string[], durs: number[]): void {
    if (ids.length === 0) {
      return;
    }
    // 每首歌的被抽中权重：随下标递减，制造少数几首特别常听的分布
    const weight: number[] = ids.map((_id: string, i: number): number => 1 / (1 + ((i * 7) % ids.length) * 0.35));
    const wsum: number = weight.reduce((a: number, b: number): number => a + b, 0);
    const pick = (): number => {
      let r: number = Math.random() * wsum;
      for (let i = 0; i < ids.length; i++) {
        r -= weight[i];
        if (r <= 0) {
          return i;
        }
      }
      return ids.length - 1;
    };
    // 各钟点的权重：夜间和午休较高、凌晨很低
    const hourW: number[] = [2, 1, 0.5, 0, 0, 0, 0, 1, 3, 2, 1, 1, 4, 5, 2, 1, 1, 2, 3, 4, 6, 8, 9, 5];
    const hsum: number = hourW.reduce((a: number, b: number): number => a + b, 0);
    const pickHour = (): number => {
      let r: number = Math.random() * hsum;
      for (let i = 0; i < 24; i++) {
        r -= hourW[i];
        if (r <= 0) {
          return i;
        }
      }
      return 22;
    };
    const now: Date = new Date();
    for (let off = 35; off >= 1; off--) {
      const k: string = dayKey(new Date(now.getFullYear(), now.getMonth(), now.getDate() - off));
      // 约 20% 的天不听歌，让打卡格有空白
      if (Math.random() < 0.2) {
        continue;
      }
      const r: DayRec = new DayRec();
      r.hours = new Array<number>(24).fill(0);
      // 每天听 3~24 首
      const songs: number = 3 + Math.floor(Math.random() * 22);
      for (let s = 0; s < songs; s++) {
        const i: number = pick();
        // 每首实际听了 60%~100% 的时长，模拟中途切歌
        const ms: number = Math.round((durs[i] > 0 ? durs[i] : 240000) * (0.6 + Math.random() * 0.4));
        r.ms += ms;
        r.songMs[ids[i]] = (r.songMs[ids[i]] ?? 0) + ms;
        r.plays[ids[i]] = (r.plays[ids[i]] ?? 0) + 1;
        r.hours[pickHour()] += ms;
      }
      this.days[k] = r;
    }
    // 置为非零，让 save() 不会因为「没有增量」而跳过写盘
    this.unsaved = 1;
    this.save();
    this.ver++;
  }

  /** 收听排行：按收听时长，其次按播放次数；听过的都算（满 1 秒） */
  rank(p: Period, top: number): RankItem[] {
    const map: Map<string, RankItem> = new Map<string, RankItem>();
    for (const k of p.keys) {
      const r: DayRec | undefined = this.days[k];
      if (r === undefined) {
        continue;
      }
      Object.keys(r.songMs).forEach((id: string) => {
        let it: RankItem | undefined = map.get(id);
        if (it === undefined) {
          it = new RankItem();
          it.id = id;
          map.set(id, it);
        }
        it.ms += r.songMs[id];
        it.plays += r.plays[id] ?? 0;
      });
    }
    return Array.from(map.values())
      // 不足 1 秒的不上榜
      .filter((it: RankItem): boolean => it.ms >= 1000)
      // 先按时长降序，时长相同按次数降序
      .sort((a: RankItem, b: RankItem): number => b.ms - a.ms || b.plays - a.plays)
      .slice(0, top);
  }
}
