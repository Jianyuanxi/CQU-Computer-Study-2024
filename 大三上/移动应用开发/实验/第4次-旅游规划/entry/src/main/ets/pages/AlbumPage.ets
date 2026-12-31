/**
 * 相册 Tab：打卡照片按景点或按时间归档；粉色悬浮按钮选一站拍照打卡。
 * PhotoViewerPage：全屏看大图，左右滑动切换（Navigation 子页面，参数 "uid|下标"，uid 为空表示全部照片）。
 */
import { LengthMetrics, window } from '@kit.ArkUI';
import { TripStore } from '../service/TripStore';
import { checkinAt } from '../service/Checkin';
import { CheckinPhoto, TripStop } from '../model/TripModels';
import { stamp } from '../common/TimeUtil';
import { bottomInset, topInset } from '../common/SafeArea';
import { BlobBg, Chip, EmptyHint, GlassCard, StopBadge } from '../components/Widgets';
import { BLUE, BLUE_T, GRAD_PINK, GRAY_T, INK, INK2, INK3, PINK, PINK_D, PINK_T } from '../common/Theme';

/** 按时间视图里的一张照片 */
class TimedPhoto {
  photo: CheckinPhoto = new CheckinPhoto();
  stopNo: number = 0;
  stopName: string = '';
}

@ComponentV2
export struct AlbumView {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local store: TripStore = TripStore.get();
  /** 0 按景点，1 按时间 */
  @Local seg: number = 0;
  @Local showPicker: boolean = false;

  private groups(): TripStop[] {
    return this.store.trip.stops.filter((s: TripStop) => s.photos.length > 0);
  }

  private timed(): TimedPhoto[] {
    const out: TimedPhoto[] = [];
    this.store.trip.stops.forEach((s: TripStop, i: number) => {
      s.photos.forEach((p: CheckinPhoto) => {
        const t: TimedPhoto = new TimedPhoto();
        t.photo = p;
        t.stopNo = i + 1;
        t.stopName = s.name;
        out.push(t);
      });
    });
    return out.sort((a: TimedPhoto, b: TimedPhoto) => b.photo.takenAt - a.photo.takenAt);
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      BlobBg()
      Scroll() {
        Column({ space: 14 }) {
          this.header()
          if (this.store.photoCount() === 0) {
            EmptyHint({
              icon: $r('sys.symbol.picture'), title: '还没有打卡照片', sub: '点右下角相机，选一站拍照打卡',
              fg: PINK_D, bg: PINK_T
            })
          } else if (this.seg === 0) {
            ForEach(this.groups(), (s: TripStop) => {
              this.section(s)
            }, (s: TripStop) => `${s.uid}-${s.photos.length}`)
          } else {
            GlassCard({ radius: 20, pad: 10, alpha: 0.8 }) {
              this.grid(() => this.timed())
            }
          }
        }
        .padding({ left: 16, right: 16, bottom: bottomInset(this.avoid) + 110 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)

      // 粉色悬浮打卡按钮（打卡照片同类同色）
      Stack() {
        SymbolGlyph($r('sys.symbol.camera_fill')).fontSize(24).fontColor(['#FFFFFF'])
      }
      .width(58)
      .height(58)
      .borderRadius(29)
      .linearGradient({ angle: 135, colors: GRAD_PINK })
      .shadow({ radius: 18, color: 'rgba(255,77,141,0.40)', offsetY: 6 })
      .margin({ right: 18, bottom: bottomInset(this.avoid) + 96 })
      .onClick(() => {
        if (this.store.trip.stops.length === 0) {
          this.getUIContext().getPromptAction().showToast({ message: '先在路线页添加终点', duration: 2000 });
          return;
        }
        this.showPicker = true;
      })
      .bindSheet(this.showPicker, this.stopPicker(), {
        height: SheetSize.FIT_CONTENT,
        dragBar: true,
        showClose: false,
        backgroundColor: '#F3F5FA',
        onDisappear: () => {
          this.showPicker = false;
        }
      })
      .id('fabCheckin')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  header() {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        Text('相册').fontSize(28).fontWeight(FontWeight.Bolder).fontColor(INK)
        Chip({ text: `${this.store.photoCount()} 张`, icon: $r('sys.symbol.camera'), fg: PINK_D, bg: PINK_T })
        Chip({ text: `${this.store.checkedStops()}/${this.store.trip.stops.length} 站已打卡`, fg: INK2,
          bg: 'rgba(255,255,255,0.8)' })
      }
      .width('100%')

      Row({ space: 3 }) {
        this.segItem(0, '按景点')
        this.segItem(1, '按时间')
      }
      .width('100%')
      .padding(3)
      .borderRadius(14)
      .backgroundColor('rgba(255,255,255,0.6)')
    }
    .width('100%')
    .padding({ top: topInset(this.avoid) + 10 })
  }

  @Builder
  segItem(i: number, label: string) {
    Text(label)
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
        this.seg = i;
      })
      .id(i === 0 ? 'segByStop' : 'segByTime')
  }

  /** 一个景点的照片：标题行 + 三列网格 */
  @Builder
  section(s: TripStop) {
    GlassCard({ radius: 20, pad: 12, alpha: 0.8 }) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          StopBadge({ label: `${this.store.indexOf(s.uid) + 1}`, tint: BLUE, badgeSize: 22 })
          Text(s.name).fontSize(16).fontWeight(FontWeight.Bolder).fontColor(INK).layoutWeight(1).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Chip({ text: `${s.photos.length} 张`, icon: $r('sys.symbol.camera'), fg: PINK_D, bg: PINK_T })
        }
        .width('100%')
        .onClick(() => this.pathStack.pushPathByName('stop', s.uid))

        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
          ForEach(s.photos, (ph: CheckinPhoto, i: number) => {
            Image(ph.localUri)
              .width('32%')
              .aspectRatio(1)
              .objectFit(ImageFit.Cover)
              .borderRadius(12)
              .onClick(() => this.pathStack.pushPathByName('viewer', `${s.uid}|${i}`))
          }, (ph: CheckinPhoto) => `${ph.id}`)
        }
        .width('100%')
      }
    }
  }

  /** 按时间排列的网格。列表传取值函数，新拍的照片能立刻出现 */
  @Builder
  grid(list: () => TimedPhoto[]) {
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
      ForEach(list(), (t: TimedPhoto, i: number) => {
        Stack({ alignContent: Alignment.BottomStart }) {
          Image(t.photo.localUri).width('100%').height('100%').objectFit(ImageFit.Cover)
          Text(`${t.stopNo} · ${stamp(t.photo.takenAt).substring(6)}`).fontSize(10).fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF').padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8)
            .backgroundColor('rgba(0,0,0,0.38)').margin(5)
        }
        .width('32%')
        .aspectRatio(1)
        .borderRadius(12)
        .clip(true)
        .onClick(() => this.pathStack.pushPathByName('viewer', `|${i}`))
      }, (t: TimedPhoto) => `${t.photo.id}`)
    }
    .width('100%')
  }

  /** 选一站打卡 */
  @Builder
  stopPicker() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('在哪一站打卡？').fontSize(19).fontWeight(FontWeight.Bolder).fontColor(INK).layoutWeight(1)
        Chip({ text: '拍照后存入相册', icon: $r('sys.symbol.camera'), fg: PINK_D, bg: PINK_T })
      }
      .width('100%')
      ForEach(this.store.trip.stops, (s: TripStop, i: number) => {
        Row({ space: 10 }) {
          StopBadge({ label: `${i + 1}`, tint: BLUE, badgeSize: 24 })
          Text(s.name).fontSize(15).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (s.photos.length > 0) {
            Chip({ text: `${s.photos.length} 张`, fg: PINK_D, bg: PINK_T })
          } else {
            Chip({ text: '未打卡', fg: INK3, bg: GRAY_T })
          }
        }
        .width('100%')
        .height(52)
        .padding({ left: 12, right: 12 })
        .borderRadius(16)
        .backgroundColor('#FFFFFF')
        .onClick(() => {
          this.showPicker = false;
          checkinAt(this.getUIContext(), s.uid, this.pathStack);
        })
        .id(`pick${i + 1}`)
      }, (s: TripStop) => s.uid)
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 6, bottom: 24 })
  }
}

/** 全屏看大图：黑底，左右滑动，顶部写景点与拍摄时间 */
@ComponentV2
export struct PhotoViewerPage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  /** "uid|下标"；uid 为空 = 全部照片按时间倒序 */
  @Param arg: string = '|0';
  @Local store: TripStore = TripStore.get();
  @Local list: CheckinPhoto[] = [];
  @Local index: number = 0;

  aboutToAppear(): void {
    const parts: string[] = this.arg.split('|');
    const uid: string = parts[0];
    this.index = Number(parts[1] ?? '0');
    if (uid.length > 0) {
      this.list = this.store.findStop(uid)?.photos ?? [];
    } else {
      const all: CheckinPhoto[] = [];
      this.store.trip.stops.forEach((s: TripStop) => s.photos.forEach((p: CheckinPhoto) => all.push(p)));
      this.list = all.sort((a: CheckinPhoto, b: CheckinPhoto) => b.takenAt - a.takenAt);
    }
    this.statusBar('#FFFFFF');
  }

  aboutToDisappear(): void {
    this.statusBar('#14182B');
  }

  private statusBar(color: string): void {
    window.getLastWindow(this.getUIContext().getHostContext()!).then((w: window.Window) => {
      w.setWindowSystemBarProperties({ statusBarContentColor: color });
    }).catch(() => {});
  }

  private titleOf(p: CheckinPhoto): string {
    const i: number = this.store.indexOf(p.stopUid);
    return i >= 0 ? `第 ${i + 1} 站 · ${this.store.trip.stops[i].name}` : '';
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        Swiper() {
          ForEach(this.list, (ph: CheckinPhoto) => {
            Image(ph.localUri).width('100%').height('100%').objectFit(ImageFit.Contain)
          }, (ph: CheckinPhoto) => `${ph.id}`)
        }
        .index(this.index)
        .loop(false)
        .indicator(false)
        .width('100%')
        .height('100%')
        .onChange((i: number) => {
          this.index = i;
        })

        Row({ space: 10 }) {
          Stack() {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(20).fontColor(['#FFFFFF'])
          }
          .width(40).height(40).borderRadius(20).backgroundColor('rgba(255,255,255,0.18)')
          .onClick(() => this.pathStack.pop())

          if (this.index < this.list.length) {
            Column({ space: 4 }) {
              Text(this.titleOf(this.list[this.index])).fontSize(15).fontColor('#FFFFFF')
                .fontWeight(FontWeight.Bold).maxLines(1)
              Text(stamp(this.list[this.index].takenAt)).fontSize(11).fontColor('#FFFFFF')
                .padding({ left: 8, right: 8, top: 2, bottom: 2 }).borderRadius(10)
                .backgroundColor('rgba(255,255,255,0.16)')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Text(`${this.index + 1}/${this.list.length}`).fontSize(13).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
              .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(12).backgroundColor(PINK)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: topInset(this.avoid) + 8 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#000000')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .hideTitleBar(true)
    .backgroundColor('#000000')
  }
}
