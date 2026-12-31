import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { LocalStore } from '../common/LocalStore';
import { Urls } from '../common/Theme';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppStorage.setOrCreate('abilityContext', this.context);
    LocalStore.init(this.context);
    // 启动即预热：初始化网页内核并预连接教务站，切到「教务」时少等一次建连
    try {
      webview.WebviewController.initializeWebEngine();
      webview.WebviewController.prepareForPageLoad(Urls.HOME, true, 2);
      webview.WebviewController.prepareForPageLoad('https://sso.cqu.edu.cn/', true, 1);
    } catch (e) {
      hilog.warn(DOMAIN, 'CquWeb', 'web warm-up failed');
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 沉浸式：网页延伸到状态栏下方，页面用 topPx / bottomPx 自己留出安全区
    windowStage.getMainWindow().then((win: window.Window) => {
      win.setWindowLayoutFullScreen(true);
      AppStorage.setOrCreate('mainWindow', win);
      const sys = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const nav = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      AppStorage.setOrCreate('topPx', sys.topRect.height);
      AppStorage.setOrCreate('bottomPx', nav.bottomRect.height);
    });
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'CquWeb', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
      }
    });
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } catch (err) {
      hilog.error(DOMAIN, 'CquWeb', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }
}
