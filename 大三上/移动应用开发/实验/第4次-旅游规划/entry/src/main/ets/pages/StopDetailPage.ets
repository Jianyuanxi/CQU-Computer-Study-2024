/**
 * 景点详情（携程式）：头图（打卡照片轮播）、评分/类型/距离、开放时间、到达离开、游玩时长、
 * 地址、简介、到其他地点的距离、我的打卡；底栏拍照打卡。
 */
import { window } from '@kit.ArkUI';
import { map } from '@kit.MapKit';
import { TripStore } from '../service/TripStore';
import { checkinAt } from '../service/Checkin';
import { PlaceDetail, PlaceService } from '../service/PlaceService';
import { CheckinPhoto, LatLngPoint, TripLeg, TripStop } from '../model/TripModels';
import { modeName } from '../common/Geo';
import { distanceText, duration, hm, stamp } from '../common/TimeUtil';
import { bottomInset, topInset } from '../common/SafeArea';
import { MaterialHelper } from '../common/Material';
import { Chip, GlassCard, GradButton, RoundButton, SecHead, StopBadge } from '../components/Widgets';
import { TimeSheet } from '../components/TimeSheet';
import {
  BLUE, BLUE_D, BLUE_T, CYAN, CYAN_T, GRAD_PINK, GRAY_T, GREEN, GREEN_D, GREEN_T, GROUND, INK, INK2, INK3, LINE,
  ORANGE_D, ORANGE_T, PINK_D, PINK_T, PURPLE_D, PURPLE_T, RED, RED_T
} from '../common/Theme';

/** 距离表中的一行 */
class DistRow {
  label: string = '';
  isStart: boolean = false;
  name: string = '';
  straight: number = 0;
  /** 相邻两站的道路距离，非相邻为 -1 */
  road: number = -1;
  roadMinutes: number = 0;
}

@ComponentV2
export struct StopDetailPage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Param uid: string = '';
  @Local store: TripStore = TripStore.get();
  @Local detail: PlaceDetail = new PlaceDetail();
  @Local loaded: boolean = false;
  @Local heroIndex: number = 0;
  @Local showSheet: boolean = false;

  aboutToAppear(): void {
    const s: TripStop | undefined = this.stop();
    if (s !== undefined) {
      PlaceService.detail(s.name, s.lat, s.lng).then((d: PlaceDetail) => {
        this.detail = d;
        this.loaded = true;
      });
    }
  }

  private stop(): TripStop | undefined {
    return this.store.findStop(this.uid);
  }

  private index(): number {
    return this.store.indexOf(this.uid);
  }

  /** 离我（当前定位）多远；没有定位时离起点多远 */
  private distFromMe(s: TripStop): string {
    let ref: LatLngPoint | undefined = this.store.myLoc;
    if (ref === undefined && this.store.trip.start !== undefined) {
      ref = { latitude: this.store.trip.start.lat, longitude: this.store.trip.start.lng };
    }
    if (ref === undefined) {
      return '';
    }
    const d: number = map.calculateDistance(ref, { latitude: s.lat, longitude: s.lng });
    return `${this.store.myLoc !== undefined ? '距我' : '距起点'} ${distanceText(d)}`;
  }

  /** 简介：有 POI 简介用简介，否则按行程数据拼一段说明 */
  private introText(s: TripStop): string {
    if (this.detail.intro.length > 0) {
      return this.detail.intro;
    }
    const i: number = this.index();
    return `「${s.name}」是本次行程的第 ${i + 1} 站，计划 ${hm(s.arrive)} 到达，游玩 ${duration(s.stayMinutes())}，` +
      `${hm(s.depart)} 出发前往${i < this.store.trip.stops.length - 1 ? '下一站' : '结束行程'}。到达后可以拍照打卡，照片会自动存进系统相册并归到这一站。`;
  }

  private confirmDeletePhoto(ph: CheckinPhoto): void {
    this.getUIContext().showAlertDialog({
      title: '删除这张打卡照片？',
      message: '只删除行程中的记录，系统相册里的原图保留。',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除', fontColor: RED, action: () => {
          this.store.deletePhoto(this.uid, ph.id);
        }
      }
    });
  }

  private confirmDeleteStop(): void {
    this.getUIContext().showAlertDialog({
      title: '删除这个终点？',
      message: '该点的打卡记录也会一起删除。',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除', fontColor: RED, action: () => {
          this.store.removeStop(this.uid);
          this.pathStack.pop();
        }
      }
    });
  }

  /** 到起点和其他各站的距离：直线距离 + 相邻站的道路距离 */
  private distRows(): DistRow[] {
    const s: TripStop | undefined = this.stop();
    const out: DistRow[] = [];
    if (s === undefined) {
      return out;
    }
    const idx: number = this.index();
    const all: TripStop[] = [];
    const labels: string[] = [];
    if (this.store.trip.start !== undefined) {
      all.push(this.store.trip.start);
      labels.push('起');
    }
    this.store.trip.stops.forEach((x: TripStop, i: number) => {
      all.push(x);
      labels.push(`${i + 1}`);
    });
    all.forEach((o: TripStop, k: number) => {
      if (o.uid === s.uid) {
        return;
      }
      const r: DistRow = new DistRow();
      r.label = labels[k];
      r.isStart = labels[k] === '起';
      r.name = o.name;
      r.straight = map.calculateDistance({ latitude: s.lat, longitude: s.lng }, { latitude: o.lat, longitude: o.lng });
      const oi: number = this.store.indexOf(o.uid);
      // 上一站（或起点）→ 本站：legs[idx]；本站 → 下一站：legs[idx+1]
      const prevIsO: boolean = (idx === 0 && o === this.store.trip.start) || (oi >= 0 && oi === idx - 1);
      const nextIsO: boolean = oi >= 0 && oi === idx + 1;
      const leg: TripLeg | undefined = prevIsO ? this.store.legs[idx] : (nextIsO ? this.store.legs[idx + 1] : undefined);
      if (leg !== undefined) {
        r.road = leg.distance;
        r.roadMinutes = leg.duration;
      }
      out.push(r);
    });
    return out;
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        if (this.stop() !== undefined) {
          Scroll() {
            Column() {
              this.hero(this.stop()!)
              Column({ space: 12 }) {
                this.titleCard(this.stop()!)
                this.timeTiles(this.stop()!)
                this.addressCard()
                this.introCard(this.stop()!)
                this.distanceCard()
                this.photoCard(this.stop()!)
                this.manageRow()
              }
              .padding({ left: 14, right: 14, bottom: bottomInset(this.avoid) + 96 })
              .margin({ top: -26 })
            }
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.Top)

          this.topBar()
          this.bottomBar(this.stop()!)
        } else {
          Column({ space: 12 }) {
            Chip({ text: '该地点已删除', fg: INK3, bg: GRAY_T, chipHeight: 32 })
            GradButton({ label: '返回', onTap: () => this.pathStack.pop() }).width(160)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(GROUND)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .bindSheet(this.showSheet, this.timeSheetContent(), {
        height: SheetSize.FIT_CONTENT,
        dragBar: true,
        showClose: false,
        backgroundColor: '#F3F5FA',
        onDisappear: () => {
          this.showSheet = false;
        }
      })
    }
    .hideTitleBar(true)
    .backgroundColor(GROUND)
  }

  @Builder
  timeSheetContent() {
    Column() {
      TimeSheet({ uid: this.uid, onClose: () => {
        this.showSheet = false;
      } })
    }
  }

  /** 头图：有打卡照片就轮播照片，否则蓝紫渐变 + 建筑图标 */
  @Builder
  hero(s: TripStop) {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (s.photos.length > 0) {
        Swiper() {
          ForEach(s.photos, (ph: CheckinPhoto) => {
            Image(ph.localUri).width('100%').height('100%').objectFit(ImageFit.Cover)
          }, (ph: CheckinPhoto) => `${ph.id}`)
        }
        .width('100%')
        .height('100%')
        .loop(false)
        .indicator(false)
        .onChange((i: number) => {
          this.heroIndex = i;
        })
        Text(`${Math.min(this.heroIndex + 1, s.photos.length)}/${s.photos.length}`).fontSize(12)
          .fontWeight(FontWeight.Bold).fontColor('#FFFFFF').padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(12).backgroundColor('rgba(0,0,0,0.4)').margin({ right: 16, bottom: 40 })
      } else {
        Stack() {
          SymbolGlyph($r('sys.symbol.building')).fontSize(72).fontColor(['rgba(255,255,255,0.55)'])
        }
        .width('100%')
        .height('100%')
        .linearGradient({ angle: 150, colors: [['#5B8CFF', 0], ['#7A6BFF', 0.55], ['#C084FC', 1]] })
        Chip({ text: '打卡后这里显示你的照片', icon: $r('sys.symbol.camera'), fg: '#FFFFFF',
          bg: 'rgba(255,255,255,0.22)' }).margin({ right: 16, bottom: 40 })
      }
    }
    .width('100%')
    .height(300)
  }

  /** 悬浮顶栏：返回 + 站序胶囊 + 定位到地图 */
  @Builder
  topBar() {
    Row({ space: 10 }) {
      RoundButton({ icon: $r('sys.symbol.chevron_left'), btnSize: 40, onTap: () => this.pathStack.pop() })
      Blank()
      if (this.index() >= 0) {
        Chip({ text: `攻略第 ${this.index() + 1} 站`, icon: $r('sys.symbol.flag'), fg: BLUE_D,
          bg: 'rgba(255,255,255,0.88)', chipHeight: 32, textSize: 13 })
      }
      RoundButton({ icon: $r('sys.symbol.location_up'), tint: BLUE, btnSize: 40, onTap: () => {
        const s: TripStop | undefined = this.stop();
        if (s !== undefined) {
          this.store.focus = { latitude: s.lat, longitude: s.lng };
          this.pathStack.clear();
        }
      } }).id('btnShowOnMap')
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: topInset(this.avoid) + 6 })
    .position({ left: 0, top: 0 })
  }

  /** 标题卡：序号 + 名称 + 评分/类型/距离胶囊 + 冲突提示 */
  @Builder
  titleCard(s: TripStop) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        StopBadge({ label: `${this.index() + 1}`, tint: BLUE, badgeSize: 26 })
        Text(s.name).fontSize(22).fontWeight(FontWeight.Bolder).fontColor(INK).layoutWeight(1).maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        if (this.detail.rating > 0) {
          Chip({ text: `${this.detail.rating.toFixed(1)} 分`, icon: $r('sys.symbol.star'), fg: ORANGE_D, bg: ORANGE_T })
            .margin({ right: 6, bottom: 6 })
        }
        if (this.detail.category.length > 0) {
          Chip({ text: this.detail.category, fg: INK2, bg: GRAY_T }).margin({ right: 6, bottom: 6 })
        }
        if (this.distFromMe(s).length > 0) {
          Chip({ text: this.distFromMe(s), icon: $r('sys.symbol.ruler'), fg: CYAN, bg: CYAN_T })
            .margin({ right: 6, bottom: 6 })
        }
        if (!this.loaded) {
          Chip({ text: '正在获取景点信息…', fg: INK3, bg: GRAY_T }).margin({ right: 6, bottom: 6 })
        }
      }
      .width('100%')

      if (this.store.issueOf(this.index()).length > 0) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.info_circle')).fontSize(14).fontColor([RED])
          Text(`时间冲突：${this.store.issueOf(this.index())}`).fontSize(12).fontWeight(FontWeight.Bold).fontColor(RED)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .borderRadius(12)
        .backgroundColor(RED_T)
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(24)
    .backgroundColor('#FFFFFF')
    .shadow({ radius: 20, color: 'rgba(30,45,90,0.10)', offsetY: 4 })
  }

  /** 三个色块：开放时间（绿）、到达离开（蓝）、游玩（紫）；后两个点开调时间 */
  @Builder
  timeTiles(s: TripStop) {
    Row({ space: 8 }) {
      this.tile($r('sys.symbol.door_service'), '开放',
        () => this.detail.openText.length > 0 ? this.detail.openText : '以现场为准', GREEN_D, GREEN_T, 'tileOpen', () => {})
      this.tile($r('sys.symbol.clock'), '到达 · 离开', () => `${hm(s.arrive)}–${hm(s.depart)}`, BLUE_D, BLUE_T, 'tileTime',
        () => {
          this.showSheet = true;
        })
      this.tile($r('sys.symbol.timer'), '游玩', () => duration(s.stayMinutes()), PURPLE_D, PURPLE_T, 'tileStay', () => {
        this.showSheet = true;
      })
    }
    .width('100%')
  }

  /** 信息色块。数值传取值函数，改时间或详情加载完能重画 */
  @Builder
  tile(icon: Resource, label: string, value: () => string, fg: ResourceColor, bg: ResourceColor, id: string,
    onTap: () => void) {
    Column({ space: 4 }) {
      Row({ space: 4 }) {
        SymbolGlyph(icon).fontSize(13).fontColor([fg])
        Text(label).fontSize(11).fontWeight(FontWeight.Bold).fontColor(fg)
      }
      Text(value()).fontSize(14).fontWeight(FontWeight.Bolder).fontColor(INK).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(70)
    .padding({ left: 10, right: 8 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .borderRadius(18)
    .backgroundColor(bg)
    .onClick(onTap)
    .id(id)
  }

  @Builder
  addressCard() {
    Row({ space: 10 }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.mappin_and_rectangle')).fontSize(18).fontColor([CYAN])
      }
      .width(36).height(36).borderRadius(12).backgroundColor(CYAN_T)
      Column({ space: 3 }) {
        Text(this.detail.address.length > 0 ? this.detail.address : `${this.stop()?.lat.toFixed(5)}, ${this.stop()?.lng.toFixed(5)}`)
          .fontSize(14).fontWeight(FontWeight.Bold).fontColor(INK).maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.detail.phone.length > 0) {
          Chip({ text: this.detail.phone, fg: INK2, bg: GRAY_T, chipHeight: 22, textSize: 11 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding(14)
    .borderRadius(20)
    .backgroundColor('#FFFFFF')
  }

  @Builder
  introCard(s: TripStop) {
    Column({ space: 10 }) {
      SecHead({ title: '简介', icon: $r('sys.symbol.info_circle'), fg: BLUE, bg: BLUE_T })
      Text(this.introText(s)).fontSize(14).fontColor(INK2).lineHeight(22)
        .padding(12).borderRadius(14).backgroundColor('#F6F8FC').width('100%')
    }
    .width('100%')
    .padding(14)
    .borderRadius(20)
    .backgroundColor('#FFFFFF')
  }

  @Builder
  distanceCard() {
    Column({ space: 4 }) {
      SecHead({ title: '到其他地点的距离', icon: $r('sys.symbol.ruler'), fg: CYAN, bg: CYAN_T })
        .margin({ bottom: 6 })
      ForEach(this.distRows(), (r: DistRow) => {
        Row({ space: 10 }) {
          StopBadge({ label: r.label, tint: r.isStart ? GREEN : BLUE, badgeSize: 24 })
          Text(r.name).fontSize(14).fontColor(INK).layoutWeight(1).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Column({ space: 3 }) {
            Chip({ text: `直线 ${distanceText(r.straight)}`, fg: CYAN, bg: CYAN_T, chipHeight: 22, textSize: 11 })
            if (r.road >= 0) {
              Chip({ text: `${modeName(this.store.trip.mode)} ${distanceText(r.road)} · ${duration(r.roadMinutes)}`,
                fg: ORANGE_D, bg: ORANGE_T, chipHeight: 22, textSize: 11 })
            }
          }
          .alignItems(HorizontalAlign.End)
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
        .border({ width: { top: 0.5 }, color: LINE })
      }, (r: DistRow) => `${r.label}-${r.name}-${r.straight}-${r.road}`)
      if (this.distRows().length === 0) {
        Chip({ text: '行程中还没有其他地点', fg: INK3, bg: GRAY_T })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(20)
    .backgroundColor('#FFFFFF')
    .id('distanceCard')
  }

  @Builder
  photoCard(s: TripStop) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        SecHead({ title: '我的打卡', icon: $r('sys.symbol.camera'), fg: PINK_D, bg: PINK_T }).layoutWeight(1)
        Chip({ text: `${s.photos.length} 张`, fg: PINK_D, bg: PINK_T }).id('photoCount')
      }
      .width('100%')

      if (s.photos.length > 0) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(s.photos, (ph: CheckinPhoto, i: number) => {
              Stack({ alignContent: Alignment.BottomStart }) {
                Image(ph.localUri).width('100%').height('100%').objectFit(ImageFit.Cover)
                Text(stamp(ph.takenAt).substring(6)).fontSize(10).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8)
                  .backgroundColor('rgba(0,0,0,0.38)').margin(5)
              }
              .width(96)
              .height(96)
              .borderRadius(14)
              .clip(true)
              .onClick(() => this.pathStack.pushPathByName('viewer', `${s.uid}|${i}`))
              .gesture(LongPressGesture().onAction(() => this.confirmDeletePhoto(ph)))
            }, (ph: CheckinPhoto) => `${ph.id}`)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        Chip({ text: '点照片看大图，长按删除', fg: INK3, bg: GRAY_T, chipHeight: 22, textSize: 11 })
      } else {
        Chip({ text: '到达后拍一张，留下这一站的足迹', fg: INK3, bg: GRAY_T, chipHeight: 28 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(20)
    .backgroundColor('#FFFFFF')
  }

  @Builder
  manageRow() {
    Row({ space: 8 }) {
      this.manageBtn('上移', $r('sys.symbol.chevron_left'), () => this.index() > 0, INK2, GRAY_T, 'btnMoveUp',
        () => this.store.moveStop(this.index(), -1))
      this.manageBtn('下移', $r('sys.symbol.chevron_right'), () => this.index() < this.store.trip.stops.length - 1,
        INK2, GRAY_T, 'btnMoveDown', () => this.store.moveStop(this.index(), 1))
      this.manageBtn('删除', $r('sys.symbol.trash'), () => true, RED, RED_T, 'btnDeleteStop', () => this.confirmDeleteStop())
    }
    .width('100%')
  }

  @Builder
  manageBtn(label: string, icon: Resource, canTap: () => boolean, fg: ResourceColor, bg: ResourceColor, id: string,
    onTap: () => void) {
    Row({ space: 4 }) {
      SymbolGlyph(icon).fontSize(15).fontColor([fg])
      Text(label).fontSize(14).fontWeight(FontWeight.Bold).fontColor(fg)
    }
    .layoutWeight(1)
    .height(42)
    .justifyContent(FlexAlign.Center)
    .borderRadius(21)
    .backgroundColor(bg)
    .opacity(canTap() ? 1 : 0.4)
    .onClick(() => {
      if (canTap()) {
        onTap();
      }
    })
    .id(id)
  }

  /** 底栏（玻璃）：调时间 + 粉色拍照打卡 */
  @Builder
  bottomBar(s: TripStop) {
    Row({ space: 10 }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.clock')).fontSize(20).fontColor([BLUE])
      }
      .width(48)
      .height(48)
      .borderRadius(24)
      .backgroundColor(BLUE_T)
      .onClick(() => {
        this.showSheet = true;
      })
      .id('btnTime')

      Column() {
        GradButton({ label: s.photos.length > 0 ? `拍照打卡 · 已 ${s.photos.length} 张` : '拍照打卡',
          icon: $r('sys.symbol.camera_fill'), colors: GRAD_PINK, btnHeight: 48,
          onTap: () => checkinAt(this.getUIContext(), this.uid, this.pathStack) })
      }
      .layoutWeight(1)
      .id('btnCheckin')
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: bottomInset(this.avoid) + 10 })
    .systemMaterial(MaterialHelper.panel())
    .backgroundColor(MaterialHelper.fallbackBg(0.86))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: { top: 1 }, color: 'rgba(255,255,255,0.9)' })
  }
}
