/**
 * 应用入口 Ability：初始化曲库与播放服务，设置深色模式和全屏窗口，
 * 并接收桌面卡片按钮（播放/暂停、上一首、下一首）的调用。
 */
import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { rpc } from '@kit.IPCKit';
import { Library } from '../model/Library';
import { Player } from '../model/Player';
import { OnlineFill, FILL_VER } from '../model/OnlineFill';
import { CardSync } from '../model/CardSync';
import { Stats } from '../model/Stats';
import { fileIo as fs } from '@kit.CoreFileKit';
import { MaterialHelper } from '../common/Material';

/** call 事件的返回值：卡片不需要结果，回一个空对象 */
class Ack implements rpc.Parcelable {
  /** 卡片按钮调用的回执（内容为空，只表示收到） */
  marshalling(seq: rpc.MessageSequence): boolean {
    return true;
  }

  unmarshalling(seq: rpc.MessageSequence): boolean {
    return true;
  }
}

/** 应用主 Ability：UI 窗口创建在 onWindowStageCreate，数据服务在 onCreate（卡片可能无窗口拉起） */
export default class EntryAbility extends UIAbility {
  // 曲库初始化完成的 Promise：卡片按钮的命令要等它完成才能执行，否则曲库为空
  private ready: Promise<void> = Promise.resolve();

  /** 初始化播放服务、曲库、统计、联网补全，注册桌面卡片按钮 */
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0, 'Entry', 'onCreate');
    // 应用固定深色模式：系统材质（悬浮页签、弹窗）都按深色渲染，和深色界面一致
    this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    // 播放服务和曲库放在 onCreate 初始化：桌面卡片的按钮会在后台拉起应用（没有窗口），也要能直接播放
    CardSync.dir = this.context.filesDir;
    Stats.get().init(this.context.filesDir);
    // 用回调解耦：曲库分析完后通知播放器加载频谱，二者不必互相 import
    Library.get().onAnalyzed = (id: string) => Player.get().reloadSpecIf(id);
    // 播放器初始化（AVSession 等）异步进行，不阻塞 onCreate
    Player.get().init(this.context);
    // 联网补全完一首后，若正是当前播放的歌就刷新歌词/配色/卡片
    OnlineFill.get().onFilled = (id: string) => Player.get().refreshIf(id);
    this.ready = Library.get().init(this.context).then(() => {
      // 补全规则升级过就重新补一遍（版本号存在 files/fill.ver）
      const verFile: string = `${this.context.filesDir}/fill.ver`;
      // 没有版本文件按 1 处理（最早的规则版本）
      const old: number = fs.accessSync(verFile) ? Number(fs.readTextSync(verFile)) : 1;
      OnlineFill.get().upgrade(old);
      const f: fs.File = fs.openSync(verFile, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, String(FILL_VER));
      fs.closeSync(f);
      // 把缺歌词/封面/歌手的歌放进后台补全队列
      OnlineFill.get().enqueueMissing();
      Player.get().restoreLast();   // 迷你条和桌面卡片显示上次听的歌
    });
    // 桌面卡片按钮：toggle 播放/暂停，prev / next 切歌
    for (const m of ['toggle', 'prev', 'next']) {
      try {
        // 以 call 方式接收卡片按钮；返回空回执即可
        this.callee.on(m, (data: rpc.MessageSequence): rpc.Parcelable => {
          // 等曲库就绪再执行，否则后台刚被拉起时没有歌可放
          this.ready.then(() => Player.get().cardCommand(m));
          return new Ack();
        });
      } catch (e) {
        hilog.warn(0, 'Entry', 'callee %{public}s fail', m);
      }
    }
  }

  /** 应用退出：保存听歌统计，注销卡片按钮回调 */
  onDestroy(): void {
    Stats.get().save();
    for (const m of ['toggle', 'prev', 'next']) {
      try {
        this.callee.off(m);
      } catch (e) {
        // 没注册成功时忽略
      }
    }
  }

  /** 创建窗口：全屏沉浸，加载首页 */
  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 探测沉浸光感材质是否可用（部分模拟器不支持，会退化为普通模糊）
    MaterialHelper.init();
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0, 'Entry', 'loadContent fail %{public}s', JSON.stringify(err));
        return;
      }
      // 全面沉浸：内容铺到状态栏和导航条下面，状态栏文字用浅色
      const win: window.Window = windowStage.getMainWindowSync();
      // 全屏布局 + 浅色系统栏文字，配合深色界面；各页面自行用避让区让开状态栏/导航条
      win.setWindowLayoutFullScreen(true);
      win.setWindowSystemBarProperties({ statusBarContentColor: '#FFFFFF', navigationBarContentColor: '#FFFFFF' });
      win.setWindowBackgroundColor('#0B0A0F');
    });
  }
}
