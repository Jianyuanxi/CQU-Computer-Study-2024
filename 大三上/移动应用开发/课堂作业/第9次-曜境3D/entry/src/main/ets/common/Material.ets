/**
 * 沉浸光感材质封装（API 26 新增 @ohos.arkui.uiMaterial）。
 * 设备支持时给卡片加系统级玻璃材质；不支持时（部分模拟器）退回普通背景模糊，外观保持一致。
 */
import { uiMaterial } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

export class MaterialHelper {
  /** 当前设备是否支持沉浸式材质 */
  static supported: boolean = false;

  private static cardMat: uiMaterial.ImmersiveMaterial | undefined = undefined;
  private static buttonMat: uiMaterial.ImmersiveMaterial | undefined = undefined;

  /** 启动时调用一次：探测能力并预建材质对象 */
  static init(): void {
    try {
      MaterialHelper.supported = uiMaterial.isImmersiveMaterialSupported();
    } catch (e) {
      MaterialHelper.supported = false;
      hilog.warn(0x0000, 'Material', 'uiMaterial probe failed: %{public}s', JSON.stringify(e));
    }
    if (MaterialHelper.supported) {
      MaterialHelper.cardMat = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THIN,
        materialColor: 'rgba(255,255,255,0.10)',
        applyShadow: true,
        lightEffect: { color: '#FFFFFF' }
      });
      MaterialHelper.buttonMat = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.REGULAR,
        materialColor: 'rgba(255,255,255,0.14)',
        interactive: true
      });
    }
  }

  /** 卡片材质 */
  static card(): uiMaterial.ImmersiveMaterial | undefined {
    return MaterialHelper.cardMat;
  }

  /** 按钮材质：带按压反馈 */
  static button(): uiMaterial.ImmersiveMaterial | undefined {
    return MaterialHelper.buttonMat;
  }

  /** 不支持材质时的退化背景色 */
  static fallbackBg(alpha: number): string {
    return MaterialHelper.supported ? 'rgba(0,0,0,0)' : `rgba(255,255,255,${alpha})`;
  }

  /** 不支持材质时的退化模糊 */
  static fallbackBlur(): BlurStyle {
    return MaterialHelper.supported ? BlurStyle.NONE : BlurStyle.BACKGROUND_THIN;
  }
}
