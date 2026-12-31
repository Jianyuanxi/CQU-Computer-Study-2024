import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import {
  DEFAULT_TEXT,
  K_BG_COLOR,
  K_BOLD,
  K_FONT_SIZE,
  K_RTL,
  K_SAFE_BOTTOM,
  K_SAFE_TOP,
  K_SPEED,
  K_TEXT,
  K_TEXT_COLOR
} from '../model/Settings';
import { loadSettings } from '../model/SettingsPersistence';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    PersistentStorage.persistProp(K_TEXT, DEFAULT_TEXT);
    PersistentStorage.persistProp(K_FONT_SIZE, 48);
    PersistentStorage.persistProp(K_SPEED, 120);
    PersistentStorage.persistProp(K_TEXT_COLOR, '#FFFFFF');
    PersistentStorage.persistProp(K_BG_COLOR, '#000000');
    PersistentStorage.persistProp(K_RTL, true);
    PersistentStorage.persistProp(K_BOLD, false);
    this.restoreSettings();

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  private updateAvoidArea(mainWindow: window.Window): void {
    try {
      const systemArea: window.AvoidArea = mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const indicatorArea: window.AvoidArea =
        mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const bottomPx: number = Math.max(systemArea.bottomRect.height, indicatorArea.bottomRect.height);
      AppStorage.setOrCreate(K_SAFE_TOP, px2vp(systemArea.topRect.height));
      AppStorage.setOrCreate(K_SAFE_BOTTOM, px2vp(bottomPx));
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to read avoid area. Cause: %{public}s', JSON.stringify(err));
    }
  }

  private async restoreSettings(): Promise<void> {
    try {
      const settings = await loadSettings(this.context);
      AppStorage.setOrCreate(K_TEXT, settings.text);
      AppStorage.setOrCreate(K_FONT_SIZE, settings.fontSize);
      AppStorage.setOrCreate(K_SPEED, settings.speed);
      AppStorage.setOrCreate(K_TEXT_COLOR, settings.textColor);
      AppStorage.setOrCreate(K_BG_COLOR, settings.bgColor);
      AppStorage.setOrCreate(K_RTL, settings.rightToLeft);
      AppStorage.setOrCreate(K_BOLD, settings.bold);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to restore settings. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    windowStage.getMainWindow().then((mainWindow: window.Window): void => {
      mainWindow.setPreferredOrientation(window.Orientation.AUTO_ROTATION);
      // 内容铺满整块屏幕（含状态栏/导航条区域），再由页面按避让区补内边距
      mainWindow.setWindowLayoutFullScreen(true).then((): void => {
        mainWindow.setWindowSystemBarProperties({
          statusBarColor: '#0B1020',
          statusBarContentColor: '#FFFFFF',
          navigationBarColor: '#0B1020',
          navigationBarContentColor: '#FFFFFF'
        });
        this.updateAvoidArea(mainWindow);
      });
      mainWindow.on('avoidAreaChange', (): void => {
        this.updateAvoidArea(mainWindow);
      });
    });

    windowStage.loadContent('pages/Index', (err: BusinessError): void => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
