/**
 * 应用内相机（系统相机应用不可用时使用）：Camera Kit 预览 + 拍照。
 * 快门是 SaveButton 安全控件：点击即授权写相册，拍到的照片自动存入系统相册并绑定到当前站点。
 */
import { camera } from '@kit.CameraKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { TripStore } from '../service/TripStore';
import { PhotoService, ShotResult } from '../service/PhotoService';
import { bottomInset, topInset } from '../common/SafeArea';
import { RoundButton } from '../components/Widgets';

const TAG: string = 'CameraPage';

@ComponentV2
export struct CameraPage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Param uid: string = '';
  /** 'loading' | 'ready' | 'none'（没有摄像头） */
  @Local state: string = 'loading';
  @Local busy: boolean = false;
  @Local count: number = 0;
  @Local previewRatio: number = 3 / 4;

  private xc: XComponentController = new XComponentController();
  private input: camera.CameraInput | undefined = undefined;
  private session: camera.PhotoSession | undefined = undefined;
  private photoOut: camera.PhotoOutput | undefined = undefined;

  private ctx(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  /** 相机页黑底：状态栏图标临时改白色，离开时还原 */
  private statusBar(color: string): void {
    window.getLastWindow(this.ctx()).then((w: window.Window) => {
      w.setWindowSystemBarProperties({ statusBarContentColor: color });
    }).catch(() => {});
  }

  aboutToAppear(): void {
    this.statusBar('#FFFFFF');
    this.count = TripStore.get().findStop(this.uid)?.photos.length ?? 0;
  }

  aboutToDisappear(): void {
    this.statusBar('#17302A');
    this.release();
  }

  /** 选取与 4:3 最接近的预览/拍照规格，配置并启动拍照会话 */
  private async start(surfaceId: string): Promise<void> {
    try {
      const mgr: camera.CameraManager = camera.getCameraManager(this.ctx());
      const cams: camera.CameraDevice[] = mgr.getSupportedCameras();
      if (cams.length === 0) {
        this.state = 'none';
        return;
      }
      const back: camera.CameraDevice = cams.find((c: camera.CameraDevice) =>
        c.cameraPosition === camera.CameraPosition.CAMERA_POSITION_BACK) ?? cams[0];
      const cap: camera.CameraOutputCapability =
        mgr.getSupportedOutputCapability(back, camera.SceneMode.NORMAL_PHOTO);
      if (cap.previewProfiles.length === 0 || cap.photoProfiles.length === 0) {
        this.state = 'none';
        return;
      }
      const preview: camera.Profile = CameraPage.closest(cap.previewProfiles, 4 / 3, 1440);
      const shot: camera.Profile = CameraPage.closest(cap.photoProfiles,
        preview.size.width / preview.size.height, 99999);
      // 手机摄像头一般装成 90°，预览要竖着显示；电脑摄像头（模拟器）是 0°，保持横向
      const rotated: boolean = back.cameraOrientation % 180 === 90;
      this.previewRatio = rotated ? preview.size.height / preview.size.width : preview.size.width / preview.size.height;
      hilog.info(0x0000, TAG, 'preview %{public}dx%{public}d orientation %{public}d',
        preview.size.width, preview.size.height, back.cameraOrientation);

      this.input = mgr.createCameraInput(back);
      await this.input.open();
      const previewOut: camera.PreviewOutput = mgr.createPreviewOutput(preview, surfaceId);
      this.photoOut = mgr.createPhotoOutput(shot);
      this.photoOut.on('photoAvailable', (err: BusinessError, photo: camera.Photo) => {
        if (err) {
          this.busy = false;
          return;
        }
        this.onPhoto(photo);
      });
      this.session = mgr.createSession(camera.SceneMode.NORMAL_PHOTO) as camera.PhotoSession;
      this.session.beginConfig();
      this.session.addInput(this.input);
      this.session.addOutput(previewOut);
      this.session.addOutput(this.photoOut);
      await this.session.commitConfig();
      await this.session.start();
      this.state = 'ready';
    } catch (e) {
      hilog.error(0x0000, TAG, 'start camera failed: %{public}s', JSON.stringify(e));
      this.state = 'none';
    }
  }

  /** 在规格列表里找宽高比最接近 ratio、宽度不超过 maxW 的最大一项 */
  private static closest(list: camera.Profile[], ratio: number, maxW: number): camera.Profile {
    let best: camera.Profile = list[0];
    let bestScore: number = Number.MAX_VALUE;
    for (const p of list) {
      const r: number = p.size.width / p.size.height;
      const score: number = Math.abs(r - ratio) * 10000 - Math.min(p.size.width, maxW) / 10000;
      if (p.size.width <= maxW && score < bestScore) {
        best = p;
        bestScore = score;
      }
    }
    return best;
  }

  /** 拍照回调：取出 JPEG，存相册与沙箱，并绑定到站点 */
  private onPhoto(photo: camera.Photo): void {
    photo.main.getComponent(image.ComponentType.JPEG).then(async (c: image.Component) => {
      const buf: ArrayBuffer = c.byteBuffer.slice(0);
      photo.release();
      const res: ShotResult = await PhotoService.saveCaptured(this.ctx(), buf);
      await TripStore.get().addPhoto(this.uid, res);
      this.count = TripStore.get().findStop(this.uid)?.photos.length ?? this.count;
      this.toast(`打卡成功，照片已存入相册（共 ${this.count} 张）`);
      this.busy = false;
    }).catch((e: BusinessError) => {
      hilog.error(0x0000, TAG, 'read photo failed: %{public}s', JSON.stringify(e));
      photo.release();
      this.busy = false;
    });
  }

  private capture(): void {
    if (this.photoOut === undefined || this.busy) {
      return;
    }
    this.busy = true;
    const setting: camera.PhotoCaptureSetting = { quality: camera.QualityLevel.QUALITY_LEVEL_HIGH };
    this.photoOut.capture(setting).catch((e: BusinessError) => {
      hilog.error(0x0000, TAG, 'capture failed: %{public}s', JSON.stringify(e));
      this.busy = false;
    });
  }

  private release(): void {
    const s: camera.PhotoSession | undefined = this.session;
    const i: camera.CameraInput | undefined = this.input;
    this.session = undefined;
    this.input = undefined;
    this.photoOut = undefined;
    s?.stop().then(() => s.release()).catch(() => {});
    i?.close().catch(() => {});
  }

  private async pickInstead(): Promise<void> {
    const res: ShotResult | undefined = await PhotoService.pickFromAlbum(this.ctx());
    if (res !== undefined) {
      await TripStore.get().addPhoto(this.uid, res);
      this.toast('已从相册添加打卡照片');
      this.pathStack.pop();
    }
  }

  build() {
    NavDestination() {
      Stack() {
        Column() {
          XComponent({ type: XComponentType.SURFACE, controller: this.xc })
            .onLoad(() => {
              this.start(this.xc.getXComponentSurfaceId());
            })
            .width('100%')
            .aspectRatio(this.previewRatio)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)

        if (this.state === 'none') {
          Column({ space: 14 }) {
            SymbolGlyph($r('sys.symbol.camera_fill')).fontSize(40).fontColor(['#FFFFFF'])
            Text('没有检测到可用的摄像头').fontSize(16).fontColor('#FFFFFF')
            Button('从相册选一张打卡').onClick(() => {
              this.pickInstead();
            })
          }
        }

        // 顶栏：返回 + 本站照片数
        Row({ space: 10 }) {
          RoundButton({ icon: $r('sys.symbol.chevron_left'), btnSize: 42, onTap: () => this.pathStack.pop() })
          Blank()
          Text(`本站已打卡 ${this.count} 张`).fontSize(14).fontColor('#FFFFFF')
            .padding({ left: 12, right: 12, top: 6, bottom: 6 }).borderRadius(16).backgroundColor('rgba(0,0,0,0.45)')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: topInset(this.avoid) + 6 })
        .position({ left: 0, top: 0 })

        // 底部快门：SaveButton 安全控件，点击授权写入相册后立即拍照
        Column({ space: 10 }) {
          SaveButton({ icon: SaveIconStyle.FULL_FILLED, text: SaveDescription.SAVE_TO_GALLERY,
            buttonType: ButtonType.Capsule })
            .fontSize(16)
            .iconSize(22)
            .backgroundColor('#C8452F')
            .padding({ left: 24, right: 24, top: 14, bottom: 14 })
            .enabled(this.state === 'ready' && !this.busy)
            .onClick((_e: ClickEvent, r: SaveButtonOnClickResult) => {
              if (r === SaveButtonOnClickResult.SUCCESS) {
                this.capture();
              } else {
                this.toast('未获得保存到图库的授权');
              }
            })
          Text(this.busy ? '正在保存…' : '点击拍照，照片自动存入系统相册').fontSize(12).fontColor('#DDDDDD')
        }
        .width('100%')
        .padding({ bottom: bottomInset(this.avoid) + 24 })
        .position({ left: 0, bottom: 0 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#000000')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .hideTitleBar(true)
    .backgroundColor('#000000')
  }
}
