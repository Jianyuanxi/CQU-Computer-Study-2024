/**
 * 动态权限：启动时一次性申请位置与相机权限（用户授权弹窗由系统提供）。
 * 相册写入走系统相机自动保存，属于系统代为保存的安全控件路径，不需要应用持有相册读写权限。
 */
import { abilityAccessCtrl, bundleManager, common, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

export const LOCATION_PERMS: Permissions[] = ['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION'];
export const CAMERA_PERM: Permissions = 'ohos.permission.CAMERA';

export class PermissionResult {
  location: boolean = false;
  camera: boolean = false;
}

export class PermissionService {
  /** 查询某权限当前是否已授予 */
  static granted(perm: Permissions): boolean {
    try {
      const info: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      return atManager.checkAccessTokenSync(info.appInfo.accessTokenId, perm) ===
        abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (e) {
      return false;
    }
  }

  /** 申请位置 + 相机权限，返回各项结果 */
  static async requestAll(ctx: common.UIAbilityContext): Promise<PermissionResult> {
    const res: PermissionResult = new PermissionResult();
    const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const perms: Permissions[] = [...LOCATION_PERMS, CAMERA_PERM];
    try {
      const r: PermissionRequestResult = await atManager.requestPermissionsFromUser(ctx, perms);
      for (let i = 0; i < r.permissions.length; i++) {
        const ok: boolean = r.authResults[i] === 0;
        if (r.permissions[i] === 'ohos.permission.APPROXIMATELY_LOCATION') {
          res.location = ok;
        } else if (r.permissions[i] === CAMERA_PERM) {
          res.camera = ok;
        }
      }
    } catch (e) {
      hilog.error(0x0000, 'Permission', 'request failed: %{public}s', JSON.stringify(e));
    }
    return res;
  }

  /** 用户曾拒绝时，二次拉起系统设置弹窗 */
  static async requestOnSetting(ctx: common.UIAbilityContext, perms: Permissions[]): Promise<boolean> {
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const r: abilityAccessCtrl.GrantStatus[] = await atManager.requestPermissionOnSetting(ctx, perms);
      return r.every((s: abilityAccessCtrl.GrantStatus) => s === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED);
    } catch (e) {
      return false;
    }
  }
}
