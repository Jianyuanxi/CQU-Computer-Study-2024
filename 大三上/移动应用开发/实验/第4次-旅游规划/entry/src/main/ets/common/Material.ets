/**
 * 沉浸光感材质封装（API 26 新增 @ohos.arkui.uiMaterial）。
 * 浮在地图上的按钮、面板用系统级材质，地图透过来但文字清晰；设备不支持时退回白色半透明 + 背景模糊。
 */
import { uiMaterial } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

export class MaterialHelper {
  static supported: boolean = false;
  private static panelMat: uiMaterial.ImmersiveMaterial | undefined = undefined;
  private static buttonMat: uiMaterial.ImmersiveMaterial | undefined = undefined;

  /** 启动时调用一次：探测能力并预建材质对象 */
  static init(): void {
    try {
      MaterialHelper.supported = uiMaterial.isImmersiveMaterialSupported();
    } catch (e) {
      MaterialHelper.supported = false;
      hilog.warn(0x0000, 'Material', 'uiMaterial probe failed: %{public}s', JSON.stringify(e));
    }
    hilog.info(0x0000, 'Material', 'immersive supported=%{public}s', `${MaterialHelper.supported}`);
    if (MaterialHelper.supported) {
      MaterialHelper.panelMat = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THICK,
        materialColor: 'rgba(255,255,255,0.78)',
        applyShadow: true,
        lightEffect: { color: '#FFFFFF' }
      });
      MaterialHelper.buttonMat = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.REGULAR,
        materialColor: 'rgba(255,255,255,0.82)',
        interactive: true
      });
    }
  }

  static panel(): uiMaterial.ImmersiveMaterial | undefined {
    return MaterialHelper.panelMat;
  }

  static button(): uiMaterial.ImmersiveMaterial | undefined {
    return MaterialHelper.buttonMat;
  }

  /** 不支持材质时的退化背景色 */
  static fallbackBg(alpha: number): string {
    return MaterialHelper.supported ? 'rgba(0,0,0,0)' : `rgba(255,255,255,${alpha})`;
  }

  static fallbackBlur(): BlurStyle {
    return MaterialHelper.supported ? BlurStyle.NONE : BlurStyle.COMPONENT_THICK;
  }
}
