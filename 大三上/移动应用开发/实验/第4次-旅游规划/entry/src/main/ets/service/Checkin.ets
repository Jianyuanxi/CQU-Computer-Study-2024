/**
 * 拍照打卡流程（详情页底栏、相册悬浮按钮共用）：
 * 先确认相机权限 → 调系统相机拍照并存入相册 → 照片与站点绑定；
 * 设备没有系统相机应用（如模拟器）时跳到应用内相机页。
 */
import { common } from '@kit.AbilityKit';
import { TripStore } from './TripStore';
import { PhotoService, ShotResult } from './PhotoService';
import { CAMERA_PERM, PermissionService } from './PermissionService';

export async function checkinAt(ui: UIContext, uid: string, nav: NavPathStack): Promise<void> {
  const ctx: common.UIAbilityContext = ui.getHostContext() as common.UIAbilityContext;
  if (!PermissionService.granted(CAMERA_PERM)) {
    const ok: boolean = await PermissionService.requestOnSetting(ctx, [CAMERA_PERM]);
    if (!ok) {
      ui.getPromptAction().showToast({ message: '需要相机权限才能拍照打卡', duration: 2000 });
      return;
    }
  }
  try {
    const shot: ShotResult | undefined = await PhotoService.shoot(ctx);
    if (shot !== undefined) {
      const store: TripStore = TripStore.get();
      await store.addPhoto(uid, shot);
      const n: number = store.findStop(uid)?.photos.length ?? 0;
      ui.getPromptAction().showToast({ message: `打卡成功，已存入相册（这一站共 ${n} 张）`, duration: 2000 });
    }
  } catch (e) {
    nav.pushPathByName('camera', uid);
  }
}
