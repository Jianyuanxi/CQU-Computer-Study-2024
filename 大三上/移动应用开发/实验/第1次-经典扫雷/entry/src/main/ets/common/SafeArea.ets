import { window, display } from '@kit.ArkUI';

/**
 * 安全区高度（vp）。窗口全屏布局后，背景延伸到状态栏和底部导航条，
 * 页面内容用这里的高度做内边距，避免被系统栏遮挡。
 */
@ObservedV2
export class SafeArea {
  // 懒加载单例，确保实例在 @ObservedV2 装饰后创建，可被界面观察
  private static inst: SafeArea | undefined = undefined;

  static get instance(): SafeArea {
    if (SafeArea.inst === undefined) {
      SafeArea.inst = new SafeArea();
    }
    return SafeArea.inst;
  }
  @Trace top: number = 36;
  @Trace bottom: number = 24;

  /** 读取并监听窗口避让区域 */
  bind(win: window.Window): void {
    this.update(win);
    win.on('avoidAreaChange', () => this.update(win));
  }

  private update(win: window.Window): void {
    try {
      const density = display.getDefaultDisplaySync().densityPixels;
      const sys = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const nav = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.top = sys.topRect.height / density;
      this.bottom = nav.bottomRect.height / density;
    } catch (e) {
      console.warn('read avoid area failed');
    }
  }
}
