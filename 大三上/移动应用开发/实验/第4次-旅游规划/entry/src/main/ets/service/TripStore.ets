/**
 * 行程状态中心（单例，@ObservedV2）：所有页面共用，属性变化自动驱动界面刷新。
 * 负责：起点/目的地增删、路段计算、自动排时、时间冲突检测、统计、照片绑定、多行程切换与持久化。
 */
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { CheckinPhoto, LatLngPoint, TimeIssue, TravelMode, Trip, TripBrief, TripLeg, TripStop } from '../model/TripModels';
import { GeoPt, optimizeOrder, orderLength } from '../common/Geo';
import { duration, nowRounded } from '../common/TimeUtil';
import { TripDb } from './TripDb';
import { RouteService } from './RouteService';
import { PhotoService, ShotResult } from './PhotoService';

const TAG: string = 'TripStore';
/** 新加目的地默认停留时长（分钟） */
const DEFAULT_STAY: number = 60;

/** 示例行程的一站（GCJ02 坐标，stay 为游玩分钟，photos 为 rawfile/demo 下的图片） */
class DemoStop {
  name: string = '';
  lat: number = 0;
  lng: number = 0;
  stay: number = 60;
  photos: string[] = [];
}

function demo(name: string, lat: number, lng: number, stay: number, photos: string[]): DemoStop {
  const d: DemoStop = new DemoStop();
  d.name = name;
  d.lat = lat;
  d.lng = lng;
  d.stay = stay;
  d.photos = photos;
  return d;
}

const DEMO_STOPS: DemoStop[] = [
  demo('黄鹤楼', 30.5446, 114.3025, 120, ['hhl_1.jpg', 'hhl_2.jpg', 'hhl_3.jpg']),
  demo('武汉长江大桥', 30.5497, 114.2948, 45, ['bridge_1.jpg', 'bridge_2.jpg']),
  demo('湖北省博物馆', 30.5612, 114.3664, 120, ['museum_1.jpg', 'museum_2.jpg']),
  demo('东湖风景区', 30.5560, 114.3850, 150, ['lake_1.jpg', 'lake_2.jpg'])
];

/** 一键优化顺序的结果 */
export class OptimizeResult {
  changed: boolean = false;
  savedMeters: number = 0;
}

@ObservedV2
export class TripStore {
  private static inst: TripStore | undefined = undefined;

  /** 懒加载单例（静态初始化早于装饰器生效，不能写成 static readonly） */
  static get(): TripStore {
    if (TripStore.inst === undefined) {
      TripStore.inst = new TripStore();
    }
    return TripStore.inst;
  }

  @Trace ready: boolean = false;
  @Trace trip: Trip = new Trip();
  /** legs[i]：上一站（起点或第 i-1 站）→ 第 i 站 */
  @Trace legs: TripLeg[] = [];
  /** 正在请求真实路线 */
  @Trace routing: boolean = false;
  /** 地图覆盖物需要重画时递增 */
  @Trace revision: number = 0;
  @Trace briefs: TripBrief[] = [];
  /** 请求地图飞到某点（搜索加点后由首页消费） */
  @Trace focus: LatLngPoint | undefined = undefined;
  /** 请求地图缩放到能看见全部点位（每次 +1，由首页消费） */
  @Trace fitRequest: number = 0;
  /** 最新定位（GCJ02），首页实时更新，搜索和详情页用来算距离 */
  @Trace myLoc: LatLngPoint | undefined = undefined;
  /** 请求切换底部 Tab（0 路线 / 1 攻略 / 2 相册 / 3 统计），由首页消费后复位为 -1 */
  @Trace tabRequest: number = -1;

  private ctx: common.UIAbilityContext | undefined = undefined;
  private prefs: preferences.Preferences | undefined = undefined;
  private legGen: number = 0;
  private saveTimer: number = -1;

  // ===================== 初始化与多行程 =====================

  async init(ctx: common.UIAbilityContext): Promise<void> {
    this.ctx = ctx;
    await TripDb.init(ctx);
    this.prefs = await preferences.getPreferences(ctx, 'xingji_prefs');
    const lastId: number = this.prefs.getSync('current_trip', -1) as number;
    let trip: Trip | undefined = lastId >= 0 ? await TripDb.loadTrip(lastId) : undefined;
    if (trip === undefined) {
      trip = await this.createTripObj('我的行程');
    }
    this.useTrip(trip);
    await this.refreshBriefs();
    this.ready = true;
  }

  private async createTripObj(name: string): Promise<Trip> {
    const t: Trip = new Trip();
    t.name = name;
    t.createdAt = Date.now();
    t.id = await TripDb.createTrip(name, t.mode);
    return t;
  }

  private useTrip(t: Trip): void {
    this.trip = t;
    this.legs = [];
    this.prefs?.putSync('current_trip', t.id);
    this.prefs?.flush();
    this.recomputeLegs(false);
  }

  async refreshBriefs(): Promise<void> {
    this.briefs = await TripDb.listTrips();
  }

  async newTrip(name: string): Promise<void> {
    await this.flushSave();
    const t: Trip = await this.createTripObj(name.length > 0 ? name : '新的行程');
    // 新行程沿用当前起点，免得重新选
    if (this.trip.start !== undefined) {
      t.start = this.copyStop(this.trip.start);
      t.start.depart = nowRounded();
    }
    this.useTrip(t);
    this.scheduleSave();
    await this.refreshBriefs();
  }

  async switchTrip(id: number): Promise<void> {
    if (id === this.trip.id) {
      return;
    }
    await this.flushSave();
    const t: Trip | undefined = await TripDb.loadTrip(id);
    if (t !== undefined) {
      this.useTrip(t);
    }
  }

  async renameTrip(name: string): Promise<void> {
    this.trip.name = name;
    await TripDb.renameTrip(this.trip.id, name);
    await this.refreshBriefs();
  }

  async deleteTrip(id: number): Promise<void> {
    const files: string[] = await TripDb.deleteTrip(id);
    PhotoService.removeLocal(files);
    if (id === this.trip.id) {
      const rest: TripBrief[] = await TripDb.listTrips();
      const t: Trip | undefined = rest.length > 0 ? await TripDb.loadTrip(rest[0].id) : undefined;
      this.useTrip(t ?? await this.createTripObj('我的行程'));
    }
    await this.refreshBriefs();
  }

  private copyStop(s: TripStop): TripStop {
    const c: TripStop = new TripStop();
    c.uid = util.generateRandomUUID(false);
    c.name = s.name;
    c.lat = s.lat;
    c.lng = s.lng;
    c.arrive = s.arrive;
    c.depart = s.depart;
    return c;
  }

  // ===================== 起点与目的地 =====================

  /** 设为起点；未设过出发时间时取当前时刻 */
  setStart(name: string, lat: number, lng: number): void {
    const s: TripStop = new TripStop();
    s.uid = util.generateRandomUUID(false);
    s.name = name;
    s.lat = lat;
    s.lng = lng;
    s.depart = this.trip.start?.depart ?? nowRounded();
    s.arrive = s.depart;
    this.trip.start = s;
    this.changed(true);
  }

  /** 添加目的地：到达时间 = 上一站出发 + 路上耗时，默认停留 60 分钟 */
  addStop(name: string, lat: number, lng: number): TripStop {
    const s: TripStop = new TripStop();
    s.uid = util.generateRandomUUID(false);
    s.name = name;
    s.lat = lat;
    s.lng = lng;
    const prev: TripStop | undefined = this.prevOf(this.trip.stops.length);
    const leg: TripLeg | undefined = prev !== undefined ? RouteService.estimate(prev, s, this.trip.mode) : undefined;
    const prevDepart: number = prev?.depart ?? nowRounded();
    s.arrive = prevDepart + (leg?.duration ?? 0);
    s.depart = s.arrive + DEFAULT_STAY;
    this.trip.stops = [...this.trip.stops, s];
    this.changed(true);
    return s;
  }

  async removeStop(uid: string): Promise<void> {
    const files: string[] = await TripDb.deletePhotosOfStop(uid);
    PhotoService.removeLocal(files);
    this.trip.stops = this.trip.stops.filter((s: TripStop) => s.uid !== uid);
    this.changed(true);
    await this.refreshBriefs();
  }

  /** 清空全部目的地与起点，重置行程（照片记录一并删除） */
  async resetTrip(): Promise<void> {
    for (const s of this.trip.stops) {
      PhotoService.removeLocal(await TripDb.deletePhotosOfStop(s.uid));
    }
    this.trip.stops = [];
    this.trip.start = undefined;
    this.changed(true);
    await this.refreshBriefs();
  }

  renameStop(uid: string, name: string): void {
    const s: TripStop | undefined = this.findStop(uid);
    if (s !== undefined && name.trim().length > 0) {
      s.name = name.trim();
      this.changed(false);
    }
  }

  /** 上移/下移一站 */
  moveStop(index: number, delta: number): void {
    const to: number = index + delta;
    if (to < 0 || to >= this.trip.stops.length) {
      return;
    }
    const arr: TripStop[] = [...this.trip.stops];
    const tmp: TripStop = arr[index];
    arr[index] = arr[to];
    arr[to] = tmp;
    this.trip.stops = arr;
    this.changed(true, true);
  }

  /** 一键优化游览顺序（最近邻 + 2-opt），按新顺序重新排时 */
  optimize(): OptimizeResult {
    const res: OptimizeResult = new OptimizeResult();
    const start: TripStop | undefined = this.trip.start;
    if (start === undefined || this.trip.stops.length < 3) {
      return res;
    }
    const origin: GeoPt = { lat: start.lat, lng: start.lng };
    const pts: GeoPt[] = this.trip.stops.map((s: TripStop): GeoPt => ({ lat: s.lat, lng: s.lng }));
    const identity: number[] = pts.map((_p: GeoPt, i: number) => i);
    const order: number[] = optimizeOrder(origin, pts);
    const before: number = orderLength(origin, pts, identity);
    const after: number = orderLength(origin, pts, order);
    if (before - after < 1) {
      return res;
    }
    this.trip.stops = order.map((i: number) => this.trip.stops[i]);
    res.changed = true;
    res.savedMeters = before - after;
    this.changed(true, true);
    return res;
  }

  setMode(mode: TravelMode): void {
    if (this.trip.mode === mode) {
      return;
    }
    this.trip.mode = mode;
    this.changed(true, true);
  }

  setAutoSchedule(on: boolean): void {
    this.trip.autoSchedule = on;
    if (on) {
      this.reschedule(0);
    }
    this.changed(false);
  }

  // ===================== 时间 =====================

  setStartDepart(m: number): void {
    if (this.trip.start === undefined) {
      return;
    }
    this.trip.start.depart = m;
    this.trip.start.arrive = m;
    if (this.trip.autoSchedule) {
      this.reschedule(0);
    }
    this.changed(false);
  }

  /** 修改到达时间：保持停留时长不变，后续各站自动顺延 */
  setArrive(index: number, m: number): void {
    const s: TripStop = this.trip.stops[index];
    const stay: number = s.stayMinutes();
    s.arrive = m;
    if (s.depart < m || this.trip.autoSchedule) {
      s.depart = m + stay;
    }
    if (this.trip.autoSchedule) {
      this.reschedule(index + 1);
    }
    this.changed(false);
  }

  /** 修改出发时间：停留时长随之变化，后续各站自动顺延 */
  setDepart(index: number, m: number): void {
    const s: TripStop = this.trip.stops[index];
    s.depart = Math.max(m, s.arrive);
    if (this.trip.autoSchedule) {
      this.reschedule(index + 1);
    }
    this.changed(false);
  }

  /** 从第 from 站起：到达 = 上一站出发 + 路上耗时，停留时长保持 */
  reschedule(from: number): void {
    for (let i = Math.max(0, from); i < this.trip.stops.length; i++) {
      const prev: TripStop | undefined = this.prevOf(i);
      if (prev === undefined) {
        continue;
      }
      const s: TripStop = this.trip.stops[i];
      const stay: number = s.stayMinutes();
      const legDur: number = this.legs[i]?.duration ?? RouteService.estimate(prev, s, this.trip.mode).duration;
      s.arrive = prev.depart + legDur;
      s.depart = s.arrive + stay;
    }
  }

  /** 时间冲突：到达早于「上一站出发 + 路上耗时」 */
  issues(): TimeIssue[] {
    const out: TimeIssue[] = [];
    for (let i = 0; i < this.trip.stops.length; i++) {
      const prev: TripStop | undefined = this.prevOf(i);
      const leg: TripLeg | undefined = this.legs[i];
      if (prev === undefined || leg === undefined) {
        continue;
      }
      const gap: number = this.trip.stops[i].arrive - prev.depart;
      if (gap < leg.duration - 1) {
        const it: TimeIssue = new TimeIssue();
        it.index = i;
        it.message = `路上需要约 ${duration(leg.duration)}，只留了 ${duration(Math.max(0, gap))}`;
        out.push(it);
      }
    }
    return out;
  }

  issueOf(index: number): string {
    const it: TimeIssue | undefined = this.issues().find((x: TimeIssue) => x.index === index);
    return it?.message ?? '';
  }

  // ===================== 统计 =====================

  /** 路途总耗时：各站「到达 - 上一站出发」之和 */
  travelMinutes(): number {
    let sum: number = 0;
    for (let i = 0; i < this.trip.stops.length; i++) {
      const prev: TripStop | undefined = this.prevOf(i);
      if (prev !== undefined) {
        sum += Math.max(0, this.trip.stops[i].arrive - prev.depart);
      }
    }
    return sum;
  }

  stayMinutes(): number {
    return this.trip.stops.reduce((acc: number, s: TripStop) => acc + s.stayMinutes(), 0);
  }

  /** 全程：起点出发 → 最后一站离开 */
  totalMinutes(): number {
    const n: number = this.trip.stops.length;
    if (n === 0) {
      return 0;
    }
    const begin: number = this.trip.start?.depart ?? this.trip.stops[0].arrive;
    return Math.max(0, this.trip.stops[n - 1].depart - begin);
  }

  totalDistance(): number {
    return this.legs.reduce((acc: number, l: TripLeg) => acc + (l?.distance ?? 0), 0);
  }

  photoCount(): number {
    return this.trip.stops.reduce((acc: number, s: TripStop) => acc + s.photos.length, 0);
  }

  checkedStops(): number {
    return this.trip.stops.filter((s: TripStop) => s.photos.length > 0).length;
  }

  beginMinute(): number {
    return this.trip.start?.depart ?? (this.trip.stops.length > 0 ? this.trip.stops[0].arrive : 0);
  }

  endMinute(): number {
    const n: number = this.trip.stops.length;
    return n > 0 ? this.trip.stops[n - 1].depart : this.beginMinute();
  }

  // ===================== 示例行程 =====================

  /**
   * 新建「武汉一日游」示例行程：武昌站出发，黄鹤楼 → 长江大桥 → 湖北省博物馆 → 东湖，
   * 每站带几张风景打卡照（rawfile/demo，来自 Wikimedia Commons 的自由许可图片），方便演示相册、详情页和统计。
   */
  async loadDemo(): Promise<void> {
    if (this.ctx === undefined) {
      return;
    }
    await this.flushSave();
    const t: Trip = await this.createTripObj('武汉一日游');
    t.mode = TravelMode.DRIVE;
    // 起点先放进行程再切换，免得首页看到「无起点」时自动填成当前位置
    const st: TripStop = new TripStop();
    st.uid = util.generateRandomUUID(false);
    st.name = '武昌火车站';
    st.lat = 30.5287;
    st.lng = 114.3165;
    st.depart = 8 * 60 + 30;
    st.arrive = st.depart;
    t.start = st;
    this.useTrip(t);
    const today0: number = new Date(new Date().toDateString()).getTime();
    let seq: number = 0;
    for (const d of DEMO_STOPS) {
      const s: TripStop = this.addStop(d.name, d.lat, d.lng);
      s.depart = s.arrive + d.stay;
      this.reschedule(0);
      for (let k = 0; k < d.photos.length; k++) {
        const ph: CheckinPhoto = new CheckinPhoto();
        ph.stopUid = s.uid;
        ph.localUri = PhotoService.copyRawToSandbox(this.ctx, `demo/${d.photos[k]}`, seq++);
        ph.albumUri = ph.localUri;
        ph.takenAt = today0 + (s.arrive + 15 + k * 20) * 60000;
        ph.id = await TripDb.insertPhoto(this.trip.id, ph);
        s.photos = [...s.photos, ph];
      }
    }
    this.changed(true, true);
    await this.flushSave();
    this.fitRequest++;
  }

  // ===================== 照片 =====================

  async addPhoto(uid: string, shot: ShotResult): Promise<void> {
    const s: TripStop | undefined = this.findStop(uid);
    if (s === undefined) {
      return;
    }
    const ph: CheckinPhoto = new CheckinPhoto();
    ph.stopUid = uid;
    ph.albumUri = shot.albumUri;
    ph.localUri = shot.localUri;
    ph.takenAt = Date.now();
    ph.id = await TripDb.insertPhoto(this.trip.id, ph);
    s.photos = [...s.photos, ph];
    this.revision++;
    await this.refreshBriefs();
  }

  async deletePhoto(uid: string, photoId: number): Promise<void> {
    const s: TripStop | undefined = this.findStop(uid);
    if (s === undefined) {
      return;
    }
    const ph: CheckinPhoto | undefined = s.photos.find((p: CheckinPhoto) => p.id === photoId);
    await TripDb.deletePhoto(photoId);
    if (ph !== undefined) {
      PhotoService.removeLocal([ph.localUri]);
    }
    s.photos = s.photos.filter((p: CheckinPhoto) => p.id !== photoId);
    this.revision++;
    await this.refreshBriefs();
  }

  // ===================== 内部 =====================

  findStop(uid: string): TripStop | undefined {
    return this.trip.stops.find((s: TripStop) => s.uid === uid);
  }

  indexOf(uid: string): number {
    return this.trip.stops.findIndex((s: TripStop) => s.uid === uid);
  }

  /** 第 i 站的上一站（i=0 时为起点） */
  prevOf(i: number): TripStop | undefined {
    return i === 0 ? this.trip.start : this.trip.stops[i - 1];
  }

  /**
   * 数据变化后的统一入口。
   * @param geometry 点位或顺序变了，需要重算路段
   * @param resched 是否强制重新排时（顺序/方式变化时）
   */
  private changed(geometry: boolean, resched: boolean = false): void {
    if (geometry) {
      this.recomputeLegs(resched);
    }
    this.revision++;
    this.scheduleSave();
  }

  /** 先用直线估算立刻出结果，再后台请求真实路线逐段替换 */
  private recomputeLegs(resched: boolean): void {
    const gen: number = ++this.legGen;
    const mode: TravelMode = this.trip.mode;
    const legs: TripLeg[] = [];
    for (let i = 0; i < this.trip.stops.length; i++) {
      const prev: TripStop | undefined = this.prevOf(i);
      legs.push(prev !== undefined ? RouteService.estimate(prev, this.trip.stops[i], mode) : new TripLeg());
    }
    this.legs = legs;
    if (resched && this.trip.autoSchedule) {
      this.reschedule(0);
    }
    if (this.trip.start === undefined || this.trip.stops.length === 0) {
      return;
    }
    this.routing = true;
    const tasks: Promise<void>[] = [];
    for (let i = 0; i < this.trip.stops.length; i++) {
      const prev: TripStop | undefined = this.prevOf(i);
      if (prev === undefined) {
        continue;
      }
      const idx: number = i;
      tasks.push(RouteService.plan(prev, this.trip.stops[i], mode).then((leg: TripLeg) => {
        if (gen === this.legGen) {
          const copy: TripLeg[] = [...this.legs];
          copy[idx] = leg;
          this.legs = copy;
        }
      }));
    }
    Promise.all(tasks).then(() => {
      if (gen !== this.legGen) {
        return;
      }
      this.routing = false;
      if (this.trip.autoSchedule) {
        this.reschedule(0);
        this.scheduleSave();
      }
      this.revision++;
    });
  }

  /** 停顿 400ms 再写库，避免拖动时间时频繁写入 */
  private scheduleSave(): void {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.persist();
    }, 400);
  }

  private async flushSave(): Promise<void> {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
      await this.persist();
    }
  }

  private async persist(): Promise<void> {
    try {
      await TripDb.saveTrip(this.trip);
      await this.refreshBriefs();
    } catch (e) {
      hilog.error(0x0000, TAG, 'save failed: %{public}s', JSON.stringify(e));
    }
  }
}
