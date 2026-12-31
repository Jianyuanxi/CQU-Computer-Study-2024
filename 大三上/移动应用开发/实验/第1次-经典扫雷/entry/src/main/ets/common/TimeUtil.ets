/** 时间与日期工具 */
export class TimeUtil {
  /** 毫秒转 “12.3 秒” / “2分05秒” */
  static formatMs(ms: number): string {
    if (ms <= 0) {
      return '--';
    }
    const sec = ms / 1000;
    if (sec < 60) {
      return `${sec.toFixed(1)}秒`;
    }
    const m = Math.floor(sec / 60);
    const s = Math.floor(sec % 60);
    return `${m}分${s < 10 ? '0' : ''}${s}秒`;
  }

  /** 计时器显示：三位秒数 */
  static formatClock(ms: number): string {
    const sec = Math.min(999, Math.floor(ms / 1000));
    return sec.toString().padStart(3, '0');
  }

  /** 今天的日期字符串 YYYY-MM-DD */
  static todayKey(): string {
    const d = new Date();
    const mm = (d.getMonth() + 1).toString().padStart(2, '0');
    const dd = d.getDate().toString().padStart(2, '0');
    return `${d.getFullYear()}-${mm}-${dd}`;
  }

  /** 每日挑战的种子：YYYYMMDD */
  static todaySeed(): number {
    const d = new Date();
    return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate();
  }

  /** 时间戳转 “10-24 15:30” */
  static formatStamp(stamp: number): string {
    const d = new Date(stamp);
    const p = (n: number) => n.toString().padStart(2, '0');
    return `${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`;
  }
}
