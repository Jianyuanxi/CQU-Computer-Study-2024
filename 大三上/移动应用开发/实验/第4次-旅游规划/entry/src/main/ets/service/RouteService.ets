/**
 * 路线服务：优先调用 Map Kit 路径规划（navi）拿真实道路距离、耗时和折线；
 * 网络或服务不可用时退回直线距离 × 路面系数，按出行方式速度估算耗时。
 */
import { map, mapCommon, navi } from '@kit.MapKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LatLngPoint, TravelMode, TripLeg, TripStop } from '../model/TripModels';
import { haversine, ROAD_FACTOR, speedOf } from '../common/Geo';

/** 已算过的路段缓存：key = 起终点坐标 + 方式 */
const cache: Map<string, TripLeg> = new Map<string, TripLeg>();

function keyOf(a: TripStop, b: TripStop, mode: TravelMode): string {
  return `${a.lat.toFixed(5)},${a.lng.toFixed(5)}>${b.lat.toFixed(5)},${b.lng.toFixed(5)}#${mode}`;
}

export class RouteService {
  /** 直线估算（立即可用） */
  static estimate(a: TripStop, b: TripStop, mode: TravelMode): TripLeg {
    const leg: TripLeg = new TripLeg();
    const straight: number = haversine(a.lat, a.lng, b.lat, b.lng);
    leg.distance = straight * ROAD_FACTOR;
    leg.duration = Math.max(1, Math.round(leg.distance / speedOf(mode)));
    leg.fromRoute = false;
    return leg;
  }

  /** 直线距离（米），用于「任意两站之间距离」 */
  static straight(a: TripStop, b: TripStop): number {
    const from: mapCommon.LatLng = { latitude: a.lat, longitude: a.lng };
    const to: mapCommon.LatLng = { latitude: b.lat, longitude: b.lng };
    try {
      return map.calculateDistance(from, to);
    } catch (e) {
      return haversine(a.lat, a.lng, b.lat, b.lng);
    }
  }

  /**
   * 真实路径规划；失败返回估算值。
   * 冷启动时 Map Kit 服务尚未就绪会报 401，间隔 1.5s、3s 各重试一次。
   */
  static async plan(a: TripStop, b: TripStop, mode: TravelMode): Promise<TripLeg> {
    const key: string = keyOf(a, b, mode);
    const hit: TripLeg | undefined = cache.get(key);
    if (hit !== undefined) {
      return hit;
    }
    for (const wait of [0, 1500, 3000]) {
      if (wait > 0) {
        await new Promise<void>((resolve: () => void) => setTimeout(resolve, wait));
      }
      const leg: TripLeg | undefined = await RouteService.request(a, b, mode);
      if (leg !== undefined) {
        cache.set(key, leg);
        return leg;
      }
    }
    return RouteService.estimate(a, b, mode);
  }

  /** 单次请求；失败或无结果返回 undefined */
  private static async request(a: TripStop, b: TripStop, mode: TravelMode): Promise<TripLeg | undefined> {
    const params: navi.RouteParams = {
      origins: [{ latitude: a.lat, longitude: a.lng }],
      destination: { latitude: b.lat, longitude: b.lng },
      language: 'zh_CN'
    };
    try {
      let result: navi.RouteResult;
      if (mode === TravelMode.DRIVE) {
        result = await navi.getDrivingRoutes(params);
      } else if (mode === TravelMode.BIKE) {
        result = await navi.getCyclingRoutes(params);
      } else {
        result = await navi.getWalkingRoutes(params);
      }
      if (result.routes.length === 0) {
        return undefined;
      }
      const route: navi.Route = result.routes[0];
      const leg: TripLeg = new TripLeg();
      let dist: number = 0;
      let secs: number = 0;
      for (const step of route.steps) {
        dist += step.distance ?? 0;
        secs += step.duration ?? 0;
      }
      leg.distance = dist;
      leg.duration = Math.max(1, Math.round(secs / 60));
      leg.path = (route.overviewPolyline ?? []).map((p: mapCommon.LatLng): LatLngPoint => {
        return { latitude: p.latitude, longitude: p.longitude };
      });
      leg.fromRoute = dist > 0;
      return leg.fromRoute ? leg : undefined;
    } catch (e) {
      hilog.warn(0x0000, 'Route', 'navi failed: %{public}s', JSON.stringify(e));
      return undefined;
    }
  }
}
