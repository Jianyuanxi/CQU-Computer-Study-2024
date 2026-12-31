/**
 * 调时间弹窗（攻略页、景点详情共用，放在 bindSheet 里）：
 * 到达 / 离开分段 + 滚轮选时间 + 游玩时长步进器与快捷时长，保存后后续各站自动顺延。
 */
import { TripStore } from '../service/TripStore';
import { TripStop } from '../model/TripModels';
import { duration, durationShort, hm } from '../common/TimeUtil';
import {
  BLUE, BLUE_T, GRAY_T, INK, INK2, INK3, ORANGE_D, ORANGE_T, PURPLE, PURPLE_D, PURPLE_T
} from '../common/Theme';
import { Chip, GradButton, StopBadge } from './Widgets';

/** 快捷游玩时长（分钟） */
const QUICK_STAY: number[] = [60, 90, 120, 180];

@ComponentV2
export struct TimeSheet {
  @Param uid: string = '';
  @Event onClose: () => void = () => {};
  @Local store: TripStore = TripStore.get();
  /** 0 编辑到达，1 编辑离开 */
  @Local seg: number = 0;
  @Local arrive: number = 0;
  @Local stay: number = 60;
  /** 滚轮转动中经过的时间，停稳后清空；滚轮没停稳就点保存或切换分段时用它 */
  private rolling: TimePickerResult | undefined = undefined;

  aboutToAppear(): void {
    const s: TripStop | undefined = this.store.findStop(this.uid);
    if (s !== undefined) {
      this.arrive = s.arrive;
      this.stay = s.stayMinutes();
    }
  }

  private index(): number {
    return this.store.indexOf(this.uid);
  }

  /** 分钟数 → 当天的 Date，给 TimePicker 用 */
  private toDate(m: number): Date {
    const inDay: number = ((Math.round(m) % 1440) + 1440) % 1440;
    const d: Date = new Date();
    d.setHours(Math.floor(inDay / 60), inDay % 60, 0, 0);
    return d;
  }

  /** 把还没停稳的滚轮时间先记下来 */
  private flushRolling(): void {
    if (this.rolling !== undefined) {
      this.onPick(this.rolling);
    }
  }

  private onPick(v: TimePickerResult): void {
    this.rolling = undefined;
    const base: number = Math.floor(this.arrive / 1440) * 1440;
    const m: number = base + (v.hour ?? 0) * 60 + (v.minute ?? 0);
    if (this.seg === 0) {
      this.arrive = m;
    } else {
      // 离开不能早于到达：早于时视为次日
      const dep: number = m < this.arrive ? m + 1440 : m;
      this.stay = dep - this.arrive;
    }
  }

  private save(): void {
    this.flushRolling();
    const i: number = this.index();
    if (i < 0) {
      this.onClose();
      return;
    }
    this.store.setArrive(i, this.arrive);
    this.store.setDepart(i, this.arrive + this.stay);
    this.onClose();
  }

  private followCount(): number {
    const i: number = this.index();
    return i < 0 ? 0 : this.store.trip.stops.length - i - 1;
  }

  build() {
    Column({ space: 12 }) {
      // 标题行
      Row({ space: 8 }) {
        StopBadge({ label: `${this.index() + 1}`, tint: BLUE, badgeSize: 24 })
        Text(this.store.findStop(this.uid)?.name ?? '').fontSize(19).fontWeight(FontWeight.Bolder).fontColor(INK)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Chip({ text: '时间安排', fg: BLUE, bg: BLUE_T })
      }
      .width('100%')

      // 到达 / 离开分段
      Row({ space: 3 }) {
        this.segItem(0, () => `到达 ${hm(this.arrive)}`)
        this.segItem(1, () => `离开 ${hm(this.arrive + this.stay)}`)
      }
      .width('100%')
      .padding(3)
      .borderRadius(14)
      .backgroundColor('#E9ECF4')

      // 滚轮
      TimePicker({ selected: this.toDate(this.seg === 0 ? this.arrive : this.arrive + this.stay) })
        .useMilitaryTime(true)
        .loop(true)
        .width('100%')
        .height(150)
        .selectedTextStyle({ color: BLUE, font: { size: 26, weight: FontWeight.Bolder } })
        .textStyle({ color: '#B6BBCB', font: { size: 17 } })
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .onChange((v: TimePickerResult) => this.onPick(v))
        .onEnterSelectedArea((v: TimePickerResult) => {
          this.rolling = v;
        })
        .id('timeWheel')

      // 游玩时长步进器
      Row() {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.timer')).fontSize(16).fontColor([PURPLE])
          Text('游玩时长').fontSize(15).fontWeight(FontWeight.Bold).fontColor(INK)
        }
        .layoutWeight(1)

        Row() {
          this.stepBtn('−', -15, 'stayMinus')
          Text(durationShort(this.stay)).fontSize(15).fontWeight(FontWeight.Bolder).fontColor(PURPLE_D)
            .padding({ left: 6, right: 6 }).id('stayValue')
          this.stepBtn('+', 15, 'stayPlus')
        }
        .height(36)
        .borderRadius(18)
        .backgroundColor(PURPLE_T)
      }
      .width('100%')
      .padding({ left: 14, top: 8, bottom: 8, right: 8 })
      .borderRadius(16)
      .backgroundColor('#FFFFFF')

      // 快捷时长
      Row({ space: 6 }) {
        ForEach(QUICK_STAY, (m: number) => {
          Chip({
            text: duration(m),
            fg: this.stay === m ? PURPLE_D : INK2,
            bg: this.stay === m ? PURPLE_T : GRAY_T,
            chipHeight: 30,
            onTap: () => {
              this.stay = m;
            }
          })
        }, (m: number) => `${m}`)
      }
      .width('100%')

      if (this.followCount() > 0 && this.store.trip.autoSchedule) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.info_circle')).fontSize(14).fontColor([ORANGE_D])
          Text(`后面 ${this.followCount()} 站的到达时间会自动顺延`).fontSize(12).fontWeight(FontWeight.Bold)
            .fontColor(ORANGE_D)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .borderRadius(12)
        .backgroundColor(ORANGE_T)
      }

      GradButton({ label: '保存', onTap: () => this.save() }).id('btnSaveTime')
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 6, bottom: 18 })
  }

  /** 到达 / 离开分段。文字传取值函数，滚轮和步进器一动就跟着变 */
  @Builder
  segItem(i: number, label: () => string) {
    Text(label())
      .layoutWeight(1)
      .height(34)
      .textAlign(TextAlign.Center)
      .fontSize(14)
      .fontWeight(FontWeight.Bold)
      .fontColor(this.seg === i ? BLUE : INK3)
      .borderRadius(11)
      .backgroundColor(this.seg === i ? '#FFFFFF' : 'rgba(0,0,0,0)')
      .shadow(this.seg === i ? { radius: 6, color: 'rgba(0,0,0,0.08)', offsetY: 2 } : { radius: 0, color: 'rgba(0,0,0,0)' })
      .onClick(() => {
        this.flushRolling();
        this.seg = i;
      })
      .id(i === 0 ? 'segArrive' : 'segDepart')
  }

  @Builder
  stepBtn(sign: string, delta: number, id: string) {
    Text(sign)
      .width(36)
      .height(36)
      .textAlign(TextAlign.Center)
      .fontSize(18)
      .fontWeight(FontWeight.Bold)
      .fontColor(PURPLE_D)
      .onClick(() => {
        this.flushRolling();
        this.stay = Math.max(0, this.stay + delta);
      })
      .id(id)
  }
}
