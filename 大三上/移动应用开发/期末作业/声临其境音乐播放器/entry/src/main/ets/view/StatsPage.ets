/**
 * 听歌统计页（从「我的」页进入的独立页面）：
 *  主页四张卡——听歌时长、本周排行（前三名皇冠）、听歌时段、GitHub 式打卡格；
 *  时长 / 排行 / 时段各自点进子页面，子页面顶部切换 天 / 周 / 月，并可「‹ ›」往前翻。
 *  天 = 这一天 24 小时；周 = 这一周 7 天每天；月 = 这个月每天。
 * 页面和子页面都是 Index 上的覆盖层，横向滑入，返回键逐级退出。
 */
import { Stats, Period, PeriodKind, RankItem, fmtListen, hourTitle, dayKey } from '../model/Stats';
import { promptAction } from '@kit.ArkUI';
import { Library } from '../model/Library';
import { Song, withA } from '../model/Song';
import { Player } from '../model/Player';
import { Backdrop } from './Backdrop';
import { C } from '../common/Theme';
import { IconBtn, Haptic, CardCol, CardRow, pressFx } from './Controls';
import { RankRow, HourBars, PeriodBars, ContribGrid, songOf, shortMs } from './StatsPanel';

// 星期的中文简称，下标与 Date.getDay() 对应（0 = 周日）
const WEEK_CN: string[] = ['日', '一', '二', '三', '四', '五', '六'];
// 三个子页的标题和「天/周/月」切换标签
const SUB_TITLES: string[] = ['听歌时长', '收听排行', '听歌时段'];
const KIND_NAMES: string[] = ['天', '周', '月'];

// 把 'yyyy-M-d' 形式的日期键还原成 Date；月份从 0 开始，所以要减 1
function dateOf(k: string): Date {
  const p: string[] = k.split('-');
  return new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
}

/** 一段时间里每天的时长 */
function dayValues(p: Period): number[] {
  return p.keys.map((k: string): number => Stats.get().dayMs(k));
}

// ---------------------------------------------------------------- 主页

@ComponentV2
export struct StatsPage {
  @Param accent: string = '#E3A35C';
  @Param topPad: number = 0;
  @Param bottomPad: number = 0;
  // 当前打开的子页：-1 主页，0 时长，1 排行，2 时段（由 Index 控制，返回键也在那边处理）
  @Param sub: number = -1;   // -1 主页；0 时长、1 排行、2 时段
  @Event onSub: (s: number) => void = (s: number) => {};
  @Event onClose: () => void = () => {};
  @Event onReport: () => void = () => {};

  /** 本周（周一到周日） */
  private week(): Period {
    // 读 ver 建立依赖（统计变化时重新计算）；ver 恒 >= 0，后面的 new Period() 只是满足类型
    return Stats.get().ver >= 0 ? Stats.get().periodAt(PeriodKind.WEEK, 0) : new Period();
  }

  /** 今天 */
  private today(): Period {
    return Stats.get().periodAt(PeriodKind.DAY, Stats.get().ver >= 0 ? 0 : 0);
  }

  /** 今天是本周第几天（0 = 周一） */
  private todayIdx(): number {
    // getDay 周日为 0；+6 再取 7 的余数把周一变成 0
    return (new Date().getDay() + 6) % 7;
  }

  build() {
    // 主页内容放在底层，子页作为覆盖层盖在上面
    Stack() {
      Column() {
        PageHeader({ title: '听歌统计', topPad: this.topPad, accent: this.accent, onBack: () => this.onClose(),
          onLong: () => {
            // 演示用：长按标题给最近 35 天生成听歌记录（不动今天的真实数据），方便截图和录视频
            // 彩蛋（演示用）：长按标题 1.2 秒，给每首歌随机生成最近 35 天的收听记录
            const songs: Song[] = Library.get().songs;
            Stats.get().seedDemo(songs.map((s: Song): string => s.d.id), songs.map((s: Song): number => s.d.durMs));
            promptAction.showToast({ message: '已生成演示数据' });
          } })
        Scroll() {
          // 四张统计卡竖排：时长 / 排行 / 时段 / 打卡
          Column({ space: 14 }) {
            this.durationCard()
            this.rankCard()
            this.hourCard()
            this.contribCard()
            // 生成报告
            Row({ space: 8 }) {
              Image($r('app.media.ic_poster')).width(18).height(18).fillColor('#0B0A0F')
              Text('生成本周听歌报告').fontSize(15).fontWeight(FontWeight.Medium).fontColor('#0B0A0F')
            }
            // 主题色胶囊按钮：高 48、圆角 24（高度的一半）
            .height(48).padding({ left: 26, right: 26 }).borderRadius(24).backgroundColor(this.accent)
            .shadow({ radius: 18, color: withA(this.accent, 0.4), offsetY: 6 })
            .clickEffect(pressFx())
            .onClick(() => {
              Haptic.tap();
              this.onReport();
            })
            // 底部留白：导航条高度 + 40，避免按钮贴底
            Column().height(this.bottomPad + 40)
          }.padding({ left: 16, right: 16, top: 6 })
        }.layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
      }.width('100%').height('100%')

      // 子页覆盖层：从右边滑入（x 偏移 400）。自带背景是为了完全盖住主页
      if (this.sub >= 0) {
        // 子页面自带一层封面模糊背景，盖住统计主页，不透出底下的内容
        Stack() {
          Backdrop({ song: Player.get().current })
          StatsSubPage({ which: this.sub, accent: this.accent, topPad: this.topPad, bottomPad: this.bottomPad,
            onBack: () => this.onSub(-1) })
        }
        .width('100%').height('100%').backgroundColor('#0B0A0F')
        .transition(TransitionEffect.translate({ x: 400 }).animation({ duration: 320, curve: Curve.FastOutSlowIn }))
      }
    }.width('100%').height('100%')
  }

  /** 听歌时长卡：今天、本周 + 7 天柱状图 */
  @Builder
  durationCard() {
    Column({ space: 12 }) {
      CardHead({ title: '听歌时长', more: '详情', accent: this.accent })
      Row() {
        Column({ space: 2 }) {
          Text('今天').fontSize(12).fontColor(C.TEXT3)
          Text(fmtListen(Stats.get().totalMs(this.today()))).fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.accent)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Column({ space: 2 }) {
          Text('本周').fontSize(12).fontColor(C.TEXT3)
          Text(fmtListen(Stats.get().totalMs(this.week()))).fontSize(24).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.width('100%')
      // 横轴标签从周一排到周日（把周日从开头挪到末尾）；hi 高亮今天那根
      PeriodBars({ values: dayValues(this.week()), labels: WEEK_CN.slice(1).concat(['日']),
        hi: this.todayIdx(), showVal: true, accent: this.accent, barH: 72 })
    }
    .attributeModifier(new TapCard(() => this.onSub(0)))
  }

  /** 本周排行卡：前三名 */
  @Builder
  rankCard() {
    Column({ space: 4 }) {
      CardHead({ title: '本周排行', more: '查看全部', accent: this.accent })
      // 只取前三名；没有记录时显示提示
      if (Stats.get().rank(this.week(), 3).length === 0) {
        Text('这周还没有听歌').fontSize(13).fontColor(C.TEXT3).padding({ top: 10, bottom: 10 })
      } else {
        ForEach(Stats.get().rank(this.week(), 3), (it: RankItem, i: number) => {
          RankRow({ no: i + 1, song: songOf(it.id), plays: it.plays, ms: it.ms, accent: this.accent })
        // 键带上时长（按 10 秒取整）和次数：数据变化时行才会刷新
        }, (it: RankItem, i: number) => `${i}_${it.id}_${Math.floor(it.ms / 10000)}_${it.plays}`)
      }
    }
    .attributeModifier(new TapCard(() => this.onSub(1)))
  }

  /** 听歌时段卡：称号 + 24 小时分布 */
  @Builder
  hourCard() {
    Column({ space: 12 }) {
      CardHead({ title: '听歌时段', more: '详情', accent: this.accent })
      // 听歌人格称号（如「夜猫子」），数据不足时返回空串，此时不显示
      if (hourTitle(Stats.get().hours(this.week())) !== '') {
        Row({ space: 6 }) {
          Text('本周的你是').fontSize(13).fontColor(C.TEXT2)
          Text(hourTitle(Stats.get().hours(this.week()))).fontSize(13).fontWeight(FontWeight.Bold).fontColor(C.INK)
            .padding({ left: 10, right: 10, top: 3, bottom: 3 }).borderRadius(12).backgroundColor(this.accent)
        }.width('100%')
      }
      HourBars({ hours: Stats.get().hours(this.week()), accent: this.accent, barH: 56 })
    }
    .attributeModifier(new TapCard(() => this.onSub(2)))
  }

  /** 打卡格卡：最近 18 周，按每天时长分档着色 */
  @Builder
  contribCard() {
    Column({ space: 12 }) {
      Row() {
        Text('打卡').fontSize(16).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
        Blank()
        // 连续打卡天数
        Image($r('app.media.ic_fire')).width(16).height(16).fillColor(this.accent)
        Text(` 连续 ${Stats.get().streak()} 天`).fontSize(13).fontColor(this.accent)
      }.width('100%')
      // 18 周打卡格；传 ver 是为了统计变化时让子组件跟着刷新
      ContribGrid({ accent: this.accent, weeks: 18, ver: Stats.get().ver })
      Text(`最近 18 周里有 ${this.activeIn18()} 天在听歌`).fontSize(12).fontColor(C.TEXT3).width('100%')
    }
    .width('100%').padding(16).attributeModifier(new CardCol(26))
  }

  /** 最近 18 周里有听歌的天数 */
  private activeIn18(): number {
    const now: Date = new Date();
    let n: number = 0;
    for (let i = 0; i < 18 * 7; i++) {
      // 当天累计听满 1 分钟才算「有听歌」，与打卡格的最低一档口径一致
      if (Stats.get().dayMs(dayKey(new Date(now.getFullYear(), now.getMonth(), now.getDate() - i))) >= 60000) {
        n++;
      }
    }
    return n;
  }
}

/** 可点的统计卡片外观：玻璃底 + 按压缩放 + 轻震（@Extend 里不能用 attributeModifier，所以做成 modifier） */
// 在 CardCol 玻璃外观之上加上点击反馈和回调的 modifier
class TapCard extends CardCol {
  tap: () => void;

  constructor(tap: () => void) {
    super(26);
    this.tap = tap;
  }

  /** 可点卡片的统一样式：铺满、内边距、按压效果、点击轻震 */
  applyNormalAttribute(a: ColumnAttribute): void {
    // 先套用父类的玻璃底，再追加宽度、内边距和点击效果
    super.applyNormalAttribute(a);
    a.width('100%').padding(16).clickEffect(pressFx()).onClick(() => {
      Haptic.tap();
      this.tap();
    });
  }
}

/** 卡片标题行：「标题 …… 详情 >」 */
@ComponentV2
struct CardHead {
  @Param title: string = '';
  @Param more: string = '';
  @Param accent: string = '#E3A35C';

  build() {
    Row({ space: 2 }) {
      Text(this.title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
      Blank()
      Text(this.more).fontSize(12).fontColor(C.TEXT3)
      Image($r('app.media.ic_right')).width(14).height(14).fillColor(C.TEXT3)
    }.width('100%')
  }
}

/** 页面顶栏：返回 + 标题 */
@ComponentV2
struct PageHeader {
  @Param title: string = '';
  @Param topPad: number = 0;
  @Param accent: string = '#E3A35C';
  @Event onBack: () => void = () => {};
  @Event onLong: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      IconBtn({ icon: $r('app.media.ic_left'), iconSize: 20, side: 44, glassBg: true, accent: this.accent,
        onTap: () => this.onBack() })
      Text(this.title).fontSize(22).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
        // 长按 1.2 秒触发演示数据的彩蛋，避免误触
        .gesture(LongPressGesture({ duration: 1200 }).onAction(() => this.onLong()))
    }
    .width('100%').padding({ left: 12, right: 16, top: this.topPad + 8, bottom: 8 })
  }
}

// ---------------------------------------------------------------- 子页面

@ComponentV2
struct StatsSubPage {
  @Param which: number = 0;
  @Param accent: string = '#E3A35C';
  @Param topPad: number = 0;
  @Param bottomPad: number = 0;
  @Event onBack: () => void = () => {};
  // 当前粒度：天 / 周 / 月（PeriodKind）
  @Local kind: number = PeriodKind.WEEK;
  // 往前翻了几段：0 = 当前，1 = 上一段 …
  @Local off: number = 0;

  /** 时段子页默认看「天」，其余默认看「周」 */
  aboutToAppear(): void {
    this.kind = this.which === 2 ? PeriodKind.DAY : PeriodKind.WEEK;
  }

  /** 当前选中的时间段（天/周/月 + 往前翻的偏移） */
  private period(): Period {
    return Stats.get().ver >= 0 ? Stats.get().periodAt(this.kind, this.off) : new Period();
  }

  /** 再往前一段是否还有记录 */
  private canPrev(): boolean {
    // 取上一段，看它的最后一天是否不早于最早有记录的那天
    const older: Period = Stats.get().periodAt(this.kind, this.off + 1);
    const first: Date = new Date();
    // 最早有记录的日期 = 今天 - 记录天数
    first.setDate(first.getDate() - Stats.get().firstDayAgo());
    return older.keys[older.keys.length - 1] >= dayKey(first);
  }

  build() {
    Column() {
      PageHeader({ title: SUB_TITLES[this.which], topPad: this.topPad, accent: this.accent, onBack: () => this.onBack() })
      // 天 / 周 / 月
      Row() {
        // 分段选择器：选中项主题色填充，切换后回到当前段（off 归零）
        ForEach(KIND_NAMES, (n: string, i: number) => {
          Text(n).fontSize(14).layoutWeight(1).height(34).textAlign(TextAlign.Center).borderRadius(17)
            .fontWeight(this.kind === i ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(this.kind === i ? C.INK : C.TEXT2)
            .backgroundColor(this.kind === i ? this.accent : Color.Transparent)
            .animation({ duration: 220 })
            .onClick(() => {
              Haptic.tap();
              this.kind = i;
              this.off = 0;
            })
        }, (n: string) => n)
      }
      .padding(4).borderRadius(21).backgroundColor('rgba(255,255,255,0.08)')
      .margin({ left: 16, right: 16, top: 4 })
      // ‹ 12月10日 周四 ›
      Row() {
        // 没有更早记录时箭头变灰，点击也不生效
        IconBtn({ icon: $r('app.media.ic_left'), iconSize: 16, side: 36, fg: this.canPrev() ? C.TEXT : C.TEXT3,
          onTap: () => {
            if (this.canPrev()) {
              this.off++;
            }
          } })
        Column({ space: 1 }) {
          Text(this.period().title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
          Text(this.period().label).fontSize(11).fontColor(C.TEXT3)
        }.layoutWeight(1)
        // 已经是当前段时右箭头变灰（不能翻到未来）
        IconBtn({ icon: $r('app.media.ic_right'), iconSize: 16, side: 36, fg: this.off > 0 ? C.TEXT : C.TEXT3,
          onTap: () => {
            if (this.off > 0) {
              this.off--;
            }
          } })
      }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 })

      Scroll() {
        Column({ space: 14 }) {
          if (this.which === 0) {
            this.durationBody()
          } else if (this.which === 1) {
            this.rankBody()
          } else {
            this.hourBody()
          }
          Column().height(this.bottomPad + 40)
        }.padding({ left: 16, right: 16, top: 6 })
      }.layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
    }
    .width('100%').height('100%')
  }

  // ---- 时长
  private chartValues(): number[] {
    return this.kind === PeriodKind.DAY ? Stats.get().hours(this.period()) : dayValues(this.period());
  }

  /** 柱状图横轴标签：天=时刻，周=星期，月=日期（只标部分刻度） */
  private chartLabels(): string[] {
    const ks: string[] = this.period().keys;
    if (this.kind === PeriodKind.DAY) {
      // 「天」视图：24 根柱，每 6 小时标一个刻度（0/6/12/18 点），其余留空避免挤
      return Array.from<number>(new Array<number>(24).fill(0)).map((_v: number, i: number): string => i % 6 === 0 ? `${i}点` : '');
    }
    if (this.kind === PeriodKind.WEEK) {
      return ks.map((k: string): string => WEEK_CN[dateOf(k).getDay()]);
    }
    // 「月」视图：只在 1/5/10/15/20/25/30 号标日期
    return ks.map((k: string, i: number): string => [1, 5, 10, 15, 20, 25, 30].includes(i + 1) ? `${i + 1}` : '');
  }

  /** 要高亮的柱：当前这段里的今天 / 此刻 */
  private chartHi(): number {
    // 看历史段时不高亮（今天不在里面）
    if (this.off > 0) {
      return -1;
    }
    return this.kind === PeriodKind.DAY ? new Date().getHours() : this.period().keys.indexOf(dayKey(new Date()));
  }

  /**
   * 和上一段比。当前这段还没过完时只比「同期」：本周过了 4 天就比上周前 4 天，
   * 今天就比昨天同一时刻之前，否则拿半截和整段比，数字会偏低。
   */
  private compare(): string {
    // 对比口径：当前段没过完时，只和上一段的「同期」比，避免拿半截对整段
    const now: number = Stats.get().totalMs(this.period());
    const prevP: Period = Stats.get().periodAt(this.kind, this.off + 1);
    let prev: number = 0;
    let unit: string = ['前一天', '前一周', '前一个月'][this.kind];
    if (this.off > 0) {
      prev = Stats.get().totalMs(prevP);
    } else if (this.kind === PeriodKind.DAY) {
      const h: number[] = Stats.get().hours(prevP);
      // 「天」：只累加昨天从 0 点到此刻的小时
      for (let i = 0; i <= new Date().getHours(); i++) {
        prev += h[i];
      }
      unit = '昨天同一时段';
    } else {
      // 「周/月」：只取上一段的前 n 天，n 为本段已过去的天数
      const n: number = this.passedDays();
      for (const k of prevP.keys.slice(0, n)) {
        prev += Stats.get().dayMs(k);
      }
      unit = this.kind === PeriodKind.WEEK ? `上周前 ${n} 天` : `上月前 ${n} 天`;
    }
    if (prev <= 0) {
      return now > 0 ? `${unit}没有听歌` : '';
    }
    // 百分比差 = (现在 - 以前) / 以前，四舍五入
    const d: number = Math.round((now - prev) / prev * 100);
    return d >= 0 ? `比${unit}多 ${d}%` : `比${unit}少 ${-d}%`;
  }

  /** 这段时间里听得最久的一天 */
  private longestDay(): string {
    let best: string = '';
    let bv: number = 0;
    for (const k of this.period().keys) {
      if (Stats.get().dayMs(k) > bv) {
        bv = Stats.get().dayMs(k);
        best = k;
      }
    }
    return best === '' ? '—' : `${dateOf(best).getMonth() + 1}.${dateOf(best).getDate()} · ${shortMs(bv)}`;
  }

  /** 时长子页：总时长、同期对比、柱状图、日均/天数/最久一天、听得最多 */
  @Builder
  durationBody() {
    Column({ space: 16 }) {
      Column({ space: 3 }) {
        Text('一共听了').fontSize(12).fontColor(C.TEXT3)
        Text(fmtListen(Stats.get().totalMs(this.period()))).fontSize(32).fontWeight(FontWeight.Bold).fontColor(this.accent)
        Text(this.compare()).fontSize(12).fontColor(C.TEXT2)
      }.width('100%').alignItems(HorizontalAlign.Start)
      PeriodBars({ values: this.chartValues(), labels: this.chartLabels(), hi: this.chartHi(),
        showVal: this.kind === PeriodKind.WEEK, accent: this.accent, barH: 150 })
    }.width('100%').padding(16).attributeModifier(new CardCol(26))

    if (this.kind !== PeriodKind.DAY) {
      // layoutWeight 加在自定义组件上不生效（三列会挤到左边），外面套一层 Column 再平分
      Row() {
        Column() {
          MiniStat({ v: fmtListen(Stats.get().totalMs(this.period()) / Math.max(1, this.passedDays())), label: '日均' })
        }.layoutWeight(1)
        Column() {
          MiniStat({ v: `${Stats.get().activeDays(this.period())} 天`, label: '听歌天数' })
        }.layoutWeight(1)
        Column() {
          MiniStat({ v: this.longestDay(), label: '最久一天' })
        }.layoutWeight(1)
      }.width('100%').padding({ left: 8, right: 8, top: 14, bottom: 14 }).attributeModifier(new CardRow(26))
    }

    // 这段时间听得最多的三首，下面不留大块空白
    Column({ space: 4 }) {
      Row() {
        Text(`${this.period().title}听得最多`).fontSize(16).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
      }.width('100%').padding({ left: 4, bottom: 2 })
      if (Stats.get().rank(this.period(), 3).length === 0) {
        Text('这段时间还没有听歌').fontSize(13).fontColor(C.TEXT3).padding({ top: 10, bottom: 10 })
      }
      ForEach(Stats.get().rank(this.period(), 3), (it: RankItem, i: number) => {
        RankRow({ no: i + 1, song: songOf(it.id), plays: it.plays, ms: it.ms, accent: this.accent })
      }, (it: RankItem, i: number) => `${this.kind}_${this.off}_${i}_${it.id}_${Math.floor(it.ms / 10000)}`)
    }.width('100%').padding({ left: 12, right: 12, top: 16, bottom: 10 }).attributeModifier(new CardCol(26))
  }

  /** 这段时间已经过去几天（本周/本月不算未来的日子） */
  private passedDays(): number {
    const today: string = dayKey(new Date());
    return this.period().keys.filter((k: string): boolean => k <= today).length;
  }

  // ---- 排行
  private allRank(): RankItem[] {
    return Stats.get().rank(this.period(), 9999);
  }

  /** 排行子页：听过的全部歌曲，按时长排序 */
  @Builder
  rankBody() {
    Column() {
      Row() {
        Text(`共 ${this.allRank().length} 首`).fontSize(13).fontColor(C.TEXT2)
        Blank()
        Text('按收听时长排序').fontSize(12).fontColor(C.TEXT3)
      }.width('100%').padding({ left: 4, right: 4, bottom: 6 })
      if (this.allRank().length === 0) {
        Text('这段时间还没有听歌').fontSize(13).fontColor(C.TEXT3).padding({ top: 30, bottom: 30 })
      }
      ForEach(this.allRank(), (it: RankItem, i: number) => {
        RankRow({ no: i + 1, song: songOf(it.id), plays: it.plays, ms: it.ms, accent: this.accent })
      }, (it: RankItem, i: number) => `${this.kind}_${this.off}_${i}_${it.id}_${Math.floor(it.ms / 10000)}`)
    }.width('100%').padding({ left: 12, right: 12, top: 14, bottom: 10 }).attributeModifier(new CardCol(26))
  }

  // ---- 时段
  private segShare(): number[] {
    const h: number[] = Stats.get().hours(this.period());
    const seg: number[] = [0, 0, 0, 0];
    h.forEach((v: number, i: number) => {
      // 四个时段：0-5 点深夜、5-11 点早晨、11-18 点午后、18-24 点晚上
      seg[i < 5 ? 0 : (i < 11 ? 1 : (i < 18 ? 2 : 3))] += v;
    });
    return seg;
  }

  /** 听歌最多的钟点 */
  private peakHour(): number {
    const h: number[] = Stats.get().hours(this.period());
    let best: number = -1;
    let bv: number = 0;
    h.forEach((v: number, i: number) => {
      if (v > bv) {
        bv = v;
        best = i;
      }
    });
    return best;
  }

  /** 时段子页：听歌人格、高峰时刻、24 小时分布、四个时段占比 */
  @Builder
  hourBody() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 3 }) {
          Text('听歌人格').fontSize(12).fontColor(C.TEXT3)
          Text(hourTitle(Stats.get().hours(this.period())) || '还没有数据').fontSize(24).fontWeight(FontWeight.Bold)
            .fontColor(this.accent)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (this.peakHour() >= 0) {
          Column({ space: 3 }) {
            Text('最常在').fontSize(12).fontColor(C.TEXT3)
            Text(`${this.peakHour()} 点`).fontSize(24).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
          }.alignItems(HorizontalAlign.End)
        }
      }.width('100%')
      HourBars({ hours: Stats.get().hours(this.period()), accent: this.accent, barH: 140 })
    }.width('100%').padding(16).attributeModifier(new CardCol(26))

    Column({ space: 12 }) {
      ForEach(['深夜 0-5点', '早晨 5-11点', '午后 11-18点', '晚上 18-24点'], (n: string, i: number) => {
        SegRow({ name: n, ms: this.segShare()[i], total: this.segShare().reduce((a: number, b: number): number => a + b, 0),
          accent: this.accent })
      }, (n: string) => n)
    }.width('100%').padding(16).attributeModifier(new CardCol(26))
  }
}

@ComponentV2
struct MiniStat {
  @Param v: string = '';
  @Param label: string = '';

  build() {
    Column({ space: 3 }) {
      Text(this.v).fontSize(15).fontWeight(FontWeight.Bold).fontColor(C.TEXT).maxLines(1)
      Text(this.label).fontSize(11).fontColor(C.TEXT3)
    }.width('100%')
  }
}

/** 时段占比一行：名称 + 横条 + 百分比 */
@ComponentV2
struct SegRow {
  @Param name: string = '';
  @Param ms: number = 0;
  @Param total: number = 0;
  @Param accent: string = '#E3A35C';

  /** 这一段占总时长的百分比 */
  private pct(): number {
    return this.total > 0 ? Math.round(this.ms / this.total * 100) : 0;
  }

  build() {
    Row({ space: 10 }) {
      // 名称固定 92 宽，让四行的横条左端对齐
      Text(this.name).fontSize(13).fontColor(C.TEXT2).width(92)
      Stack({ alignContent: Alignment.Start }) {
        Column().width('100%').height(8).borderRadius(4).backgroundColor('rgba(255,255,255,0.08)')
        // 占比条宽度按百分比；至少 1%，避免 0 时完全看不到
        Column().width(`${Math.max(this.pct(), 1)}%`).height(8).borderRadius(4).backgroundColor(this.accent)
          .animation({ duration: 400 })
      }.layoutWeight(1)
      Text(`${this.pct()}%`).fontSize(13).fontColor(C.TEXT).width(40).textAlign(TextAlign.End)
    }.width('100%')
  }
}
