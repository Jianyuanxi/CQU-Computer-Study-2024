/**
 * 定位服务（Location Kit）：取当前位置并从 WGS84 转为华为地图在中国大陆使用的 GCJ02 坐标。
 */
import { geoLocationManager } from '@kit.LocationKit';
import { map, mapCommon } from '@kit.MapKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

export class LocationService {
  /** 获取一次当前位置（GCJ02），失败返回 undefined */
  static async current(): Promise<mapCommon.LatLng | undefined> {
    try {
      if (!geoLocationManager.isLocationEnabled()) {
        hilog.warn(0x0000, 'Location', 'location switch off');
        return undefined;
      }
      const req: geoLocationManager.SingleLocationRequest = {
        locatingPriority: geoLocationManager.LocatingPriority.PRIORITY_LOCATING_SPEED,
        locatingTimeoutMs: 8000
      };
      const loc: geoLocationManager.Location = await geoLocationManager.getCurrentLocation(req);
      const wgs: mapCommon.LatLng = { latitude: loc.latitude, longitude: loc.longitude };
      return map.convertCoordinateSync(mapCommon.CoordinateType.WGS84, mapCommon.CoordinateType.GCJ02, wgs);
    } catch (e) {
      hilog.error(0x0000, 'Location', 'getCurrentLocation failed: %{public}s', JSON.stringify(e));
      return undefined;
    }
  }

  private static watcher: ((loc: geoLocationManager.Location) => void) | undefined = undefined;

  /** 持续定位：位置变化（约 3 秒一次）时回调 GCJ02 坐标 */
  static watch(cb: (p: mapCommon.LatLng) => void): void {
    LocationService.unwatch();
    const req: geoLocationManager.ContinuousLocationRequest = {
      interval: 3,
      locationScenario: geoLocationManager.UserActivityScenario.NAVIGATION
    };
    LocationService.watcher = (loc: geoLocationManager.Location): void => {
      const wgs: mapCommon.LatLng = { latitude: loc.latitude, longitude: loc.longitude };
      cb(map.convertCoordinateSync(mapCommon.CoordinateType.WGS84, mapCommon.CoordinateType.GCJ02, wgs));
    };
    try {
      geoLocationManager.on('locationChange', req, LocationService.watcher);
    } catch (e) {
      hilog.error(0x0000, 'Location', 'watch failed: %{public}s', JSON.stringify(e));
    }
  }

  static unwatch(): void {
    if (LocationService.watcher !== undefined) {
      try {
        geoLocationManager.off('locationChange', LocationService.watcher);
      } catch (e) {
        hilog.warn(0x0000, 'Location', 'unwatch failed');
      }
      LocationService.watcher = undefined;
    }
  }

  /** 系统最近一次缓存的位置，速度快，用于启动时先聚焦 */
  static last(): mapCommon.LatLng | undefined {
    try {
      const loc: geoLocationManager.Location = geoLocationManager.getLastLocation();
      const wgs: mapCommon.LatLng = { latitude: loc.latitude, longitude: loc.longitude };
      return map.convertCoordinateSync(mapCommon.CoordinateType.WGS84, mapCommon.CoordinateType.GCJ02, wgs);
    } catch (e) {
      return undefined;
    }
  }
}
