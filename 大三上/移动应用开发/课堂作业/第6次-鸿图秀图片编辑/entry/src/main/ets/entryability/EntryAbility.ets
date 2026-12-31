import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { systemShare } from '@kit.ShareKit';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppStorage.setOrCreate('abilityContext', this.context);
    this.handleShareWant(want);
  }

  // 应用已在后台时，再次收到其他应用分享
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.handleShareWant(want);
  }

  /** 解析其他应用通过系统分享面板发来的图片，写入 AppStorage，由首页跳到编辑页 */
  private handleShareWant(want: Want): void {
    if (want.action !== 'ohos.want.action.sendData') {
      return;
    }
    systemShare.getSharedData(want).then((data: systemShare.SharedData) => {
      const records = data.getRecords();
      for (const r of records) {
        if (r.uri) {
          hilog.info(DOMAIN, 'HongTuXiu', 'received share uri %{public}s', r.uri);
          AppStorage.setOrCreate('sharedUri', r.uri);
          return;
        }
      }
    }).catch((err: Error) => {
      hilog.error(DOMAIN, 'HongTuXiu', 'getSharedData failed %{public}s', JSON.stringify(err));
    });
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 沉浸式：内容延伸到状态栏下方，页面用 topPx 自己留出顶部安全区
    windowStage.getMainWindow().then((win: window.Window) => {
      win.setWindowLayoutFullScreen(true);
      const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      AppStorage.setOrCreate('topPx', area.topRect.height);
    });
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'HongTuXiu', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
      }
    });
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'HongTuXiu', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }
}
