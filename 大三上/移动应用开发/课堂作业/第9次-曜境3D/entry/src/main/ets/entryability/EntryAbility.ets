import { ConfigurationConstant, UIAbility } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { MaterialHelper } from '../common/Material';

const DOMAIN = 0x3D01;
const TAG = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  onCreate(): void {
    this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    MaterialHelper.init();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 全面沉浸：页面铺满整个屏幕，状态栏文字用白色
    const win = windowStage.getMainWindowSync();
    win.setWindowLayoutFullScreen(true).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, 'full screen failed: %{public}s', err.message);
    });
    win.setWindowSystemBarProperties({ statusBarContentColor: '#FFFFFF' }).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, 'system bar failed: %{public}s', err.message);
    });
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'load content failed: %{public}s', JSON.stringify(err));
      }
    });
  }
}
