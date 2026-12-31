import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { Store } from '../common/Store';
import { Speaker } from '../common/Speaker';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppStorage.setOrCreate('abilityContext', this.context);
  }

  onDestroy(): void {
    Speaker.get().pause();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 沉浸式：内容延伸到状态栏和导航条下方，页面按 topPx / bottomPx 自己留白
    windowStage.getMainWindow().then((win: window.Window) => {
      win.setWindowLayoutFullScreen(true);
      const sys = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const nav = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      Store.get().topPx = sys.topRect.height;
      Store.get().bottomPx = nav.bottomRect.height;
    });
    // 先读出设置和缓存的新闻，再加载页面
    Store.get().load(this.context).catch((e: Error) => {
      hilog.error(DOMAIN, 'SpeakNews', 'load store failed %{public}s', e.message);
    }).finally(() => {
      windowStage.loadContent('pages/Index', (err) => {
        if (err.code) {
          hilog.error(DOMAIN, 'SpeakNews', 'loadContent failed %{public}s', JSON.stringify(err));
        }
      });
    });
  }
}
