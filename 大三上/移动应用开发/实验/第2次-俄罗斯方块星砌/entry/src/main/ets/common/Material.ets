/**
 * 沉浸式材质封装（API 26 新增 @ohos.arkui.uiMaterial）。
 * 设备支持时给面板加系统级毛玻璃材质；不支持时（如低算力设备/部分模拟器）退回普通背景模糊，保证外观一致。
 */
import { uiMaterial } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

export class MaterialHelper {
  /** 当前设备是否支持沉浸式材质 */
  static supported: boolean = false;
  /** 设备材质等级描述 */
  static levelText: string = '未知';
  /** 应用材质开关状态描述 */
  static stateText: string = '未知';

  private static panelMat: uiMaterial.ImmersiveMaterial | undefined = undefined;
  private static thinMat: uiMaterial.ImmersiveMaterial | undefined = undefined;
  private static buttonMat: uiMaterial.ImmersiveMaterial | undefined = undefined;

  /** 启动时调用一次，探测能力并预建材质对象 */
  static init(): void {
    try {
      MaterialHelper.supported = uiMaterial.isImmersiveMaterialSupported();
      const level: uiMaterial.MaterialLevel = uiMaterial.getGlobalMaterialLevel();
      MaterialHelper.levelText = level === uiMaterial.MaterialLevel.EXQUISITE ? '高（EXQUISITE）'
        : level === uiMaterial.MaterialLevel.GENTLE ? '中（GENTLE）' : '低（SMOOTH）';
      const info: uiMaterial.MaterialInfo = uiMaterial.getMaterialInfo();
      MaterialHelper.stateText = info.state === uiMaterial.MaterialState.ENABLE ? '已启用'
        : info.state === uiMaterial.MaterialState.DISABLE ? '已禁用' : '默认';
    } catch (e) {
      MaterialHelper.supported = false;
      hilog.warn(0x0000, 'Material', 'uiMaterial probe failed: %{public}s', JSON.stringify(e));
    }
    if (MaterialHelper.supported) {
      MaterialHelper.panelMat = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THIN,
        materialColor: 'rgba(40,50,110,0.18)',
        applyShadow: true
      });
      MaterialHelper.thinMat = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        materialColor: 'rgba(120,200,255,0.10)',
        applyShadow: false
      });
      MaterialHelper.buttonMat = new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.REGULAR,
        materialColor: 'rgba(127,231,255,0.12)',
        interactive: true,
        lightEffect: { color: '#BFF4FF' }
      });
    }
  }

  /** 面板材质 */
  static panel(): uiMaterial.ImmersiveMaterial | undefined {
    return MaterialHelper.panelMat;
  }

  /** 超薄材质（HUD 小卡片） */
  static thin(): uiMaterial.ImmersiveMaterial | undefined {
    return MaterialHelper.thinMat;
  }

  /** 按钮材质：带按压形变与光感反馈 */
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
