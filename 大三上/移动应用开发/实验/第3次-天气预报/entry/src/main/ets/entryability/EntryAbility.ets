import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { MaterialHelper } from '../common/Material';
import { WeatherDb } from '../service/WeatherDb';
import { WeatherStore } from '../service/WeatherStore';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    // 探测沉浸光感材质能力；打开数据库后载入城市与缓存（首页先显示缓存，再后台刷新）
    MaterialHelper.init();
    WeatherDb.init(this.context)
      .then(() => WeatherStore.get().load())
      .catch((e: Error) => {
        hilog.error(DOMAIN, 'testTag', 'Store init failed: %{public}s', JSON.stringify(e));
      });

    // 沉浸式窗口：天空背景铺满状态栏与导航条区域，系统栏文字改为白色
    try {
      const mainWin: window.Window = windowStage.getMainWindowSync();
      mainWin.setWindowLayoutFullScreen(true);
      mainWin.setWindowSystemBarProperties({ statusBarContentColor: '#FFFFFF' });
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set immersive window. Cause: %{public}s', JSON.stringify(err));
    }

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // 回到前台：超过 30 分钟的缓存自动更新
    const store: WeatherStore = WeatherStore.get();
    if (store.ready) {
      store.refreshStale();
    }
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
