import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { common } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';

/** 视觉规范：白底，只用一个主色「鸿红」 */
export class Theme {
  static readonly ACCENT: string = '#E8402E';
  static readonly ACCENT_SOFT: string = '#1FE8402E';
  static readonly INK: string = '#1C1C1E';
  static readonly INK2: string = '#8E8E93';
  static readonly FILL: string = '#F2F2F4';
  static readonly BG: string = '#FFFFFF';
}

export class Pickers {
  /**
   * 调系统相机拍一张，返回图片 uri；用户取消返回空串。
   * 照片直接写进应用沙箱的 saveUri，拍完不依赖媒体库的临时读权限。
   * 设备没有系统相机（如部分模拟器）时 pick 会抛错或返回非 0，由调用方提示。
   */
  static async takePhoto(ctx: common.Context): Promise<string> {
    const path = `${ctx.cacheDir}/camera_${Date.now()}.jpg`;
    const f = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
    fileIo.closeSync(f);
    const profile: cameraPicker.PickerProfile = {
      cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK,
      saveUri: fileUri.getUriFromPath(path)
    };
    const result = await cameraPicker.pick(ctx, [cameraPicker.PickerMediaType.PHOTO], profile);
    if (result.resultCode !== 0 || fileIo.statSync(path).size === 0) {
      fileIo.unlinkSync(path);
      return '';
    }
    return result.resultUri || fileUri.getUriFromPath(path);
  }

  /** 调系统图库选一张，免申请相册权限 */
  static async pickPhoto(): Promise<string> {
    const option = new photoAccessHelper.PhotoSelectOptions();
    option.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
    option.maxSelectNumber = 1;
    const picker = new photoAccessHelper.PhotoViewPicker();
    const res = await picker.select(option);
    return res.photoUris.length > 0 ? res.photoUris[0] : '';
  }
}
