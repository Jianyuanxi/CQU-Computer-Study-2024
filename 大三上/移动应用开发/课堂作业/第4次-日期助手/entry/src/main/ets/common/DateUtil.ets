// 日期计算工具：差值、推算、工作日、农历、里程碑
const DAY_MS: number = 24 * 60 * 60 * 1000;
const WEEK_NAMES: string[] = ['日', '一', '二', '三', '四', '五', '六'];

// 2026 年法定节假日（放假）与调休上班日，格式 yyyy-MM-dd
const HOLIDAYS: string[] = [
  '2026-01-01', '2026-01-02', '2026-01-03',
  '2026-02-15', '2026-02-16', '2026-02-17', '2026-02-18', '2026-02-19', '2026-02-20', '2026-02-21', '2026-02-22',
  '2026-02-23',
  '2026-04-04', '2026-04-05', '2026-04-06',
  '2026-05-01', '2026-05-02', '2026-05-03', '2026-05-04', '2026-05-05',
  '2026-06-19', '2026-06-20', '2026-06-21',
  '2026-09-25', '2026-09-26', '2026-09-27',
  '2026-10-01', '2026-10-02', '2026-10-03', '2026-10-04', '2026-10-05', '2026-10-06', '2026-10-07'
];
const MAKEUP_WORKDAYS: string[] = ['2026-01-04', '2026-02-14', '2026-02-28', '2026-05-09', '2026-09-20', '2026-10-10'];

const MILESTONES: number[] = [100, 200, 365, 500, 520, 666, 730, 1000, 1314, 1500, 2000, 3000, 5000, 10000];

export class Milestone {
  day: number = 0;
  date: string = '';
  remain: number = 0;
}

export class DateUtil {
  // 去掉时分秒，返回当天 0 点
  static startOfDay(d: Date): Date {
    return new Date(d.getFullYear(), d.getMonth(), d.getDate());
  }

  static parse(s: string): Date {
    const p: string[] = s.split('-');
    return new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
  }

  static format(d: Date): string {
    const m: string = (d.getMonth() + 1).toString().padStart(2, '0');
    const day: string = d.getDate().toString().padStart(2, '0');
    return `${d.getFullYear()}-${m}-${day}`;
  }

  static today(): string {
    return DateUtil.format(new Date());
  }

  // b - a 相差的天数（按自然日，不受夏令时影响）
  static diffDays(a: string, b: string): number {
    const da: Date = DateUtil.parse(a);
    const db: Date = DateUtil.parse(b);
    const ua: number = Date.UTC(da.getFullYear(), da.getMonth(), da.getDate());
    const ub: number = Date.UTC(db.getFullYear(), db.getMonth(), db.getDate());
    return Math.round((ub - ua) / DAY_MS);
  }

  static addDays(s: string, n: number): string {
    const d: Date = DateUtil.parse(s);
    d.setDate(d.getDate() + n);
    return DateUtil.format(d);
  }

  static weekday(s: string): string {
    return '星期' + WEEK_NAMES[DateUtil.parse(s).getDay()];
  }

  // 相差的年、月、日
  static diffYMD(a: string, b: string): string {
    let start: Date = DateUtil.parse(a);
    let end: Date = DateUtil.parse(b);
    if (start > end) {
      const t: Date = start;
      start = end;
      end = t;
    }
    let y: number = end.getFullYear() - start.getFullYear();
    let m: number = end.getMonth() - start.getMonth();
    let d: number = end.getDate() - start.getDate();
    if (d < 0) {
      m -= 1;
      d += new Date(end.getFullYear(), end.getMonth(), 0).getDate();
    }
    if (m < 0) {
      y -= 1;
      m += 12;
    }
    return `${y} 年 ${m} 个月 ${d} 天`;
  }

  static isWorkday(s: string): boolean {
    if (MAKEUP_WORKDAYS.indexOf(s) >= 0) {
      return true;
    }
    if (HOLIDAYS.indexOf(s) >= 0) {
      return false;
    }
    const w: number = DateUtil.parse(s).getDay();
    return w !== 0 && w !== 6;
  }

  // 闭区间 [a, b] 内的工作日数（扣周末、法定节假日，计入调休上班）
  static workdays(a: string, b: string): number {
    let start: string = a;
    let end: string = b;
    if (DateUtil.diffDays(a, b) < 0) {
      start = b;
      end = a;
    }
    const total: number = DateUtil.diffDays(start, end);
    let count: number = 0;
    for (let i = 0; i <= total; i++) {
      if (DateUtil.isWorkday(DateUtil.addDays(start, i))) {
        count++;
      }
    }
    return count;
  }

  // 农历显示，如“九月十二”；系统不支持时返回空串
  static lunar(s: string): string {
    try {
      const fmt: Intl.DateTimeFormat = new Intl.DateTimeFormat('zh-CN-u-ca-chinese', {
        year: 'numeric', month: 'long', day: 'numeric'
      });
      // 系统输出形如“2026丙午年九月14”，去掉公历年份并把日期换成汉字
      const raw: string = fmt.format(DateUtil.parse(s)).replace(/^\d+/, '');
      const m: RegExpMatchArray | null = raw.match(/(\d+)$/);
      if (m === null) {
        return raw;
      }
      return raw.substring(0, raw.length - m[1].length) + DateUtil.lunarDay(Number(m[1]));
    } catch (e) {
      return '';
    }
  }

  static lunarDay(d: number): string {
    const digits: string[] = ['', '一', '二', '三', '四', '五', '六', '七', '八', '九', '十'];
    if (d === 10) {
      return '初十';
    }
    if (d === 20) {
      return '二十';
    }
    if (d === 30) {
      return '三十';
    }
    const tens: string[] = ['初', '十', '廿', '三'];
    return tens[Math.floor(d / 10)] + digits[d % 10];
  }

  // 每年重复的日子：返回今天及以后最近的一次
  static nextYearly(s: string): string {
    const src: Date = DateUtil.parse(s);
    const today: string = DateUtil.today();
    const year: number = DateUtil.parse(today).getFullYear();
    let next: string = DateUtil.format(new Date(year, src.getMonth(), src.getDate()));
    if (DateUtil.diffDays(today, next) < 0) {
      next = DateUtil.format(new Date(year + 1, src.getMonth(), src.getDate()));
    }
    return next;
  }

  // 纪念日的下一个里程碑（第 N 天）
  static nextMilestone(start: string): Milestone {
    const passed: number = DateUtil.diffDays(start, DateUtil.today()) + 1;
    const ms: Milestone = new Milestone();
    for (let i = 0; i < MILESTONES.length; i++) {
      if (MILESTONES[i] >= passed) {
        ms.day = MILESTONES[i];
        ms.date = DateUtil.addDays(start, MILESTONES[i] - 1);
        ms.remain = MILESTONES[i] - passed;
        return ms;
      }
    }
    return ms;
  }
}
