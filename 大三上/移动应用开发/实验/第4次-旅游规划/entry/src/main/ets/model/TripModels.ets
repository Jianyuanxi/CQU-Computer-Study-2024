/**
 * 行程数据模型（ArkTS 状态管理 V2：@ObservedV2 + @Trace，属性变化自动刷新界面）。
 * 时间统一用「当天 0 点起的分钟数」存储，便于加减与统计。
 */

/** 出行方式：决定路径规划接口和估算速度 */
export enum TravelMode {
  WALK = 0,
  BIKE = 1,
  DRIVE = 2
}

/** 一个地点（起点或目的地） */
@ObservedV2
export class TripStop {
  /** 全局唯一 id，打卡照片按它关联，调整顺序不会丢照片 */
  @Trace uid: string = '';
  @Trace name: string = '';
  /** GCJ02 坐标（与华为地图一致） */
  @Trace lat: number = 0;
  @Trace lng: number = 0;
  /** 到达时间（分钟）；起点不使用 */
  @Trace arrive: number = 0;
  /** 出发时间（分钟） */
  @Trace depart: number = 0;
  /** 该点打卡照片 */
  @Trace photos: CheckinPhoto[] = [];

  /** 停留时长（分钟） */
  stayMinutes(): number {
    return Math.max(0, this.depart - this.arrive);
  }
}

/** 一张打卡照片 */
@ObservedV2
export class CheckinPhoto {
  @Trace id: number = 0;
  @Trace stopUid: string = '';
  /** 沙箱副本路径（file://），界面显示用 */
  @Trace localUri: string = '';
  /** 系统相册中的原图 URI */
  @Trace albumUri: string = '';
  /** 拍摄时间戳（毫秒） */
  @Trace takenAt: number = 0;
}

/** 相邻两点之间的一段路 */
@ObservedV2
export class TripLeg {
  /** 距离（米） */
  @Trace distance: number = 0;
  /** 预计耗时（分钟） */
  @Trace duration: number = 0;
  /** 真实道路折线；为空时按直线绘制 */
  @Trace path: LatLngPoint[] = [];
  /** 是否来自 Map Kit 路径规划（否则为直线估算） */
  @Trace fromRoute: boolean = false;
}

/** 经纬度点（不依赖地图类型，便于存库） */
export interface LatLngPoint {
  latitude: number;
  longitude: number;
}

/** 一条行程 */
@ObservedV2
export class Trip {
  @Trace id: number = -1;
  @Trace name: string = '我的行程';
  @Trace mode: TravelMode = TravelMode.WALK;
  /** 是否按路程自动顺延后续各站时间 */
  @Trace autoSchedule: boolean = true;
  @Trace start: TripStop | undefined = undefined;
  @Trace stops: TripStop[] = [];
  @Trace createdAt: number = 0;
}

/** 行程列表里的一条摘要 */
export class TripBrief {
  id: number = -1;
  name: string = '';
  stopCount: number = 0;
  photoCount: number = 0;
  createdAt: number = 0;
}

/** 某一站的时间冲突 */
export class TimeIssue {
  /** 站点下标（stops 中） */
  index: number = 0;
  message: string = '';
}
