/**
 * 统计 Tab：时间构成圆环、各景点游玩时长条、各段路程条、甘特时间轴、打卡小结。
 * 颜色只区分类型：游玩 紫、路上 橙、距离 青、打卡照片 粉。图表用 ArkUI 布局按比例绘制，随行程实时变化。
 */
import { window } from '@kit.ArkUI';
import { TripStore } from '../service/TripStore';
import { TripLeg, TripStop } from '../model/TripModels';
import { modeName } from '../common/Geo';
import { distanceText, duration, durationShort, hm } from '../common/TimeUtil';
import { bottomInset, topInset } from '../common/SafeArea';
import { BlobBg, Chip, EmptyHint, GlassCard, GradButton, SecHead } from '../components/Widgets';
import {
  BLUE, BLUE_T, CYAN, CYAN_T, GREEN_D, GREEN_T, INK, INK2, INK3, ORANGE, ORANGE_D, ORANGE_T, PINK_D, PINK_T, PURPLE,
  PURPLE_D, PURPLE_T
} from '../common/Theme';

/** 甘特图的一行（比例 0~1） */
class GanttRow {
  label: string = '';
  name: string = '';
  travelStart: number = 0;
  travelLen: number = 0;
  stayStart: number = 0;
  stayLen: number = 0;
}

/** 横向条形图的一根 */
class Bar {
  label: string = '';
  value: string = '';
  ratio: number = 0;
}

@ComponentV2
export struct StatsView {
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local store: TripStore = TripStore.get();

  private gantt(): GanttRow[] {
    const begin: number = this.store.beginMinute();
    const span: number = Math.max(1, this.store.endMinute() - begin);
    return this.store.trip.stops.map((s: TripStop, i: number): GanttRow => {
      const prev: TripStop | undefined = this.store.prevOf(i);
      const r: GanttRow = new GanttRow();
      r.label = `${i + 1}`;
      r.name = s.name;
      const from: number = prev !== undefined ? Math.min(prev.depart, s.arrive) : s.arrive;
      r.travelStart = (from - begin) / span;
      r.travelLen = Math.max(0, s.arrive - from) / span;
      r.stayStart = (s.arrive - begin) / span;
      r.stayLen = s.stayMinutes() / span;
      return r;
    });
  }

  private stayBars(): Bar[] {
    const max: number = this.store.trip.stops.reduce((m: number, s: TripStop) => Math.max(m, s.stayMinutes()), 1);
    return this.store.trip.stops.map((s: TripStop, i: number): Bar => {
      const b: Bar = new Bar();
      b.label = `${i + 1} ${s.name}`;
      b.value = duration(s.stayMinutes());
      b.ratio = s.stayMinutes() / max;
      return b;
    });
  }

  private legBars(): Bar[] {
    const legs: TripLeg[] = this.store.legs;
    const max: number = legs.reduce((m: number, l: TripLeg) => Math.max(m, l?.duration ?? 0), 1);
    return legs.map((l: TripLeg, i: number): Bar => {
      const b: Bar = new Bar();
      b.label = i === 0 ? '起点 → 1' : `${i} → ${i + 1}`;
      b.value = `${duration(l?.duration ?? 0)} · ${distanceText(l?.distance ?? 0)}`;
      b.ratio = (l?.duration ?? 0) / max;
      return b;
    });
  }

  private longestLeg(): string {
    const legs: TripLeg[] = this.store.legs;
    if (legs.length === 0) {
      return '—';
    }
    const m: number = legs.reduce((acc: number, l: TripLeg) => Math.max(acc, l?.duration ?? 0), 0);
    return durationShort(m);
  }

  private stayPct(): number {
    const all: number = this.store.stayMinutes() + this.store.travelMinutes();
    return all <= 0 ? 0 : Math.round(this.store.stayMinutes() * 100 / all);
  }

  build() {
    Stack() {
      BlobBg()
      Scroll() {
        Column({ space: 14 }) {
          Row({ space: 10 }) {
            Text('统计').fontSize(28).fontWeight(FontWeight.Bolder).fontColor(INK)
            Chip({ text: `${hm(this.store.beginMinute())} – ${hm(this.store.endMinute())}`,
              icon: $r('sys.symbol.clock'), fg: BLUE, bg: BLUE_T })
          }
          .width('100%')
          .padding({ top: topInset(this.avoid) + 10 })

          if (this.store.trip.stops.length === 0) {
            EmptyHint({ icon: $r('sys.symbol.histogram'), title: '还没有可统计的行程', sub: '在路线页添加终点后自动统计',
              fg: BLUE, bg: BLUE_T })
            GradButton({ label: '去地图添加', icon: $r('sys.symbol.map'), onTap: () => {
              this.store.tabRequest = 0;
            } })
          } else {
            this.ringCard()
            this.stayCard()
            this.legCard()
            this.ganttCard()
            this.miniRow()
          }
        }
        .padding({ left: 16, right: 16, bottom: bottomInset(this.avoid) + 100 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
  }

  /** 时间构成：圆环（紫 = 游玩占比，橙 = 路上）+ 三个胶囊 */
  @Builder
  ringCard() {
    GlassCard({ radius: 22, pad: 16, alpha: 0.8 }) {
      Row({ space: 16 }) {
        Stack() {
          Progress({ value: this.stayPct(), total: 100, type: ProgressType.Ring })
            .width(120)
            .height(120)
            .color(PURPLE)
            .backgroundColor(ORANGE)
            .style({ strokeWidth: 14 })
          Column({ space: 2 }) {
            Text(durationShort(this.store.totalMinutes())).fontSize(18).fontWeight(FontWeight.Bolder).fontColor(INK)
            Text('全程').fontSize(11).fontColor(INK3)
          }
        }
        .width(120)
        .height(120)
        .id('ring')

        Column({ space: 8 }) {
          Chip({ text: `游玩 ${durationShort(this.store.stayMinutes())} · ${this.stayPct()}%`,
            icon: $r('sys.symbol.timer'), fg: PURPLE_D, bg: PURPLE_T, chipHeight: 30, textSize: 12 })
          Chip({ text: `路上 ${durationShort(this.store.travelMinutes())} · ${100 - this.stayPct()}%`,
            icon: $r('sys.symbol.clock'), fg: ORANGE_D, bg: ORANGE_T, chipHeight: 30, textSize: 12 })
          Chip({ text: `${modeName(this.store.trip.mode)} ${distanceText(this.store.totalDistance())}`,
            icon: $r('sys.symbol.ruler'), fg: CYAN, bg: CYAN_T, chipHeight: 30, textSize: 12 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
    }
  }

  /** 条形图。数据传取值函数，行程变了能重画 */
  @Builder
  barList(bars: () => Bar[], fg: ResourceColor, bg: ResourceColor, valueColor: ResourceColor) {
    Column({ space: 10 }) {
      ForEach(bars(), (b: Bar) => {
        Column({ space: 4 }) {
          Row() {
            Text(b.label).fontSize(12).fontColor(INK2).layoutWeight(1).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(b.value).fontSize(12).fontWeight(FontWeight.Bold).fontColor(valueColor)
          }
          .width('100%')
          Stack({ alignContent: Alignment.Start }) {
            Row().width('100%').height(10).borderRadius(5).backgroundColor(bg)
            Row().width(`${Math.max(3, b.ratio * 100)}%`).height(10).borderRadius(5).backgroundColor(fg)
          }
          .width('100%')
        }
        .width('100%')
      }, (b: Bar, i: number) => `${i}-${b.label}-${b.value}-${b.ratio}`)
    }
    .width('100%')
  }

  @Builder
  stayCard() {
    GlassCard({ radius: 22, pad: 16, alpha: 0.8 }) {
      Column({ space: 12 }) {
        SecHead({ title: '各景点游玩时长', icon: $r('sys.symbol.timer'), fg: PURPLE_D, bg: PURPLE_T,
          tail: `共 ${duration(this.store.stayMinutes())}` })
        this.barList(() => this.stayBars(), PURPLE, PURPLE_T, PURPLE_D)
      }
      .id('stayChart')
    }
  }

  @Builder
  legCard() {
    GlassCard({ radius: 22, pad: 16, alpha: 0.8 }) {
      Column({ space: 12 }) {
        SecHead({ title: '每段路程', icon: $r('sys.symbol.road'), fg: ORANGE_D, bg: ORANGE_T,
          tail: modeName(this.store.trip.mode) })
        this.barList(() => this.legBars(), ORANGE, ORANGE_T, ORANGE_D)
      }
      .id('legChart')
    }
  }

  /** 甘特时间轴：每站一行，橙色路上、紫色游玩 */
  @Builder
  ganttCard() {
    GlassCard({ radius: 22, pad: 16, alpha: 0.8 }) {
      Column({ space: 10 }) {
        SecHead({ title: '时间轴', icon: $r('sys.symbol.calendar'), fg: BLUE, bg: BLUE_T, tail: '橙 路上 · 紫 游玩' })
        ForEach(this.gantt(), (r: GanttRow) => {
          Row({ space: 8 }) {
            Text(r.label).width(22).height(22).textAlign(TextAlign.Center).fontSize(11).fontColor('#FFFFFF')
              .fontWeight(FontWeight.Bold).borderRadius(11).backgroundColor(BLUE)
            Stack({ alignContent: Alignment.Start }) {
              Row().width('100%').height(14).borderRadius(7).backgroundColor('rgba(20,24,43,0.06)')
              Row().width(`${r.travelLen * 100}%`).height(14).borderRadius(7).backgroundColor(ORANGE)
                .position({ left: `${r.travelStart * 100}%` })
              Row().width(`${Math.max(r.stayLen * 100, 1.5)}%`).height(14).borderRadius(7).backgroundColor(PURPLE)
                .position({ left: `${r.stayStart * 100}%` })
            }
            .layoutWeight(1)
            .height(14)
          }
          .width('100%')
        }, (r: GanttRow, i: number) => `${i}-${r.travelStart}-${r.stayStart}-${r.stayLen}`)
        Row() {
          Text(hm(this.store.beginMinute())).fontSize(11).fontColor(INK3)
          Blank()
          Text(hm((this.store.beginMinute() + this.store.endMinute()) / 2)).fontSize(11).fontColor(INK3)
          Blank()
          Text(hm(this.store.endMinute())).fontSize(11).fontColor(INK3)
        }
        .width('100%')
        .padding({ left: 30 })
      }
      .id('gantt')
    }
  }

  @Builder
  miniRow() {
    Row({ space: 10 }) {
      this.mini('打卡地点', () => `${this.store.checkedStops()}/${this.store.trip.stops.length}`, $r('sys.symbol.checkmark'),
        GREEN_D, GREEN_T)
      this.mini('打卡照片', () => `${this.store.photoCount()} 张`, $r('sys.symbol.camera'), PINK_D, PINK_T)
      this.mini('最长一段', () => this.longestLeg(), $r('sys.symbol.road'), ORANGE_D, ORANGE_T)
    }
    .width('100%')
  }

  @Builder
  mini(label: string, value: () => string, icon: Resource, fg: ResourceColor, bg: ResourceColor) {
    Column({ space: 6 }) {
      Stack() {
        SymbolGlyph(icon).fontSize(16).fontColor([fg])
      }
      .width(30).height(30).borderRadius(10).backgroundColor(bg)
      Text(value()).fontSize(17).fontWeight(FontWeight.Bolder).fontColor(INK).maxLines(1)
      Text(label).fontSize(11).fontColor(INK3)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding(12)
    .borderRadius(18)
    .backgroundColor('rgba(255,255,255,0.8)')
    .border({ width: 1, color: 'rgba(255,255,255,0.9)' })
  }
}
