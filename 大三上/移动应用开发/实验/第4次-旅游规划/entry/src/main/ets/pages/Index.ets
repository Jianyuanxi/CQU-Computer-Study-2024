/**
 * 首页（方案五 · 高德 × 携程）：底部悬浮玻璃 Tab 切换四个页面，每页只做一件事。
 *   路线：全屏地图 + 起点/终点面板，看清怎么走、多远、要多久（本文件）
 *   攻略：排时间，几点到、玩多久、几点走（PlanPage）
 *   相册：按景点归档的打卡照片（AlbumPage）
 *   统计：时间构成与各站对比图表（StatsPage）
 * 景点详情、搜索、相机、行程列表、看大图用 Navigation 子页面。
 */
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { MapComponent, map, mapCommon } from '@kit.MapKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AsyncCallback, BusinessError } from '@kit.BasicServicesKit';
import { ColorMetrics, LengthMetrics } from '@kit.ArkUI';
import { HdsSnackBar, SnackBarIconType,
  SnackBarOperationType } from '@kit.UIDesignKit';
import { TripStore } from '../service/TripStore';
import { LocationService } from '../service/LocationService';
import { PermissionResult, PermissionService } from '../service/PermissionService';
import { PlaceService } from '../service/PlaceService';
import { TravelMode, TripLeg, TripStop, LatLngPoint } from '../model/TripModels';
import { modeName } from '../common/Geo';
import { distanceText, duration, durationShort } from '../common/TimeUtil';
import { bottomInset, topInset } from '../common/SafeArea';
import { MaterialHelper } from '../common/Material';
import { Chip, GlassCard, GradButton, StopBadge } from '../components/Widgets';
import {
  BLUE, BLUE_D, BLUE_T, CYAN, CYAN_T, GRAY_T, GREEN, GREEN_D, GREEN_T, INK, INK2, INK3, LINE, ORANGE, ORANGE_D,
  ORANGE_T, PINK, PINK_D, PINK_T, RED, RED_T, ROUTE_ARGB, ROUTE_LIGHT_ARGB, GRAD_MAIN
} from '../common/Theme';
import { StopDetailPage } from './StopDetailPage';
import { PlanView } from './PlanPage';
import { AlbumView, PhotoViewerPage } from './AlbumPage';
import { StatsView } from './StatsPage';
import { TripsPage } from './TripsPage';
import { SearchPlacePage } from './SearchPlacePage';
import { CameraPage } from './CameraPage';

const TAG: string = 'Index';
/** 默认视野：杭州西湖（没有定位时使用） */
const DEFAULT_CENTER: mapCommon.LatLng = { latitude: 30.2489, longitude: 120.1500 };
const START_TAG: string = '__start__';
/** 悬浮 Tab 栏占用的高度（不含底部导航条），面板摆在它上方 */
const TAB_SPACE: number = 80;

/** 地图上临时选中的点 */
@ObservedV2
class PickedPlace {
  @Trace name: string = '';
  @Trace lat: number = 0;
  @Trace lng: number = 0;
  @Trace resolving: boolean = true;
}

/** 出行方式对应的线性图标 */
function modeIcon(m: TravelMode): Resource {
  if (m === TravelMode.BIKE) {
    return $r('sys.symbol.bicycle');
  }
  if (m === TravelMode.DRIVE) {
    return $r('sys.symbol.car');
  }
  return $r('sys.symbol.figure_walk');
}

@Entry
@ComponentV2
struct Index {
  @Provider('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local store: TripStore = TripStore.get();
  /** 权限流程已结束（无论是否授予），之后才创建地图 */
  @Local permChecked: boolean = false;
  @Local locationGranted: boolean = false;
  @Local picked: PickedPlace | undefined = undefined;
  @Local myLoc: LatLngPoint | undefined = undefined;
  /** 底部面板实测高度（vp），地图留白和右侧按钮位置跟着它走 */
  @Local panelH: number = 220;
  /** 路线面板收起：只留一行摘要，让出地图视野 */
  @Local panelFolded: boolean = false;
  private tabCtrl: TabsController = new TabsController();
  /** 当前底部 Tab（不能叫 tabIndex：与组件通用属性同名） */
  @Local curTab: number = 0;
  private snackBar: HdsSnackBar | undefined = undefined;

  private mapController: map.MapComponentController | undefined = undefined;
  private mapCallback: AsyncCallback<map.MapComponentController> =
    (err: BusinessError, ctrl: map.MapComponentController) => this.onMapReady(err, ctrl);
  private mapOptions: mapCommon.MapOptions = {
    position: { target: DEFAULT_CENTER, zoom: 13.5 },
    zoomControlsEnabled: false,
    myLocationControlsEnabled: false,
    compassControlsEnabled: false,
    scaleControlsEnabled: false
  };
  private myMarker: map.Marker | undefined = undefined;
  private pickedMarker: map.Marker | undefined = undefined;
  private firstFix: boolean = true;
  /** 点 POI 时地图也可能触发 mapClick，用这个时间戳去重 */
  private poiClickAt: number = 0;
  private drawGen: number = 0;

  // ===================== 地图标记的自定义外观（iconBuilder） =====================

  /** 目的地标记：蓝色序号圆点（目的地同类同色），有打卡照片时上方显示粉色照片数 */
  @Builder
  stopPinBuilder(no: number, photos: number) {
    Column() {
      if (photos > 0) {
        Row({ space: 2 }) {
          SymbolGlyph($r('sys.symbol.camera')).fontSize(11).fontColor(['#FFFFFF'])
          Text(`${photos}`).fontSize(11).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
        }
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        .borderRadius(10)
        .backgroundColor(PINK)
        .border({ width: 1.5, color: '#FFFFFF' })
        .margin({ bottom: 2 })
      }
      Text(`${no}`)
        .width(32)
        .height(32)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontWeight(FontWeight.Bolder)
        .fontColor('#FFFFFF')
        .borderRadius(16)
        .backgroundColor(BLUE)
        .border({ width: 3, color: '#FFFFFF' })
        .shadow({ radius: 6, color: 'rgba(0,0,0,0.25)', offsetY: 2 })
      Column().width(3).height(8).backgroundColor(BLUE)
    }
    .alignItems(HorizontalAlign.Center)
  }

  /** 路段中点的距离 · 耗时标签（橙色 = 路上） */
  @Builder
  legLabelBuilder(label: string) {
    Text(label)
      .fontSize(11)
      .fontWeight(FontWeight.Bold)
      .fontColor(ORANGE_D)
      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      .borderRadius(10)
      .backgroundColor('#FFFFFF')
      .border({ width: 1.5, color: ORANGE })
  }

  /** 起点标记（绿色） */
  @Builder
  startPinBuilder() {
    Column() {
      Text('起')
        .width(34)
        .height(34)
        .textAlign(TextAlign.Center)
        .fontSize(15)
        .fontWeight(FontWeight.Bolder)
        .fontColor('#FFFFFF')
        .borderRadius(17)
        .backgroundColor(GREEN)
        .border({ width: 3, color: '#FFFFFF' })
        .shadow({ radius: 6, color: 'rgba(0,0,0,0.25)', offsetY: 2 })
      Column().width(3).height(8).backgroundColor(GREEN)
    }
    .alignItems(HorizontalAlign.Center)
  }

  /** 自绘的「我的位置」蓝点（模拟器不支持系统我的位置图层） */
  @Builder
  myLocationBuilder() {
    Stack() {
      Circle().width(36).height(36).fill('rgba(47,123,255,0.18)')
      Circle().width(18).height(18).fill(BLUE).stroke('#FFFFFF').strokeWidth(3)
    }
    .width(36)
    .height(36)
  }

  /** 地图上刚点选、尚未加入行程的点 */
  @Builder
  pickedPinBuilder() {
    Column() {
      Stack() {
        SymbolGlyph($r('sys.symbol.plus')).fontSize(18).fontColor(['#FFFFFF'])
      }
      .width(32).height(32).borderRadius(16)
      .linearGradient({ angle: 135, colors: [[BLUE, 0], ['#6A5CFF', 1]] })
      .border({ width: 3, color: '#FFFFFF' })
      .shadow({ radius: 6, color: 'rgba(0,0,0,0.25)', offsetY: 2 })
      Column().width(3).height(8).backgroundColor('#6A5CFF')
    }
    .alignItems(HorizontalAlign.Center)
  }

  aboutToAppear(): void {
    const last: mapCommon.LatLng | undefined = LocationService.last();
    if (last !== undefined) {
      this.mapOptions.position = { target: last, zoom: 14 };
    } else if (this.store.trip.start !== undefined) {
      this.mapOptions.position = {
        target: { latitude: this.store.trip.start.lat, longitude: this.store.trip.start.lng }, zoom: 13.5
      };
    }
    this.askPermissions();
  }

  aboutToDisappear(): void {
    LocationService.unwatch();
  }

  // ===================== 权限与定位 =====================

  /** 启动即申请位置、相机权限，通过后开始实时定位；写相册由 SaveButton 在拍照时授权 */
  private async askPermissions(): Promise<void> {
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const r: PermissionResult = await PermissionService.requestAll(ctx);
    this.locationGranted = r.location;
    this.permChecked = true;
    if (r.location) {
      this.startLocating();
    } else {
      this.toast('未授予位置权限：可在地图上点选起点');
    }
  }

  private startLocating(): void {
    LocationService.current().then((p: mapCommon.LatLng | undefined) => {
      if (p !== undefined) {
        this.onLocation(p);
      }
    });
    LocationService.watch((p: mapCommon.LatLng) => this.onLocation(p));
  }

  private onLocation(p: mapCommon.LatLng): void {
    this.myLoc = { latitude: p.latitude, longitude: p.longitude };
    this.store.myLoc = this.myLoc;
    if (this.myMarker !== undefined) {
      this.myMarker.setPosition(p);
    } else {
      this.drawMyLocation();
    }
    if (this.firstFix) {
      this.firstFix = false;
      // 已有行程就把整条路线放进视野，否则聚焦当前位置
      if (this.store.trip.stops.length > 0) {
        this.fitAll();
      } else {
        this.mapController?.animateCamera(map.newLatLng(p, 15), 600);
      }
      // 第一次打开且还没有起点：默认用当前位置作起点
      if (this.store.ready && this.store.trip.start === undefined && this.store.trip.stops.length === 0) {
        this.useMyLocationAsStart(this.myLoc!);
      }
    }
  }

  private async useMyLocationAsStart(p: LatLngPoint): Promise<void> {
    const name: string = await PlaceService.nameOf(p);
    this.store.setStart(`我的位置 · ${name}`, p.latitude, p.longitude);
  }

  private async locateMe(): Promise<void> {
    if (!this.locationGranted) {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.locationGranted = await PermissionService.requestOnSetting(ctx, ['ohos.permission.APPROXIMATELY_LOCATION',
        'ohos.permission.LOCATION']);
      if (!this.locationGranted) {
        return;
      }
      this.startLocating();
    }
    const p: mapCommon.LatLng | undefined = this.myLoc ?? await LocationService.current();
    if (p === undefined) {
      this.toast('暂时无法定位，请确认已打开位置开关');
      return;
    }
    this.mapController?.animateCamera(map.newLatLng(p, 15.5), 500);
  }

  // ===================== 地图 =====================

  private onMapReady(err: BusinessError | undefined, ctrl: map.MapComponentController): void {
    if (err !== undefined && err !== null && err.code !== undefined) {
      hilog.error(0x0000, TAG, 'map init failed: %{public}s', JSON.stringify(err));
      this.toast('地图加载失败，请检查 Map Kit 开通与签名');
      return;
    }
    this.mapController = ctrl;
    this.applyPadding();
    ctrl.on('mapClick', (p: mapCommon.LatLng) => {
      if (Date.now() - this.poiClickAt < 400) {
        return;
      }
      this.pick(p, undefined);
    });
    ctrl.on('poiClick', (poi: mapCommon.Poi) => {
      this.poiClickAt = Date.now();
      this.pick(poi.position, poi.name);
    });
    ctrl.on('markerClick', (m: map.Marker) => this.onMarkerClick(m));
    this.redraw();
    if (this.store.trip.stops.length > 0) {
      this.fitAll();
    } else if (this.myLoc !== undefined) {
      // 定位可能比地图先就绪（首次启动），那次聚焦没有地图可动，这里补上
      ctrl.animateCamera(map.newLatLng(this.myLoc, 15), 600);
    }
  }

  /** 地图内容区避开顶部汇总卡和底部面板，飞行、缩放时中心落在可见区域 */
  private applyPadding(): void {
    const ui: UIContext = this.getUIContext();
    this.mapController?.setPadding({
      top: ui.vp2px(topInset(this.avoid) + (this.store.trip.stops.length > 0 ? 96 : 64)),
      bottom: ui.vp2px(this.bottomSpace() + this.panelH),
      left: ui.vp2px(16),
      right: ui.vp2px(16)
    });
  }

  /** 面板底边距屏幕底部的距离：导航条 + 悬浮 Tab 栏 */
  private bottomSpace(): number {
    return bottomInset(this.avoid) + TAB_SPACE;
  }

  @Monitor('panelH')
  onPanelHChanged(): void {
    this.applyPadding();
  }

  @Monitor('store.revision', 'store.trip')
  onTripChanged(): void {
    this.redraw();
    this.applyPadding();
  }

  @Monitor('store.fitRequest')
  onFitRequest(): void {
    this.fitAll();
  }

  @Monitor('store.focus')
  onFocusRequest(): void {
    const f: LatLngPoint | undefined = this.store.focus;
    if (f !== undefined) {
      this.switchTab(0);
      this.mapController?.animateCamera(map.newLatLng(f, 15.5), 500);
      this.store.focus = undefined;
    }
  }

  @Monitor('store.tabRequest')
  onTabRequest(): void {
    const t: number = this.store.tabRequest;
    if (t >= 0) {
      this.switchTab(t);
      this.store.tabRequest = -1;
    }
  }

  /** 清空后重画全部覆盖物：路线 → 起点 → 各目的地 → 我的位置 → 临时选点 */
  private redraw(): void {
    this.redrawInner().then(() => {
      hilog.info(0x0000, TAG, 'redraw ok, stops=%{public}d', this.store.trip.stops.length);
    }).catch((e: Error) => {
      hilog.error(0x0000, TAG, 'redraw failed: %{public}s %{public}s', e?.message, JSON.stringify(e));
    });
  }

  private async redrawInner(): Promise<void> {
    const ctrl: map.MapComponentController | undefined = this.mapController;
    if (ctrl === undefined) {
      return;
    }
    const gen: number = ++this.drawGen;
    ctrl.clear();
    this.myMarker = undefined;
    this.pickedMarker = undefined;
    const trip = this.store.trip;
    // 1. 路线：有真实道路折线用实线，否则用虚线直连
    for (let i = 0; i < trip.stops.length; i++) {
      const prev: TripStop | undefined = this.store.prevOf(i);
      if (prev === undefined) {
        continue;
      }
      const leg: TripLeg | undefined = this.store.legs[i];
      const real: boolean = leg !== undefined && leg.fromRoute && leg.path.length > 1;
      const pts: mapCommon.LatLng[] = real ? leg!.path.map((p: LatLngPoint): mapCommon.LatLng => ({
        latitude: p.latitude, longitude: p.longitude
      })) : [{ latitude: prev.lat, longitude: prev.lng }, { latitude: trip.stops[i].lat, longitude: trip.stops[i].lng }];
      const opt: mapCommon.MapPolylineOptions = {
        points: pts,
        width: real ? 14 : 10,
        color: real ? ROUTE_ARGB : ROUTE_LIGHT_ARGB,
        jointType: mapCommon.JointType.ROUND,
        startCap: mapCommon.CapStyle.ROUND,
        endCap: mapCommon.CapStyle.ROUND,
        zIndex: 1
      };
      if (!real) {
        opt.patterns = [{ type: mapCommon.PatternItemType.DASH, length: 24 }, {
          type: mapCommon.PatternItemType.GAP, length: 14
        }];
      }
      const line: map.MapPolyline = await ctrl.addPolyline(opt);
      // 等待期间又触发了新一轮重画：本轮刚加上的覆盖物在清空之后才出现，要自己移除
      if (gen !== this.drawGen) {
        line.remove();
        return;
      }
      // API 26 Map Kit 新能力：沿路线写出本段距离与耗时；运行时没有该接口（如模拟器）时在路段中点放标签
      if (leg !== undefined && typeof line.addLineText !== 'function') {
        const mid: mapCommon.LatLng = pts[Math.floor(pts.length / 2)];
        const label: string = `${distanceText(leg.distance)} · ${duration(leg.duration)}`;
        const tagMarker: map.Marker = await ctrl.addMarker({
          position: mid,
          iconBuilder: (): void => this.legLabelBuilder(label),
          anchorU: 0.5,
          anchorV: 0.5,
          zIndex: 3,
          clickable: false
        });
        if (gen !== this.drawGen) {
          tagMarker.remove();
          return;
        }
      } else if (leg !== undefined) {
        try {
          line.addLineText({
            lineNames: [`${distanceText(leg.distance)} · ${duration(leg.duration)}`],
            lineNameIndexes: [0, pts.length - 1],
            nameOnRight: true
          });
        } catch (e) {
          const be: BusinessError = e as BusinessError;
          hilog.warn(0x0000, TAG, 'addLineText failed: code=%{public}s msg=%{public}s pts=%{public}d',
            `${be.code}`, be.message, pts.length);
        }
      }
    }
    // 2. 起点
    if (trip.start !== undefined) {
      const m: map.Marker = await ctrl.addMarker({
        position: { latitude: trip.start.lat, longitude: trip.start.lng },
        iconBuilder: (): void => this.startPinBuilder(),
        anchorU: 0.5,
        anchorV: 1,
        zIndex: 5,
        clickable: true
      });
      if (gen !== this.drawGen) {
        m.remove();
        return;
      }
      m.setTag(START_TAG);
    }
    // 3. 目的地（序号 + 打卡照片数）
    for (let i = 0; i < trip.stops.length; i++) {
      const s: TripStop = trip.stops[i];
      const no: number = i + 1;
      const cnt: number = s.photos.length;
      const m: map.Marker = await ctrl.addMarker({
        position: { latitude: s.lat, longitude: s.lng },
        iconBuilder: (): void => this.stopPinBuilder(no, cnt),
        anchorU: 0.5,
        anchorV: 1,
        zIndex: 6,
        clickable: true
      });
      if (gen !== this.drawGen) {
        m.remove();
        return;
      }
      m.setTag(s.uid);
    }
    this.drawMyLocation();
    this.drawPicked();
  }

  private async drawMyLocation(): Promise<void> {
    if (this.mapController === undefined || this.myLoc === undefined || this.myMarker !== undefined) {
      return;
    }
    this.myMarker = await this.mapController.addMarker({
      position: { latitude: this.myLoc.latitude, longitude: this.myLoc.longitude },
      iconBuilder: (): void => this.myLocationBuilder(),
      anchorU: 0.5,
      anchorV: 0.5,
      zIndex: 8,
      clickable: false
    });
  }

  private drawPicked(): void {
    this.drawPickedInner().catch((e: Error) => {
      hilog.error(0x0000, TAG, 'drawPicked failed: %{public}s %{public}s', e?.message, JSON.stringify(e));
    });
  }

  private async drawPickedInner(): Promise<void> {
    this.pickedMarker?.remove();
    this.pickedMarker = undefined;
    if (this.mapController === undefined || this.picked === undefined) {
      return;
    }
    this.pickedMarker = await this.mapController.addMarker({
      position: { latitude: this.picked.lat, longitude: this.picked.lng },
      iconBuilder: (): void => this.pickedPinBuilder(),
      anchorU: 0.5,
      anchorV: 1,
      zIndex: 9,
      clickable: false
    });
  }

  /** 点地图或 POI：显示选点卡片，并反查地名 */
  private async pick(p: mapCommon.LatLng, poiName: string | undefined): Promise<void> {
    const pp: PickedPlace = new PickedPlace();
    pp.lat = p.latitude;
    pp.lng = p.longitude;
    pp.name = poiName ?? '正在识别地点…';
    pp.resolving = poiName === undefined;
    this.picked = pp;
    this.drawPicked();
    if (poiName === undefined) {
      const name: string = await PlaceService.nameOf(p);
      if (this.picked === pp) {
        pp.name = name;
        pp.resolving = false;
      }
    }
  }

  private closePicked(): void {
    this.picked = undefined;
    this.drawPicked();
  }

  private onMarkerClick(m: map.Marker): void {
    const tag: string = m.getTag() as string;
    if (tag === START_TAG) {
      this.toast(`起点：${this.store.trip.start?.name ?? ''}`);
      return;
    }
    if (tag !== undefined && tag.length > 0) {
      this.pathStack.pushPathByName('stop', tag);
    }
  }

  /** 把所有点放进视野 */
  private fitAll(): void {
    const pts: LatLngPoint[] = [];
    const t = this.store.trip;
    if (t.start !== undefined) {
      pts.push({ latitude: t.start.lat, longitude: t.start.lng });
    }
    t.stops.forEach((s: TripStop) => pts.push({ latitude: s.lat, longitude: s.lng }));
    if (pts.length === 0) {
      this.toast('还没有行程点');
      return;
    }
    if (pts.length === 1) {
      this.mapController?.animateCamera(map.newLatLng(pts[0], 15), 500);
      return;
    }
    let n: number = -90;
    let s: number = 90;
    let e: number = -180;
    let w: number = 180;
    pts.forEach((p: LatLngPoint) => {
      n = Math.max(n, p.latitude);
      s = Math.min(s, p.latitude);
      e = Math.max(e, p.longitude);
      w = Math.min(w, p.longitude);
    });
    const bounds: mapCommon.LatLngBounds = {
      northeast: { latitude: n, longitude: e },
      southwest: { latitude: s, longitude: w }
    };
    this.mapController?.animateCamera(map.newLatLngBounds(bounds, this.getUIContext().vp2px(48)), 600);
  }

  // ===================== 操作 =====================

  /** 提示条：用 HDS 的 SnackBar（材质背景、带图标），不可用时退回系统 toast */
  private toast(msg: string): void {
    try {
      if (this.snackBar === undefined) {
        this.snackBar = new HdsSnackBar(this.getUIContext());
      }
      this.snackBar.show(
        { iconSymbolModifier: undefined, iconType: SnackBarIconType.SMALL },
        { title: msg, titleColor: ColorMetrics.resourceColor(INK) },
        { operationType: SnackBarOperationType.CLOSE_BUTTON_ONLY },
        { duration: 2600, width: LengthMetrics.vp(340) }
      );
    } catch (e) {
      hilog.warn(0x0000, TAG, 'snackbar failed: %{public}s', JSON.stringify(e));
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2200 });
    }
  }

  private setPickedAsStart(): void {
    const p: PickedPlace | undefined = this.picked;
    if (p === undefined) {
      return;
    }
    this.store.setStart(p.name, p.lat, p.lng);
    this.closePicked();
    this.toast('已设为起点');
  }

  private addPickedAsStop(): void {
    const p: PickedPlace | undefined = this.picked;
    if (p === undefined) {
      return;
    }
    if (this.store.trip.start === undefined) {
      // 还没有起点时，第一个点自动作为起点，避免路线断开
      this.store.setStart(p.name, p.lat, p.lng);
      this.toast('还没有起点，已把它设为起点');
    } else {
      this.store.addStop(p.name, p.lat, p.lng);
      this.toast(`已添加终点 ${this.store.trip.stops.length}`);
    }
    this.closePicked();
  }

  private confirmClear(): void {
    this.getUIContext().showAlertDialog({
      title: '清空行程',
      message: '起点、全部终点和打卡记录都会删除，确定吗？',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '清空',
        fontColor: RED,
        action: () => {
          this.closePicked();
          this.store.resetTrip();
          this.toast('已清空，可重新规划');
        }
      }
    });
  }

  private removeStop(s: TripStop): void {
    this.store.removeStop(s.uid);
    this.toast(`已删除「${s.name}」`);
  }

  private distFromLast(p: PickedPlace): string {
    const n: number = this.store.trip.stops.length;
    const last: TripStop | undefined = n > 0 ? this.store.trip.stops[n - 1] : this.store.trip.start;
    if (last === undefined) {
      return '';
    }
    const d: number = map.calculateDistance({ latitude: last.lat, longitude: last.lng },
      { latitude: p.lat, longitude: p.lng });
    return `距${n > 0 ? '上一站' : '起点'} ${distanceText(d)}`;
  }

  // ===================== 界面 =====================

  @Builder
  pageMap(name: string, param: Object) {
    if (name === 'stop') {
      StopDetailPage({ uid: param as string })
    } else if (name === 'viewer') {
      PhotoViewerPage({ arg: param as string })
    } else if (name === 'trips') {
      TripsPage()
    } else if (name === 'search') {
      SearchPlacePage()
    } else if (name === 'camera') {
      CameraPage({ uid: param as string })
    }
  }

  /** 切换底部 Tab（按钮、跨页请求共用） */
  private switchTab(i: number): void {
    this.curTab = i;
    this.tabCtrl.changeIndex(i);
  }

  build() {
    Navigation(this.pathStack) {
      Stack({ alignContent: Alignment.Bottom }) {
        // 系统 Tabs 只负责页面切换，页签栏隐藏，改用下面自绘的悬浮玻璃页签
        Tabs({ controller: this.tabCtrl, barPosition: BarPosition.End }) {
          TabContent() {
            this.routeTab()
          }
          TabContent() {
            PlanView()
          }
          TabContent() {
            AlbumView()
          }
          TabContent() {
            StatsView()
          }
        }
        .barHeight(0)
        .scrollable(false)
        .animationDuration(0)
        .onChange((i: number) => {
          this.curTab = i;
        })
        .width('100%')
        .height('100%')

        this.floatingTabBar()
      }
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .hideToolBar(true)
    .navDestination(this.pageMap)
  }

  /** 悬浮玻璃页签：线性 Symbol 图标；选中项用蓝紫渐变胶囊把图标和文字一起包住 */
  @Builder
  floatingTabBar() {
    Row({ space: 4 }) {
      this.tabItem(0, $r('sys.symbol.map'), '路线', 'tabRoute')
      this.tabItem(1, $r('sys.symbol.doc_plaintext'), '攻略', 'tabPlan')
      this.tabItem(2, $r('sys.symbol.picture'), '相册', 'tabAlbum')
      this.tabItem(3, $r('sys.symbol.histogram'), '统计', 'tabStats')
    }
    .width('calc(100% - 32vp)')
    .height(64)
    .padding(6)
    .borderRadius(32)
    .systemMaterial(MaterialHelper.panel())
    .backgroundColor(MaterialHelper.fallbackBg(0.78))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.9)' })
    .shadow({ radius: 24, color: 'rgba(30,45,90,0.18)', offsetY: 6 })
    .margin({ bottom: bottomInset(this.avoid) + 8 })
  }

  @Builder
  tabItem(i: number, icon: Resource, label: string, id: string) {
    Column({ space: 2 }) {
      SymbolGlyph(icon).fontSize(21).fontColor([this.curTab === i ? '#FFFFFF' : INK2])
      Text(label).fontSize(11).fontWeight(this.curTab === i ? FontWeight.Bolder : FontWeight.Medium)
        .fontColor(this.curTab === i ? '#FFFFFF' : INK2)
    }
    .layoutWeight(1)
    .height(52)
    .justifyContent(FlexAlign.Center)
    .borderRadius(26)
    .linearGradient({ angle: 135, colors: this.curTab === i ? GRAD_MAIN : [['rgba(0,0,0,0)', 0], ['rgba(0,0,0,0)', 1]] })
    .shadow(this.curTab === i ? { radius: 10, color: 'rgba(47,123,255,0.35)', offsetY: 3 } :
      { radius: 0, color: 'rgba(0,0,0,0)' })
    .animation({ duration: 200, curve: Curve.FastOutSlowIn })
    .onClick(() => this.switchTab(i))
    .id(id)
  }

  // ===================== 路线 Tab =====================

  @Builder
  routeTab() {
    Stack({ alignContent: Alignment.Top }) {
      // 地图：铺满全屏，延伸到状态栏和导航条下面
      if (this.permChecked) {
        MapComponent({ mapOptions: this.mapOptions, mapCallback: this.mapCallback })
          .width('100%')
          .height('100%')
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      } else {
        Column({ space: 12 }) {
          LoadingProgress().width(40).height(40).color(BLUE)
          Chip({ text: '正在申请位置和相机权限…', fg: BLUE_D, bg: BLUE_T, chipHeight: 30 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#EEF1F6')
      }

      // 顶部渐隐遮罩：状态栏图标在花哨的底图上依然清楚，不挡地图点击
      Column()
        .width('100%')
        .height(topInset(this.avoid) + 40)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['rgba(243,245,250,0.85)', 0], ['rgba(243,245,250,0)', 1]]
        })
        .position({ left: 0, top: 0 })
        .hitTestBehavior(HitTestMode.Transparent)

      if (this.store.trip.stops.length > 0) {
        this.summaryCard()
      } else {
        this.searchBar()
      }
      this.sideButtons()

      if (this.picked !== undefined) {
        this.pickedCard()
      }
      this.routePanel()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#EEF1F6')
  }

  /** 空态顶部：玻璃搜索栏 + 行程切换圆钮 */
  @Builder
  searchBar() {
    Row({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(19).fontColor([INK3])
      Text('搜索景点、地点').fontSize(15).fontColor(INK3).layoutWeight(1).maxLines(1)
      this.tripAvatar()
    }
    .height(48)
    .padding({ left: 16, right: 6 })
    .borderRadius(24)
    .systemMaterial(MaterialHelper.panel())
    .backgroundColor(MaterialHelper.fallbackBg(0.78))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.85)' })
    .shadow({ radius: 20, color: 'rgba(30,45,90,0.14)', offsetY: 6 })
    .width('calc(100% - 24vp)')
    .position({ left: 12, top: topInset(this.avoid) + 8 })
    .onClick(() => this.pathStack.pushPathByName('search', ''))
    .id('searchBar')
  }

  /** 行程切换：渐变圆钮写行程名首字 */
  @Builder
  tripAvatar() {
    Text(this.store.trip.name.length > 0 ? this.store.trip.name.substring(0, 1) : '行')
      .width(36)
      .height(36)
      .textAlign(TextAlign.Center)
      .fontSize(14)
      .fontWeight(FontWeight.Bolder)
      .fontColor('#FFFFFF')
      .borderRadius(18)
      .linearGradient({ angle: 135, colors: [['#FFB547', 0], ['#FF6A88', 1]] })
      .onClick(() => this.pathStack.pushPathByName('trips', ''))
      .id('tripChip')
  }

  /** 有终点后的顶部：三个色块写总距离 / 路上 / 终点数，类型不同颜色不同 */
  @Builder
  summaryCard() {
    Row({ space: 8 }) {
      // 用 @Param 子组件而不是 @Builder 值传参：值传参只在首次构建时求值，载入示例后会停在旧数字
      SumTile({ icon: $r('sys.symbol.ruler'), label: '总距离', value: distanceText(this.store.totalDistance()),
        fg: CYAN, bg: CYAN_T }).layoutWeight(1)
      SumTile({ icon: $r('sys.symbol.clock'), label: '路上', value: durationShort(this.store.travelMinutes()),
        fg: ORANGE_D, bg: ORANGE_T }).layoutWeight(1)
      SumTile({ icon: $r('sys.symbol.flag'), label: '终点', value: `${this.store.trip.stops.length} 个`,
        fg: BLUE, bg: BLUE_T }).layoutWeight(1)
      Stack() {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(19).fontColor([INK])
      }
      .width(44)
      .height(52)
      .borderRadius(14)
      .backgroundColor('rgba(255,255,255,0.75)')
      .onClick(() => this.pathStack.pushPathByName('search', ''))
      .id('searchBtn')
    }
    .padding(8)
    .borderRadius(20)
    .systemMaterial(MaterialHelper.panel())
    .backgroundColor(MaterialHelper.fallbackBg(0.72))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.85)' })
    .shadow({ radius: 20, color: 'rgba(30,45,90,0.14)', offsetY: 6 })
    .width('calc(100% - 24vp)')
    .position({ left: 12, top: topInset(this.avoid) + 8 })
    .id('summaryCard')
  }

  /** 右侧浮动按钮组：全览、定位 */
  @Builder
  sideButtons() {
    Column() {
      this.sideIcon($r('sys.symbol.arrow_up_left_and_arrow_down_right'), INK, 'btnFit', () => this.fitAll())
      Divider().strokeWidth(1).color('rgba(0,0,0,0.06)').width(26)
      this.sideIcon($r('sys.symbol.location_up'), BLUE, 'btnLocate', () => this.locateMe())
    }
    .width(44)
    .borderRadius(16)
    .systemMaterial(MaterialHelper.button())
    .backgroundColor(MaterialHelper.fallbackBg(0.8))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.85)' })
    .shadow({ radius: 14, color: 'rgba(30,45,90,0.16)', offsetY: 4 })
    .position({ right: 12, bottom: this.bottomSpace() + this.panelH + 12 })
    .animation({ duration: 250, curve: Curve.FastOutSlowIn })
  }

  @Builder
  sideIcon(icon: Resource, tint: ResourceColor, id: string, onTap: () => void) {
    Stack() {
      SymbolGlyph(icon).fontSize(20).fontColor([tint])
    }
    .width(44)
    .height(44)
    .onClick(onTap)
    .id(id)
  }

  /** 点地图后弹出的选点卡片（玻璃材质），选设为起点或加为终点；直接读 picked，连点两处时内容跟着换 */
  @Builder
  pickedCard() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.picked?.name ?? '').fontSize(17).fontWeight(FontWeight.Bolder).fontColor(INK).maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Stack() {
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(16).fontColor([INK3])
        }
        .width(30).height(30).borderRadius(15).backgroundColor('rgba(255,255,255,0.9)')
        .onClick(() => this.closePicked())
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row({ space: 6 }) {
        Chip({ text: `${(this.picked?.lat ?? 0).toFixed(4)}, ${(this.picked?.lng ?? 0).toFixed(4)}`, icon: $r('sys.symbol.mappin_and_rectangle'),
          fg: INK2, bg: GRAY_T })
        if (this.picked !== undefined && this.distFromLast(this.picked).length > 0) {
          Chip({ text: this.distFromLast(this.picked), icon: $r('sys.symbol.ruler'), fg: CYAN, bg: CYAN_T })
        }
      }
      .width('100%')

      Row({ space: 10 }) {
        Row({ space: 6 }) {
          StopBadge({ label: '起', tint: GREEN, badgeSize: 20 })
          Text('设为起点').fontSize(14).fontWeight(FontWeight.Bold).fontColor(GREEN_D)
        }
        .layoutWeight(1)
        .height(44)
        .justifyContent(FlexAlign.Center)
        .borderRadius(22)
        .backgroundColor(GREEN_T)
        .onClick(() => this.setPickedAsStart())
        .id('btnSetStart')

        Column() {
          GradButton({ label: '加为终点', icon: $r('sys.symbol.plus'), btnHeight: 44,
            onTap: () => this.addPickedAsStop() })
        }
        .layoutWeight(1)
        .id('btnAddStop')
      }
      .width('100%')
    }
    .padding(14)
    .borderRadius(22)
    .systemMaterial(MaterialHelper.panel())
    .backgroundColor(MaterialHelper.fallbackBg(0.86))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.9)' })
    .shadow({ radius: 22, color: 'rgba(30,45,90,0.18)', offsetY: 6 })
    .width('calc(100% - 20vp)')
    .position({ left: 10, bottom: this.bottomSpace() + this.panelH + 10 })
    .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 20 })).animation({ duration: 200 }))
  }

  /** 底部起终点面板：白卡里列起点、各终点和站间路段；底下是出行方式、清空、去排时间 */
  @Builder
  routePanel() {
    Column() {
      // 顶部把手：点击或上下滑动收起/展开
      Column() {
        Column().width(36).height(4).borderRadius(2).backgroundColor('rgba(20,24,43,0.18)')
      }
      .width('100%')
      .height(this.panelFolded ? 14 : 18)
      .justifyContent(FlexAlign.Center)
      .onClick(() => this.togglePanel())
      .id('panelHandle')

      if (this.panelFolded) {
        this.foldedRow()
      } else {
        this.panelBody()
      }
    }
    .padding({ left: 14, right: 14, top: 4, bottom: this.panelFolded ? 10 : 14 })
    .borderRadius(26)
    .systemMaterial(MaterialHelper.panel())
    .backgroundColor(MaterialHelper.fallbackBg(0.7))
    .backgroundBlurStyle(MaterialHelper.fallbackBlur())
    .border({ width: 1, color: 'rgba(255,255,255,0.85)' })
    .shadow({ radius: 24, color: 'rgba(30,45,90,0.16)', offsetY: 6 })
    .width('calc(100% - 20vp)')
    .position({ left: 10, bottom: this.bottomSpace() })
    .gesture(PanGesture({ direction: PanDirection.Vertical, distance: 12 }).onActionEnd((e: GestureEvent) => {
      if (e.offsetY > 30 && !this.panelFolded) {
        this.togglePanel();
      } else if (e.offsetY < -30 && this.panelFolded) {
        this.togglePanel();
      }
    }))
    .onAreaChange((_o: Area, n: Area) => {
      const h: number = Math.round(n.height as number);
      if (Math.abs(h - this.panelH) > 1) {
        this.panelH = h;
      }
    })
    .id('routePanel')
  }

  private togglePanel(): void {
    hilog.info(0x0000, 'Index', 'togglePanel folded=%{public}s', `${this.panelFolded}`);
    this.getUIContext().animateTo({ duration: 260, curve: Curve.FastOutSlowIn }, () => {
      this.panelFolded = !this.panelFolded;
    });
  }

  /** 收起时的一行摘要：起点 → 最后一站，右侧「展开」 */
  @Builder
  foldedRow() {
    Row({ space: 10 }) {
      StopBadge({ label: '起', tint: GREEN, badgeSize: 22 })
      Text(this.foldedText()).fontSize(15).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.store.trip.stops.length > 0) {
        Chip({ text: `${this.store.trip.stops.length} 站`, icon: $r('sys.symbol.flag'), fg: BLUE, bg: BLUE_T })
      }
      Chip({ text: '展开', icon: $r('sys.symbol.chevron_up'), fg: INK2, bg: GRAY_T, onTap: () => this.togglePanel() })
        .id('btnUnfold')
    }
    .width('100%')
    .height(40)
    .onClick(() => this.togglePanel())
  }

  private foldedText(): string {
    const start: string = this.store.trip.start?.name ?? '未设起点';
    const n: number = this.store.trip.stops.length;
    return n > 0 ? `${start} → ${this.store.trip.stops[n - 1].name}` : `${start} · 还没有终点`;
  }

  /** 展开时的面板主体 */
  @Builder
  panelBody() {
    Column() {
      Scroll() {
        Column() {
          this.startRow()
          ForEach(this.store.trip.stops, (s: TripStop, i: number) => {
            this.legRow(i)
            this.stopRow(s, i)
          }, (s: TripStop, i: number) => `${s.uid}-${i}`)
          this.addRow()
        }
        .padding({ left: 12, right: 12, top: 2, bottom: 2 })
        .borderRadius(18)
        .backgroundColor('#FFFFFF')
      }
      .width('100%')
      .constraintSize({ maxHeight: 236 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .align(Alignment.Top)

      if (this.store.trip.stops.length === 0) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.hand_point_up_tap')).fontSize(15).fontColor([BLUE])
          Text('也可以直接点地图上的任意位置设为终点').fontSize(12).fontWeight(FontWeight.Bold).fontColor(BLUE_D)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 9, bottom: 9 })
        .margin({ top: 10 })
        .borderRadius(12)
        .backgroundColor(BLUE_T)

        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.picture')).fontSize(15).fontColor([PINK_D])
          Text('没想好去哪？载入示例「武汉一日游」').fontSize(12).fontWeight(FontWeight.Bold).fontColor(PINK_D)
            .layoutWeight(1)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([PINK_D])
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 9, bottom: 9 })
        .margin({ top: 8 })
        .borderRadius(12)
        .backgroundColor(PINK_T)
        .onClick(async () => {
          await this.store.loadDemo();
          this.toast('已载入示例行程（含风景打卡照）');
        })
        .id('btnDemo')
      } else {
        this.panelActions()
      }
    }
    .width('100%')
    .margin({ top: 4 })
  }

  /** 起点行：绿色「起」 + 起点名；还没有起点时给「用当前位置」 */
  @Builder
  startRow() {
    Row({ space: 10 }) {
      StopBadge({ label: '起', tint: GREEN, badgeSize: 22 })
      if (this.store.trip.start !== undefined) {
        Text(this.store.trip.start.name).fontSize(15).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.myLoc !== undefined && this.store.trip.start.name.startsWith('我的位置')) {
          Chip({ text: '已定位', icon: $r('sys.symbol.checkmark'), fg: GREEN_D, bg: GREEN_T })
        }
      } else {
        Text('还没有起点').fontSize(15).fontColor('#A8ADBD').layoutWeight(1)
        Chip({
          text: '用当前位置', icon: $r('sys.symbol.location_up'), fg: GREEN_D, bg: GREEN_T, onTap: () => {
            if (this.myLoc !== undefined) {
              this.useMyLocationAsStart(this.myLoc);
            } else {
              this.locateMe();
            }
          }
        }).id('btnUseMyLoc')
      }
    }
    .width('100%')
    .height(44)
  }

  /** 站间路段：灰色胶囊写出行方式、距离、耗时 */
  @Builder
  legRow(i: number) {
    Row({ space: 8 }) {
      Column()
        .width(2)
        .height(24)
        .margin({ left: 10, right: 10 })
        .backgroundColor(LINE)
      if (this.store.legs[i] !== undefined) {
        Chip({
          text: `${distanceText(this.store.legs[i].distance)} · ${duration(this.store.legs[i].duration)}${this.store.legs[i].fromRoute ? '' : ' · 估算'}`,
          icon: modeIcon(this.store.trip.mode), fg: INK2, bg: GRAY_T, chipHeight: 22, textSize: 11
        })
      }
    }
    .width('100%')
    .height(26)
  }

  /** 终点行：蓝色序号（同类同色）+ 名称 + 删除；点名称看详情 */
  @Builder
  stopRow(s: TripStop, i: number) {
    Row({ space: 10 }) {
      StopBadge({ label: `${i + 1}`, tint: BLUE, badgeSize: 22 })
      Text(s.name).fontSize(15).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Stack() {
        SymbolGlyph($r('sys.symbol.xmark')).fontSize(15).fontColor(['#A8ADBD'])
      }
      .width(32)
      .height(32)
      .onClick(() => this.removeStop(s))
      .id(`del${i + 1}`)
    }
    .width('100%')
    .height(44)
    .onClick(() => this.pathStack.pushPathByName('stop', s.uid))
    .id(`stop${i + 1}`)
  }

  /** 添加终点行：空态写「你要去哪儿？」，已有终点写「添加终点」 */
  @Builder
  addRow() {
    Row({ space: 10 }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.plus')).fontSize(14).fontColor([BLUE])
      }
      .width(22)
      .height(22)
      .borderRadius(11)
      .backgroundColor(BLUE_T)

      if (this.store.trip.stops.length === 0) {
        Text('你要去哪儿？').fontSize(15).fontColor('#A8ADBD').layoutWeight(1)
        Chip({ text: '终点', icon: $r('sys.symbol.plus'), fg: BLUE, bg: BLUE_T })
      } else {
        Text('添加终点').fontSize(15).fontWeight(FontWeight.Bold).fontColor(BLUE).layoutWeight(1)
      }
    }
    .width('100%')
    .height(44)
    .border({ width: { top: 1 }, color: LINE })
    .onClick(() => this.pathStack.pushPathByName('search', ''))
    .id('addStopRow')
  }

  /** 面板底部：出行方式图标切换 + 清空 + 去排时间 */
  @Builder
  panelActions() {
    Row({ space: 8 }) {
      Row({ space: 3 }) {
        ForEach([TravelMode.WALK, TravelMode.BIKE, TravelMode.DRIVE], (m: TravelMode) => {
          Stack() {
            SymbolGlyph(modeIcon(m)).fontSize(17).fontColor([this.store.trip.mode === m ? BLUE : INK3])
          }
          .layoutWeight(1)
          .height(36)
          .borderRadius(11)
          .backgroundColor(this.store.trip.mode === m ? '#FFFFFF' : 'rgba(0,0,0,0)')
          .shadow(this.store.trip.mode === m ? { radius: 6, color: 'rgba(0,0,0,0.08)', offsetY: 2 } :
            { radius: 0, color: 'rgba(0,0,0,0)' })
          .onClick(() => {
            this.store.setMode(m);
            this.toast(`已切换为${modeName(m)}`);
          })
          .id(`mode${m}`)
        }, (m: TravelMode) => `${m}`)
      }
      .width(132)
      .padding(3)
      .borderRadius(14)
      .backgroundColor('rgba(255,255,255,0.7)')

      Stack() {
        SymbolGlyph($r('sys.symbol.trash')).fontSize(18).fontColor([RED])
      }
      .width(48)
      .height(42)
      .borderRadius(21)
      .backgroundColor(RED_T)
      .onClick(() => this.confirmClear())
      .id('actClear')

      Column() {
        GradButton({ label: '去排时间', icon: $r('sys.symbol.arrow_right'), iconEnd: true, btnHeight: 42,
          onTap: () => this.switchTab(1) })
      }
      .layoutWeight(1)
      .id('btnGoPlan')
    }
    .width('100%')
    .margin({ top: 10 })
  }
}

/** 顶部汇总卡里的一个色块：图标 + 标签 + 数值 */
@ComponentV2
struct SumTile {
  @Param icon: Resource = $r('sys.symbol.ruler');
  @Param label: string = '';
  @Param value: string = '';
  @Param fg: ResourceColor = Color.Black;
  @Param bg: ResourceColor = Color.White;

  build() {
    Column({ space: 2 }) {
      Row({ space: 4 }) {
        SymbolGlyph(this.icon).fontSize(12).fontColor([this.fg])
        Text(this.label).fontSize(11).fontWeight(FontWeight.Bold).fontColor(this.fg)
      }
      Text(this.value).fontSize(18).fontWeight(FontWeight.Bolder).fontColor(INK).maxLines(1)
        .minFontSize(12).maxFontSize(18)
    }
    .width('100%')
    .height(52)
    .padding({ left: 10, right: 6 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .borderRadius(14)
    .backgroundColor(this.bg)
  }
}
