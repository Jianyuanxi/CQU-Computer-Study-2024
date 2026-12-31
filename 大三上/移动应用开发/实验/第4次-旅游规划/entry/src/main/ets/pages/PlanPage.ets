/**
 * 攻略 Tab（携程行程单式）：选出发时间，逐站列出到达 / 离开时间点和每站游玩多久。
 * 点时间胶囊弹出调时间面板（TimeSheet），点景点卡片进详情页。
 */
import { window } from '@kit.ArkUI';
import { TripStore, OptimizeResult } from '../service/TripStore';
import { TripLeg, TripStop, TravelMode } from '../model/TripModels';
import { distanceText, duration, durationShort, hm } from '../common/TimeUtil';
import { bottomInset, topInset } from '../common/SafeArea';
import { BlobBg, Chip, EmptyHint, GlassCard, GradButton, StopBadge } from '../components/Widgets';
import { TimeSheet } from '../components/TimeSheet';
import {
  BLUE, BLUE_T, GRAD_HERO, GRAY_T, GREEN, GREEN_D, GREEN_T, INK, INK2, INK3, ORANGE_D, ORANGE_T, PINK_D, PINK_T,
  PURPLE_D, PURPLE_T, RED, RED_T
} from '../common/Theme';

const WEEK: string[] = ['日', '一', '二', '三', '四', '五', '六'];

function modeIconOf(m: TravelMode): Resource {
  if (m === TravelMode.BIKE) {
    return $r('sys.symbol.bicycle');
  }
  if (m === TravelMode.DRIVE) {
    return $r('sys.symbol.car');
  }
  return $r('sys.symbol.figure_walk');
}

@ComponentV2
export struct PlanView {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local store: TripStore = TripStore.get();
  /** 正在调时间的站点 uid（空串 = 面板关闭） */
  @Local sheetUid: string = '';
  @Local showSheet: boolean = false;
  /** 起点出发时间面板 */
  @Local showStart: boolean = false;
  @Local startPick: number = 0;
  /** 滚轮转动中经过的时间（-1 = 没有），滚轮没停稳就点保存时用它 */
  private rollingPick: number = -1;

  private today(): string {
    const d: Date = new Date();
    return `${d.getMonth() + 1}月${d.getDate()}日 周${WEEK[d.getDay()]}`;
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private openTime(uid: string): void {
    this.sheetUid = uid;
    this.showSheet = true;
  }

  private optimize(): void {
    const r: OptimizeResult = this.store.optimize();
    if (this.store.trip.stops.length < 3) {
      this.toast('至少 3 个终点才需要优化顺序');
    } else if (r.changed) {
      this.toast(`已按最短路程重排，少走 ${distanceText(r.savedMeters)}`);
    } else {
      this.toast('当前顺序已经是最顺的了');
    }
  }

  private toDate(m: number): Date {
    const inDay: number = ((Math.round(m) % 1440) + 1440) % 1440;
    const d: Date = new Date();
    d.setHours(Math.floor(inDay / 60), inDay % 60, 0, 0);
    return d;
  }

  build() {
    Stack() {
      BlobBg()
      if (this.store.trip.stops.length === 0) {
        Column({ space: 16 }) {
          this.header()
          EmptyHint({
            icon: $r('sys.symbol.doc_plaintext'), title: '还没有可安排的终点', sub: '先去路线页添加起点和终点',
            fg: BLUE, bg: BLUE_T
          })
          GradButton({ label: '去地图添加', icon: $r('sys.symbol.map'), onTap: () => {
            this.store.tabRequest = 0;
          } }).id('btnGoMap')
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16 })
      } else {
        Scroll() {
          Column({ space: 14 }) {
            this.header()
            this.hero()
            this.timeline()
          }
          .padding({ left: 16, right: 16, bottom: bottomInset(this.avoid) + 100 })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .align(Alignment.Top)
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet(this.showStart, this.startSheetContent(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      backgroundColor: '#F3F5FA',
      onDisappear: () => {
        this.showStart = false;
      }
    })
  }

  @Builder
  timeSheetContent() {
    Column() {
      if (this.sheetUid.length > 0) {
        TimeSheet({ uid: this.sheetUid, onClose: () => {
          this.showSheet = false;
        } })
      }
    }
  }

  @Builder
  startSheetContent() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        StopBadge({ label: '起', tint: GREEN, badgeSize: 24 })
        Text('几点出发').fontSize(19).fontWeight(FontWeight.Bolder).fontColor(INK).layoutWeight(1)
        Chip({ text: '后面各站自动顺延', fg: GREEN_D, bg: GREEN_T })
      }
      .width('100%')

      TimePicker({ selected: this.toDate(this.startPick) })
        .useMilitaryTime(true)
        .loop(true)
        .width('100%')
        .height(160)
        .selectedTextStyle({ color: GREEN_D, font: { size: 26, weight: FontWeight.Bolder } })
        .textStyle({ color: '#B6BBCB', font: { size: 17 } })
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .onChange((v: TimePickerResult) => {
          this.startPick = (v.hour ?? 0) * 60 + (v.minute ?? 0);
          this.rollingPick = -1;
        })
        .onEnterSelectedArea((v: TimePickerResult) => {
          // onChange 要等滚轮停稳才触发；这里只记普通变量，不触发重绘，避免打断滚动
          this.rollingPick = (v.hour ?? 0) * 60 + (v.minute ?? 0);
        })

      GradButton({ label: '保存', onTap: () => {
        this.store.setStartDepart(this.rollingPick >= 0 ? this.rollingPick : this.startPick);
        this.showStart = false;
      } }).id('btnSaveStart')
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 6, bottom: 18 })
  }

  /** 页头：标题 + 行程切换 */
  @Builder
  header() {
    Row({ space: 10 }) {
      Text('攻略').fontSize(28).fontWeight(FontWeight.Bolder).fontColor(INK)
      Chip({ text: `${this.store.trip.stops.length} 站`, icon: $r('sys.symbol.flag'), fg: BLUE, bg: BLUE_T })
      Blank()
      Chip({
        text: '我的行程', icon: $r('sys.symbol.list_bullet'), fg: INK2, bg: 'rgba(255,255,255,0.8)', chipHeight: 34,
        textSize: 13, onTap: () => this.pathStack.pushPathByName('trips', '')
      }).id('btnTrips')
    }
    .width('100%')
    .padding({ top: topInset(this.avoid) + 10 })
  }

  /** 渐变头卡：行程名、日期、出发时间、优化顺序 + 四格汇总 */
  @Builder
  hero() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 4 }) {
          Text(this.store.trip.name).fontSize(20).fontWeight(FontWeight.Bolder).fontColor('#FFFFFF').maxLines(1)
          Text(this.today()).fontSize(12).fontColor('rgba(255,255,255,0.85)')
            .padding({ left: 8, right: 8, top: 2, bottom: 2 }).borderRadius(10)
            .backgroundColor('rgba(255,255,255,0.18)')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.wand_and_stars')).fontSize(14).fontColor(['#FFFFFF'])
          Text('优化顺序').fontSize(13).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
        }
        .height(32)
        .padding({ left: 12, right: 12 })
        .borderRadius(16)
        .backgroundColor('rgba(255,255,255,0.22)')
        .onClick(() => this.optimize())
        .id('btnOptimize')
      }
      .width('100%')

      // 出发时间：点开滚轮改
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.clock')).fontSize(16).fontColor(['#FFFFFF'])
        Text('出发').fontSize(13).fontColor('rgba(255,255,255,0.85)')
        Text(hm(this.store.beginMinute())).fontSize(22).fontWeight(FontWeight.Bolder).fontColor('#FFFFFF')
        Blank()
        Text('修改').fontSize(12).fontWeight(FontWeight.Bold).fontColor(BLUE)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(12).backgroundColor('#FFFFFF')
      }
      .width('100%')
      .padding({ left: 12, right: 10, top: 8, bottom: 8 })
      .borderRadius(14)
      .backgroundColor('rgba(255,255,255,0.16)')
      .onClick(() => {
        if (this.store.trip.start === undefined) {
          this.toast('先在路线页设置起点');
          return;
        }
        this.startPick = this.store.beginMinute();
        this.rollingPick = -1;
        this.showStart = true;
      })
      .id('btnStartTime')

      Row({ space: 8 }) {
        this.heroTile('全程', () => durationShort(this.store.totalMinutes()))
        this.heroTile('游玩', () => durationShort(this.store.stayMinutes()))
        this.heroTile('路上', () => durationShort(this.store.travelMinutes()))
        this.heroTile('结束', () => hm(this.store.endMinute()))
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .borderRadius(24)
    .linearGradient({ angle: 135, colors: GRAD_HERO })
    .shadow({ radius: 24, color: 'rgba(80,90,255,0.30)', offsetY: 8 })
  }

  /** 汇总格。数值传取值函数而不是字符串：@Builder 值传参只在首次构建时求值，改时间后会停在旧数字 */
  @Builder
  heroTile(label: string, value: () => string) {
    Column({ space: 2 }) {
      Text(label).fontSize(11).fontColor('rgba(255,255,255,0.8)')
      Text(value()).fontSize(15).fontWeight(FontWeight.Bolder).fontColor('#FFFFFF').maxLines(1)
        .minFontSize(10).maxFontSize(15)
    }
    .layoutWeight(1)
    .padding({ top: 8, bottom: 8 })
    .borderRadius(12)
    .backgroundColor('rgba(255,255,255,0.14)')
  }

  /** 时间线：起点 → (路段 → 站点) × N → 结束 */
  @Builder
  timeline() {
    Column() {
      if (this.store.trip.start !== undefined) {
        this.startNode()
      }
      ForEach(this.store.trip.stops, (s: TripStop, i: number) => {
        this.legNode(i)
        this.stopNode(s, i)
      }, (s: TripStop, i: number) => `${s.uid}-${i}-${this.store.revision}`)
      this.endNode()
    }
    .width('100%')
    // 一个组件只能挂一个 bindSheet：调时间面板挂在时间线上，出发时间面板挂在页面根上
    .bindSheet(this.showSheet, this.timeSheetContent(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      backgroundColor: '#F3F5FA',
      onDisappear: () => {
        this.showSheet = false;
        this.sheetUid = '';
      }
    })
  }

  /** 左侧时间列：固定宽度，胶囊装时间（传取值函数，时间变了能重画） */
  @Builder
  timeCol(text: () => string, fg: ResourceColor, bg: ResourceColor) {
    Column() {
      Text(text()).fontSize(13).fontWeight(FontWeight.Bolder).fontColor(fg)
        .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(12).backgroundColor(bg)
    }
    .width(70)
    .alignItems(HorizontalAlign.Start)
  }

  /** 起点：直接读 store，换起点、改出发时间都能跟着变 */
  @Builder
  startNode() {
    Row({ space: 0 }) {
      this.timeCol(() => hm(this.store.beginMinute()), GREEN_D, GREEN_T)
      Row({ space: 10 }) {
        StopBadge({ label: '起', tint: GREEN, badgeSize: 26 })
        Column({ space: 3 }) {
          Text(this.store.trip.start?.name ?? '').fontSize(15).fontWeight(FontWeight.Bold).fontColor(INK).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Chip({ text: '出发', fg: GREEN_D, bg: GREEN_T, chipHeight: 20, textSize: 11 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .layoutWeight(1)
      .padding(12)
      .borderRadius(18)
      .backgroundColor('rgba(255,255,255,0.78)')
      .border({ width: 1, color: 'rgba(255,255,255,0.9)' })
    }
    .width('100%')
  }

  /** 路段：竖线 + 橙色胶囊（路上耗时同类同色） */
  @Builder
  legNode(i: number) {
    Row() {
      Column().width(70)
      Column().width(2).height(40).backgroundColor('rgba(20,24,43,0.12)').margin({ left: 12, right: 14 })
      if (this.store.legs[i] !== undefined) {
        Chip({
          text: `${duration(this.store.legs[i].duration)} · ${distanceText(this.store.legs[i].distance)}`,
          icon: modeIconOf(this.store.trip.mode), fg: ORANGE_D, bg: ORANGE_T, chipHeight: 24, textSize: 11
        })
      }
    }
    .width('100%')
    .height(40)
  }

  /** 站点：时间胶囊（点开调时间）+ 玻璃卡（缩略图、序号、游玩时长、打卡数） */
  @Builder
  stopNode(s: TripStop, i: number) {
    Row() {
      Column({ space: 4 }) {
        Text(hm(s.arrive)).fontSize(13).fontWeight(FontWeight.Bolder).fontColor(BLUE)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(12).backgroundColor(BLUE_T)
        Text(`离开 ${hm(s.depart).replace('次日 ', '次日')}`).fontSize(10).fontColor(INK3).margin({ left: 4 })
          .maxLines(1).minFontSize(8).maxFontSize(10).width(66)
      }
      .width(70)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => this.openTime(s.uid))
      .id(`time${i + 1}`)

      Column() {
      GlassCard({ radius: 20, pad: 10, alpha: 0.8 }) {
        Column({ space: 8 }) {
          Row({ space: 10 }) {
            this.thumb(s, i)
            Column({ space: 6 }) {
              Text(s.name).fontSize(16).fontWeight(FontWeight.Bolder).fontColor(INK).maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Row({ space: 6 }) {
                Chip({ text: `玩 ${duration(s.stayMinutes())}`, icon: $r('sys.symbol.timer'), fg: PURPLE_D,
                  bg: PURPLE_T, chipHeight: 22, textSize: 11, onTap: () => this.openTime(s.uid) })
                if (s.photos.length > 0) {
                  Chip({ text: `${s.photos.length} 张`, icon: $r('sys.symbol.camera'), fg: PINK_D, bg: PINK_T,
                    chipHeight: 22, textSize: 11 })
                } else {
                  Chip({ text: '未打卡', fg: INK3, bg: GRAY_T, chipHeight: 22, textSize: 11 })
                }
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor(['#B6BBCB'])
          }
          .width('100%')

          if (this.store.issueOf(i).length > 0) {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.info_circle')).fontSize(13).fontColor([RED])
              Text(this.store.issueOf(i)).fontSize(11).fontWeight(FontWeight.Bold).fontColor(RED).layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .borderRadius(10)
            .backgroundColor(RED_T)
          }
        }
      }
      }
      .layoutWeight(1)
      .onClick(() => this.pathStack.pushPathByName('stop', s.uid))
      .id(`planStop${i + 1}`)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  /** 缩略图：有打卡照片用第一张，否则渐变块 + 序号 */
  @Builder
  thumb(s: TripStop, i: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (s.photos.length > 0) {
        Image(s.photos[0].localUri).width(58).height(58).objectFit(ImageFit.Cover).borderRadius(14)
      } else {
        Stack() {
          SymbolGlyph($r('sys.symbol.building')).fontSize(24).fontColor(['rgba(255,255,255,0.9)'])
        }
        .width(58)
        .height(58)
        .borderRadius(14)
        .linearGradient({ angle: 135, colors: [['#8FB6FF', 0], ['#A99BFF', 1]] })
      }
      StopBadge({ label: `${i + 1}`, tint: BLUE, badgeSize: 20 })
        .margin({ left: 4, top: 4 })
        .border({ width: 1.5, color: '#FFFFFF', radius: 10 })
    }
    .width(58)
    .height(58)
  }

  @Builder
  endNode() {
    Row() {
      Column().width(70)
      Column().width(2).height(24).backgroundColor('rgba(20,24,43,0.12)').margin({ left: 12, right: 14 })
    }
    .width('100%')
    Row() {
      this.timeCol(() => hm(this.store.endMinute()), INK2, 'rgba(255,255,255,0.85)')
      Chip({ text: `行程结束 · 共 ${duration(this.store.totalMinutes())}`, icon: $r('sys.symbol.checkmark'),
        fg: INK2, bg: 'rgba(255,255,255,0.85)', chipHeight: 30, textSize: 12 })
    }
    .width('100%')
  }
}
