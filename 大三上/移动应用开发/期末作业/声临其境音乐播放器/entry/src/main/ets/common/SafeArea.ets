/**
 * 避让区工具：窗口为全屏布局时，内容需要让开状态栏和底部导航条。
 * 数据来自 API 26 的 @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA)，单位 vp，窗口变化时自动更新。
 */
import { window } from '@kit.ArkUI';

/** 顶部避让高度（vp）：取状态栏与挖孔区较大者；取不到时用 36 作兜底 */
export function topInset(a: window.UIEnvWindowAvoidAreaInfoVP | undefined): number {
  if (a === undefined || a.statusBar === undefined) {
    return 36;
  }
  return Math.max(a.statusBar.topRect.height, a.cutout?.topRect.height ?? 0);
}

/** 底部避让高度（vp）：导航指示条高度；取不到时用 20 作兜底 */
export function bottomInset(a: window.UIEnvWindowAvoidAreaInfoVP | undefined): number {
  if (a === undefined || a.navigationIndicator === undefined) {
    return 20;
  }
  return a.navigationIndicator.bottomRect.height;
}
