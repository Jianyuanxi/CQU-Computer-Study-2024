/**
 * 拍照打卡的照片存取：
 * 1. 优先调用系统相机（CameraPicker），系统自动把照片存入相册并返回相册 URI；
 * 2. 设备没有系统相机应用时（如模拟器）抛出 CAMERA_UNAVAILABLE，由调用方改用应用内相机页（CameraPage）；
 * 3. 应用内拍到的 JPEG 通过安全控件授权后写入系统相册（saveToAlbum）；
 * 每张照片另复制一份到应用沙箱，保证之后随时能显示（不依赖临时授权）。
 */
import { camera, cameraPicker } from '@kit.CameraKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

export const CAMERA_UNAVAILABLE: string = 'CAMERA_UNAVAILABLE';

export class ShotResult {
  albumUri: string = '';
  localUri: string = '';
}

export class PhotoService {
  /** 调系统相机拍一张；用户取消返回 undefined，系统相机不可用时抛 CAMERA_UNAVAILABLE */
  static async shoot(ctx: common.UIAbilityContext): Promise<ShotResult | undefined> {
    const profile: cameraPicker.PickerProfile = {
      cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK
    };
    const r: cameraPicker.PickerResult =
      await cameraPicker.pick(ctx, [cameraPicker.PickerMediaType.PHOTO], profile);
    hilog.info(0x0000, 'Photo', 'picker resultCode=%{public}d', r.resultCode);
    if (r.resultCode !== 0) {
      // 拉起系统相机失败（不是用户取消）
      throw new Error(CAMERA_UNAVAILABLE);
    }
    if (r.resultUri === undefined || r.resultUri.length === 0) {
      return undefined;
    }
    const res: ShotResult = new ShotResult();
    res.albumUri = r.resultUri;
    res.localUri = PhotoService.copyToSandbox(ctx, r.resultUri);
    return res;
  }

  /** 应用内相机拍到的 JPEG：写入沙箱，再写入系统相册（须在 SaveButton 授权后 10 秒内调用） */
  static async saveCaptured(ctx: common.UIAbilityContext, jpeg: ArrayBuffer): Promise<ShotResult> {
    const res: ShotResult = new ShotResult();
    const dest: string = `${PhotoService.photoDir(ctx)}/IMG_${Date.now()}.jpg`;
    const f: fileIo.File = fileIo.openSync(dest, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
    fileIo.writeSync(f.fd, jpeg);
    fileIo.closeSync(f);
    res.localUri = fileUri.getUriFromPath(dest);
    try {
      const helper: photoAccessHelper.PhotoAccessHelper = photoAccessHelper.getPhotoAccessHelper(ctx);
      const uri: string = await helper.createAsset(photoAccessHelper.PhotoType.IMAGE, 'jpg');
      const af: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
      await fileIo.write(af.fd, jpeg);
      await fileIo.close(af);
      res.albumUri = uri;
    } catch (e) {
      hilog.warn(0x0000, 'Photo', 'save to album failed: %{public}s', JSON.stringify(e));
      res.albumUri = res.localUri;
    }
    return res;
  }

  /** 示例行程用：把 rawfile 里的风景图复制进沙箱（不写系统相册），返回 file:// URI */
  static copyRawToSandbox(ctx: common.UIAbilityContext, rawPath: string, seq: number): string {
    const data: Uint8Array = ctx.resourceManager.getRawFileContentSync(rawPath);
    const dest: string = `${PhotoService.photoDir(ctx)}/IMG_demo_${Date.now()}_${seq}.jpg`;
    const f: fileIo.File = fileIo.openSync(dest, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
    fileIo.writeSync(f.fd, data.buffer as ArrayBuffer);
    fileIo.closeSync(f);
    return fileUri.getUriFromPath(dest);
  }

  /** 没有摄像头时的兜底：从相册选一张作为打卡照片 */
  static async pickFromAlbum(ctx: common.UIAbilityContext): Promise<ShotResult | undefined> {
    const opt: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
    opt.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
    opt.maxSelectNumber = 1;
    const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
    const r: photoAccessHelper.PhotoSelectResult = await picker.select(opt);
    if (r.photoUris.length === 0) {
      return undefined;
    }
    const res: ShotResult = new ShotResult();
    res.albumUri = r.photoUris[0];
    res.localUri = PhotoService.copyToSandbox(ctx, r.photoUris[0]);
    return res;
  }

  private static photoDir(ctx: common.UIAbilityContext): string {
    const dir: string = `${ctx.filesDir}/photos`;
    if (!fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir);
    }
    return dir;
  }

  /** 复制到 filesDir/photos，返回 file:// URI；复制失败时直接用相册 URI */
  static copyToSandbox(ctx: common.UIAbilityContext, src: string): string {
    try {
      const dest: string = `${PhotoService.photoDir(ctx)}/IMG_${Date.now()}.jpg`;
      const inFile: fileIo.File = fileIo.openSync(src, fileIo.OpenMode.READ_ONLY);
      const outFile: fileIo.File = fileIo.openSync(dest, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
      fileIo.copyFileSync(inFile.fd, outFile.fd);
      fileIo.closeSync(inFile);
      fileIo.closeSync(outFile);
      return fileUri.getUriFromPath(dest);
    } catch (e) {
      hilog.warn(0x0000, 'Photo', 'copy to sandbox failed: %{public}s', JSON.stringify(e));
      return src;
    }
  }

  /** 删除沙箱副本（相册原图保留） */
  static removeLocal(uris: string[]): void {
    for (const u of uris) {
      if (!u.startsWith('file://') || u.indexOf('/photos/IMG_') < 0) {
        continue;
      }
      try {
        const path: string = new fileUri.FileUri(u).path;
        if (fileIo.accessSync(path)) {
          fileIo.unlinkSync(path);
        }
      } catch (e) {
        hilog.warn(0x0000, 'Photo', 'remove failed: %{public}s', JSON.stringify(e));
      }
    }
  }
}
