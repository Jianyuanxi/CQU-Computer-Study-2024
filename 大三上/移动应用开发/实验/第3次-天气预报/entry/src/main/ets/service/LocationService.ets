/**
 * 定位当前城市：申请定位权限 → 取一次位置 → 系统逆地理编码得到城市名。
 * 逆地理编码不可用（如部分模拟器）时，名称退回「我的位置」。
 */
import { abilityAccessCtrl, common, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { geoLocationManager } from '@kit.LocationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const PERMS: Permissions[] = ['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION'];

export class LocatedPlace {
  name: string = '我的位置';
  admin: string = '';
  latitude: number = 0;
  longitude: number = 0;
}

export class LocationService {
  /** 请求权限，返回是否至少拿到模糊定位权限 */
  static async requestPermission(context: common.UIAbilityContext): Promise<boolean> {
    const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const res: PermissionRequestResult = await atManager.requestPermissionsFromUser(context, PERMS);
    return res.authResults.length > 0 && res.authResults[0] === 0;
  }

  /** 定位并解析城市名；失败抛出带中文说明的错误 */
  static async locate(context: common.UIAbilityContext): Promise<LocatedPlace> {
    const granted: boolean = await LocationService.requestPermission(context);
    if (!granted) {
      throw new Error('没有定位权限，可在系统设置中开启');
    }
    if (!geoLocationManager.isLocationEnabled()) {
      // 位置开关关着：弹系统对话框请用户一键打开
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const on: boolean = await atManager.requestGlobalSwitch(context, abilityAccessCtrl.SwitchType.LOCATION);
      if (!on) {
        throw new Error('请先打开手机的位置信息开关');
      }
    }
    const req: geoLocationManager.SingleLocationRequest = {
      locatingPriority: geoLocationManager.LocatingPriority.PRIORITY_LOCATING_SPEED,
      locatingTimeoutMs: 10000
    };
    const loc: geoLocationManager.Location = await geoLocationManager.getCurrentLocation(req);
    const place: LocatedPlace = new LocatedPlace();
    place.latitude = loc.latitude;
    place.longitude = loc.longitude;
    try {
      if (geoLocationManager.isGeocoderAvailable()) {
        const addrs: Array<geoLocationManager.GeoAddress> = await geoLocationManager.getAddressesFromLocation({
          locale: 'zh',
          latitude: loc.latitude,
          longitude: loc.longitude,
          maxItems: 1
        });
        if (addrs.length > 0) {
          const a: geoLocationManager.GeoAddress = addrs[0];
          const city: string = a.locality ?? a.subAdministrativeArea ?? a.administrativeArea ?? '';
          if (city.length > 0) {
            place.name = city.replace(/市$/, '');
          }
          place.admin = a.administrativeArea ?? '';
        }
      }
    } catch (e) {
      hilog.warn(0x0000, 'Location', 'reverse geocode failed: %{public}s', JSON.stringify(e));
    }
    return place;
  }
}
