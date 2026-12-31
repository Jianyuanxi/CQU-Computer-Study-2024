import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { url as urlKit } from '@kit.ArkTS';
import { deviceInfo } from '@kit.BasicServicesKit';import { SymbolGlyphModifier, window, display, uiMaterial } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import { Theme, Urls } from '../common/Theme';
import { Credential, CredentialStore } from '../common/CredentialStore';
import { LocalStore, PageItem } from '../common/LocalStore';
import { Inject } from '../common/Inject';

/** 注册到网页 window.cquBridge 的原生对象，网页里点登录时回调 onLogin */
class LoginBridge {
  private handler: (u: string, p: string) => void;

  constructor(handler: (u: string, p: string) => void) {
    this.handler = handler;
  }

  onLogin(u: string, p: string): void {
    this.handler(u, p);
  }
}

/** 首页「常用服务」的一项：name 与教务首页「我的服务」里的文字一致 */
class Service {
  name: string = '';
  icon: Resource = $r('sys.symbol.doc_text');
  tint: string = '';   // 渐变浅色端
  tint2: string = '';  // 渐变深色端
  directUrl: string = '';
}

const SERVICES: Service[] = [
  { name: '成绩查询', icon: $r('sys.symbol.doc_text'), tint: '#6AA6FF', tint2: '#2F6BE0', directUrl: '' },
  { name: '我的课表', icon: $r('sys.symbol.calendar'), tint: '#43D9B0', tint2: '#0FA07C', directUrl: 'https://my.cqu.edu.cn/workspace/curriculum' },
  { name: '个人修读情况', icon: $r('sys.symbol.list_square_bill'), tint: '#FFBE5C', tint2: '#F07F1E', directUrl: '' },
  { name: '选课', icon: $r('sys.symbol.checkmark_square'), tint: '#A892FF', tint2: '#6A4BEA', directUrl: '' },
  { name: '学籍信息', icon: $r('sys.symbol.graduationcap_fill'), tint: '#FF8AA8', tint2: '#E14A72', directUrl: '' },
  { name: '课表查询', icon: $r('sys.symbol.magnifyingglass'), tint: '#5CCBFA', tint2: '#1E8FD0', directUrl: '' },
  { name: '教室借用申请', icon: $r('sys.symbol.building'), tint: '#F7CD6A', tint2: '#D6961A', directUrl: '' },
  { name: '全部服务', icon: $r('sys.symbol.square_grid_2x2'), tint: '#97A2B8', tint2: '#5B6475', directUrl: Urls.HOME }
];

/** 收藏图标的渐变色，按序号轮换 */
const TILE_COLORS: string[][] = [
  ['#5E9BFF', '#0052A8'], ['#43D9B0', '#0FA07C'], ['#FFBE5C', '#F07F1E'], ['#A892FF', '#6A4BEA'],
  ['#FF8AA8', '#E14A72'], ['#5CCBFA', '#1E8FD0']
];

/** '#RRGGBB' 加透明度 → '#AARRGGBB' */
function alpha(hex: string, a: string): string {
  return '#' + a + hex.substring(1);
}

const TAB_HOME: number = 0;
const TAB_WEB: number = 1;
const TAB_MINE: number = 2;
/** 悬浮页签栏占用的高度（vp），网页底部按此留白 */
const BAR_SPACE: number = 96;

function hostOf(link: string): string {
  try {
    return urlKit.URL.parseURL(link).host;
  } catch (e) {
    return '';
  }
}

/** 账号脱敏显示：20241212 -> 2024**12 */
function maskUser(u: string): string {
  if (u.length <= 4) {
    return u;
  }
  // 固定 4 个星号：长学号/证件号也能一行放下
  return u.substring(0, 4) + '****' + u.substring(u.length - 2);
}

/** 'rgb(0, 82, 168)' 是否是浅色背景（决定状态栏文字黑/白） */
function isLightColor(rgb: string): boolean {
  const m = rgb.match(/\d+(\.\d+)?/g);
  if (!m || m.length < 3) {
    return true;
  }
  const lum = 0.299 * Number(m[0]) + 0.587 * Number(m[1]) + 0.114 * Number(m[2]);
  return lum > 160;
}

function greeting(): string {
  const h = new Date().getHours();
  if (h < 6) {
    return '夜深了';
  } else if (h < 11) {
    return '早上好';
  } else if (h < 14) {
    return '中午好';
  } else if (h < 18) {
    return '下午好';
  }
  return '晚上好';
}

function todayText(): string {
  const d = new Date();
  const week = ['日', '一', '二', '三', '四', '五', '六'];
  return `${d.getMonth() + 1}月${d.getDate()}日 星期${week[d.getDay()]}`;
}

function timeText(t: number): string {
  const d = new Date(t);
  const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
  return `${d.getMonth() + 1}-${d.getDate()} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

@Entry
@ComponentV2
struct Index {
  private controller: webview.WebviewController = new webview.WebviewController();
  private tabsCtl: HdsTabsController = new HdsTabsController();
  private bridge: LoginBridge = new LoginBridge((u: string, p: string) => this.onWebLogin(u, p));
  private askingSave: boolean = false;
  private pendingService: string = '';
  private pendingUrl: string = '';
  private webReady: boolean = false;

  @Local curTab: number = TAB_HOME;
  @Local topVp: number = 0;
  @Local bottomVp: number = 0;
  @Local progress: number = 0;
  @Local loading: boolean = true;
  @Local pageTitle: string = '';
  @Local curUrl: string = Urls.HOME;
  @Local canBack: boolean = false;
  @Local canForward: boolean = false;
  @Local loadError: string = '';
  @Local webTopColor: string = 'rgb(0, 82, 168)';
  @Local webUnder: boolean = false;  // 网页顶部是图片：网页直接铺到状态栏下面
  @Local kbVisible: boolean = false; // 软键盘弹出时收起悬浮的导航胶囊和提示条
  @Local navX: number = 0;           // 导航胶囊拖动后的偏移（相对右下角默认位置）
  @Local navY: number = 0;
  @Local navMin: boolean = false;    // 导航胶囊收成小圆点
  private dragX0: number = 0;
  private dragY0: number = 0;
  private screenW: number = 360;
  private screenH: number = 780;
  private glassOk: boolean = Index.checkGlass();

  /** 设备是否支持系统液态玻璃材质；模拟器和低算力机型不支持时退回半透明模糊 */
  private static checkGlass(): boolean {
    try {
      // 模拟器会报告支持，但实际不渲染玻璃层（胶囊变成全透明），所以模拟器上也走自绘玻璃
      return uiMaterial.isImmersiveMaterialSupported() && deviceInfo.productModel !== 'emulator';
    } catch (e) {
      return false;
    }
  }
  @Local savedUser: string = '';
  @Local showFill: boolean = false;
  @Local bookmarks: PageItem[] = [];
  @Local historyList: PageItem[] = [];

  aboutToAppear(): void {
    const ui = this.getUIContext();
    this.topVp = ui.px2vp(AppStorage.get<number>('topPx') ?? 0);
    this.bottomVp = ui.px2vp(AppStorage.get<number>('bottomPx') ?? 0);
    try {
      const d = display.getDefaultDisplaySync();
      this.screenW = ui.px2vp(d.width);
      this.screenH = ui.px2vp(d.height);
    } catch (e) {
      // 取不到屏幕尺寸就用默认值，只影响拖动范围
    }
    this.reloadLists();
    CredentialStore.load().then((c: Credential | undefined) => {
      this.savedUser = c ? c.username : '';
    });
    this.applyStatusBar();
    window.getLastWindow(ui.getHostContext()).then((w: window.Window) => {
      w.on('keyboardHeightChange', (h: number) => {
        this.kbVisible = h > 0;
      });
    }).catch(() => {});
  }

  onPageShow(): void {
    this.applyStatusBar();
  }

  /** 系统返回手势：教务页能后退就后退，否则回首页，首页再退出 */
  onBackPress(): boolean | void {
    if (this.curTab === TAB_WEB && this.canBack) {
      this.webBack();
      return true;
    }
    if (this.curTab !== TAB_HOME) {
      this.switchTab(TAB_HOME);
      return true;
    }
    return false;
  }

  private reloadLists(): void {
    this.bookmarks = LocalStore.bookmarks();
    this.historyList = LocalStore.history();
  }

  /** 状态栏文字颜色跟随当前页顶部的深浅 */
  private applyStatusBar(): void {
    const win = AppStorage.get<window.Window>('mainWindow');
    if (!win) {
      return;
    }
    let light = false; // 首页顶部是深蓝
    if (this.curTab === TAB_WEB) {
      light = this.webUnder || isLightColor(this.webTopColor);
    } else if (this.curTab === TAB_MINE) {
      light = true;
    }
    win.setWindowSystemBarProperties({ statusBarContentColor: light ? '#FF000000' : '#FFFFFFFF' })
      .catch(() => {});
  }

  private switchTab(i: number): void {
    this.curTab = i;
    this.tabsCtl.changeIndex(i);
    if (i !== TAB_WEB) {
      this.reloadLists();
    }
    this.applyStatusBar();
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1800 });
  }

  /**
   * 内核的 accessBackward/accessForward 会跳过「没有用户点按就产生」的历史记录（脚本跳转、App 首页快捷入口），
   * 所以再看历史列表：前一条不是登录页或根地址重定向页，也算能后退，用 backOrForward 直接跳到那一条。
   */
  private refreshNavState(): void {
    try {
      const list = this.controller.getBackForwardEntries();
      const idx = list.currentIndex;
      let prevOk = false;
      if (idx > 0) {
        const u = list.getItemAtIndex(idx - 1).historyUrl;
        prevOk = !this.isLoginPage(u) && !/^https?:\/\/my\.cqu\.edu\.cn\/?$/.test(u);
      }
      this.canBack = this.controller.accessBackward() || prevOk;
      this.canForward = this.controller.accessForward() || idx < list.size - 1;
    } catch (e) {
      // 控制器还没绑定到 Web 组件
    }
  }

  private webBack(): void {
    if (this.controller.accessBackward()) {
      this.controller.backward();
    } else {
      this.controller.backOrForward(-1);
    }
  }

  private webForward(): void {
    if (this.controller.accessForward()) {
      this.controller.forward();
    } else {
      this.controller.backOrForward(1);
    }
  }

  private isLoginPage(link: string): boolean {
    return hostOf(link) === Urls.SSO_HOST && link.indexOf('/login') >= 0;
  }

  /** 每页加载完：注入手机适配样式、取顶部颜色；登录页再挂登录监听和自动填写 */
  private async afterPageLoad(link: string): Promise<void> {
    this.controller.runJavaScript(Inject.mobileCss(BAR_SPACE + this.bottomVp));
    setTimeout(() => this.sampleTopColor(), 600);
    setTimeout(() => this.sampleTopColor(), 1600); // 单页应用渲染慢，再取两次
    setTimeout(() => this.sampleTopColor(), 3500);
    if (this.isLoginPage(link)) {
      this.controller.runJavaScript(Inject.HOOK_LOGIN);
      this.controller.runJavaScript(Inject.noticeDown(Math.round(this.topVp)));
      const c = await CredentialStore.load();
      if (c && c.username !== '') {
        this.controller.runJavaScript(Inject.fill(c.username, c.password));
        this.savedUser = c.username;
        this.showFill = true;
      }
    }
    if (this.pendingService !== '' && hostOf(link) === 'my.cqu.edu.cn') {
      const name = this.pendingService;
      this.pendingService = '';
      this.tryClickService(name, 12, false);
    }
  }

  private sampleTopColor(): void {
    // 单页应用切路由或晚渲染后，底部留白的颜色也要跟着重新取
    this.controller.runJavaScript(Inject.mobileCss(BAR_SPACE + this.bottomVp));
    this.controller.runJavaScript(Inject.TOP_COLOR).then((res: string) => {
      const c = res.replace(/"/g, '');
      if (this.isLoginPage(this.curUrl)) {
        return; // 登录页固定铺满，不受渲染前取到的底色影响
      }
      if (c === 'image') {
        this.webUnder = true;
        this.applyStatusBar();
      } else if (c.startsWith('rgb')) {
        this.webUnder = false;
        this.webTopColor = c;
        this.applyStatusBar();
      }
    }).catch(() => {});
  }

  /**
   * 打开教务里的某个服务。教务站点是单页应用，多数服务没有独立网址，
   * 只能在首页「我的服务」里点击；当前不在首页时先回首页，加载完再点。
   */
  private openService(s: Service): void {
    this.switchTab(TAB_WEB);
    if (s.directUrl !== '') {
      this.go(s.directUrl);
      return;
    }
    this.tryClickService(s.name, 1, true);
  }

  private tryClickService(name: string, retries: number, fallbackHome: boolean): void {
    if (!this.webReady) {
      this.pendingService = name; // Web 首次加载的就是教务首页，加载完由 afterPageLoad 去点
      return;
    }
    this.controller.runJavaScript(Inject.clickService(name)).then((res: string) => {
      if (res.indexOf('ok') >= 0) {
        return;
      }
      if (retries > 1) {
        setTimeout(() => this.tryClickService(name, retries - 1, fallbackHome), 500);
      } else if (fallbackHome) {
        this.pendingService = name;
        this.go(Urls.HOME);
      } else {
        this.toast(`没找到「${name}」，请先登录`);
      }
    }).catch(() => {
      this.pendingService = name;
      this.go(Urls.HOME);
    });
  }

  /** 网页里点了登录：账号密码和保存的不一致就询问是否保存 */
  private async onWebLogin(u: string, p: string): Promise<void> {
    // 只接受统一身份认证页发来的凭据
    if (hostOf(this.controller.getUrl()) !== Urls.SSO_HOST || this.askingSave) {
      return;
    }
    const old = await CredentialStore.load();
    if (old && old.username === u && old.password === p) {
      return;
    }
    this.askingSave = true;
    this.getUIContext().showAlertDialog({
      title: '保存账号密码？',
      message: `账号 ${maskUser(u)} 将加密保存在本机（系统 Asset Store），下次打开登录页自动填写。`,
      autoCancel: false,
      primaryButton: {
        value: '暂不',
        action: () => {
          this.askingSave = false;
        }
      },
      secondaryButton: {
        value: '保存',
        fontColor: Theme.ACCENT,
        action: () => {
          this.askingSave = false;
          const c = new Credential();
          c.username = u;
          c.password = p;
          CredentialStore.save(c).then(() => {
            this.savedUser = u;
            this.toast('已保存，下次自动填写');
          }).catch(() => this.toast('保存失败'));
        }
      }
    });
  }

  /** 教务页是懒加载的：冷启动直接从首页点入口时 Web 还没创建，先记下，挂上控制器后再打开 */
  private go(link: string): void {
    this.loadError = '';
    if (!this.webReady) {
      this.pendingUrl = link;
      return;
    }
    this.controller.loadUrl(link);
  }

  private openPage(link: string): void {
    this.switchTab(TAB_WEB);
    this.go(link);
  }

  private share(): void {
    const ctx = AppStorage.get<common.UIAbilityContext>('abilityContext') as common.UIAbilityContext;
    const data = new systemShare.SharedData({
      utd: utd.UniformDataType.HYPERLINK,
      content: this.curUrl,
      title: this.pageTitle === '' ? '重庆大学智慧教务' : this.pageTitle,
      description: '来自渝大掌上'
    });
    const ctl = new systemShare.ShareController(data);
    ctl.show(ctx, {
      selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: systemShare.SharePreviewMode.DEFAULT
    }).catch(() => this.toast('无法打开分享面板'));
  }

  private clearCache(): void {
    this.getUIContext().showAlertDialog({
      title: '清除缓存与登录状态？',
      message: '会清空网页缓存和 Cookie，需要重新登录；保存的账号密码不受影响。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '清除',
        fontColor: Theme.DANGER,
        action: () => {
          this.controller.removeCache(true);
          webview.WebCookieManager.clearAllCookiesSync();
          webview.WebStorage.deleteAllData();
          this.toast('已清除');
          this.go(Urls.HOME);
        }
      }
    });
  }

  private tabSymbol(res: Resource): TabBarSymbol {
    return {
      normal: new SymbolGlyphModifier(res).fontColor([Theme.INK2]),
      selected: new SymbolGlyphModifier(res).fontColor([Theme.ACCENT])
    };
  }

  build() {
    HdsTabs({ barPosition: BarPosition.End, index: this.curTab, controller: this.tabsCtl }) {
      TabContent() {
        this.HomeTab()
      }
      .tabBar(new BottomTabBarStyle(this.tabSymbol($r('sys.symbol.house')), '首页')
        .labelStyle({ unselectedColor: Theme.INK2, selectedColor: Theme.ACCENT }))

      TabContent() {
        this.WebTab()
      }
      .tabBar(new BottomTabBarStyle(this.tabSymbol($r('sys.symbol.doc_text')), '教务')
        .labelStyle({ unselectedColor: Theme.INK2, selectedColor: Theme.ACCENT }))

      TabContent() {
        this.MineTab()
      }
      .tabBar(new BottomTabBarStyle(this.tabSymbol($r('sys.symbol.person_crop_circle_fill_1')), '我的')
        .labelStyle({ unselectedColor: Theme.INK2, selectedColor: Theme.ACCENT }))
    }
    // HDS 悬浮页签：胶囊悬浮在内容上方 + 系统玻璃材质，内容铺满到屏幕底边
    .barOverlap(true)
    .barFloatingStyle({
      barBottomMargin: 16,
      systemMaterialEffect: {
        materialType: hdsMaterial.MaterialType.ADAPTIVE,
        materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
      }
    })
    .scrollable(false)
    .onChange((i: number) => {
      this.curTab = i;
      if (i !== TAB_WEB) {
        this.reloadLists();
      }
      this.applyStatusBar();
    })
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.PAGE)
  }

  // ───────────────────────── 首页 ─────────────────────────

  @Builder
  HomeTab() {
    Scroll() {
      Column() {
        // 顶部深蓝渐变区，延伸到状态栏下方
        Column() {
          Row({ space: 10 }) {
            Image($r('app.media.app_logo'))
              .width(36)
              .height(36)
              .borderRadius(10)
              .border({ width: 1.5, color: '#66FFFFFF' })
              .shadow({ radius: 10, color: '#40000000', offsetY: 3 })
            Column() {
              Text('渝大掌上').fontSize(17).fontWeight(FontWeight.Bold).fontColor(Color.White)
              Text('重庆大学 · 智慧教务').fontSize(11).fontColor('#CCFFFFFF')
            }
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')

          Text(`${greeting()}，同学`)
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .margin({ top: 28 })
            .width('100%')
          Text(todayText())
            .fontSize(14)
            .fontColor('#D9FFFFFF')
            .margin({ top: 6 })
            .width('100%')
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: this.topVp + 14, bottom: 72 })
        .linearGradient({ angle: 150, colors: [[Theme.HERO_DARK, 0], [Theme.HERO_MID, 0.55], [Theme.HERO_LIGHT, 1]] })

        // 卡片区：左右各留 16vp
        Column() {
        // 账号卡片：压在渐变区下沿
        this.AccountCard()

        this.HomeSection('常用服务')
        Grid() {
          ForEach(SERVICES, (s: Service) => {
            GridItem() {
              Column({ space: 8 }) {
                this.IconTile(s.icon, s.tint, s.tint2, 50)
                Text(s.name)
                  .fontSize(12)
                  .fontColor(Theme.INK)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .padding({ top: 4, bottom: 4 })
              .stateStyles({ pressed: { .opacity(0.6) }, normal: { .opacity(1) } })
              .onClick(() => this.openService(s))
            }
          }, (s: Service) => s.name)
        }
        .columnsTemplate('1fr 1fr 1fr 1fr')
        .rowsGap(16)
        .width('100%')
        .padding({ top: 16, bottom: 12, left: 8, right: 8 })
        .borderRadius(22)
        .backgroundColor(Theme.BG)

        Row() {
          this.SectionHead('最近访问')
          this.PillBtn($r('sys.symbol.clock'), '全部', Theme.ACCENT, Theme.ACCENT_SOFT,
            () => this.switchTab(TAB_MINE))
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 22, bottom: 10 })
        Column() {
          if (this.historyList.length === 0) {
            Text('还没有访问记录，去「教务」看看吧')
              .fontSize(13)
              .fontColor(Theme.INK2)
              .padding(16)
              .width('100%')
          }
          ForEach(this.historyList.slice(0, 4), (h: PageItem, i: number) => {
            this.PageRow(h, i > 0)
          }, (h: PageItem) => h.url + h.time)
        }
        .width('100%')
        .borderRadius(22)
        .backgroundColor(Theme.BG)
        .padding({ left: 16, right: 16 })

        Text('数据来自 my.cqu.edu.cn · 账号密码只加密保存在本机')
          .fontSize(11)
          .fontColor(Theme.INK3)
          .margin({ top: 20 })
        }
        .padding({ left: 16, right: 16 })
      }
      .padding({ bottom: BAR_SPACE + this.bottomVp })
    }
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.PAGE)
    .align(Alignment.Top)
  }

  /** 渐变圆角图标块：白色图标 + 同色系投影 */
  @Builder
  IconTile(icon: Resource, c1: string, c2: string, side: number) {
    Column() {
      SymbolGlyph(icon).fontSize(side * 0.46).fontColor([Color.White])
    }
    .width(side)
    .height(side)
    .justifyContent(FlexAlign.Center)
    .borderRadius(side * 0.32)
    .linearGradient({ angle: 145, colors: [[c1, 0], [c2, 1]] })
    .shadow({ radius: 10, color: alpha(c2, '4D'), offsetY: 4 })
  }

  /** 胶囊按钮：图标 + 文字，用于卡片标题右侧的操作 */
  @Builder
  PillBtn(icon: Resource, label: string, fg: string, bg: string, action: () => void) {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: 4 }) {
        SymbolGlyph(icon).fontSize(14).fontColor([fg])
        Text(label).fontSize(13).fontWeight(FontWeight.Medium).fontColor(fg)
      }
    }
    .height(30)
    .padding({ left: 12, right: 12 })
    .backgroundColor(bg)
    .onClick(action)
  }

  /** 区块标题，右侧可放一个胶囊按钮 */
  @Builder
  SectionHead(title: string) {
    Text(title)
      .fontSize(17)
      .fontWeight(FontWeight.Bold)
      .fontColor(Theme.INK)
      .layoutWeight(1)
  }

  @Builder
  HomeSection(title: string) {
    Text(title)
      .fontSize(17)
      .fontWeight(FontWeight.Bold)
      .fontColor(Theme.INK)
      .width('100%')
      .padding({ left: 4, right: 4, top: 22, bottom: 10 })
  }

  @Builder
  AccountCard() {
    Row({ space: 14 }) {
      Stack() {
        if (this.savedUser === '') {
          SymbolGlyph($r('sys.symbol.person')).fontSize(24).fontColor([Color.White])
        } else {
          Text(this.savedUser.substring(this.savedUser.length - 2))
            .fontSize(18).fontWeight(FontWeight.Bold).fontColor(Color.White)
        }
      }
      .width(50)
      .height(50)
      .borderRadius(25)
      .linearGradient({ angle: 135, colors: [[Theme.HERO_LIGHT, 0], [Theme.HERO_DARK, 1]] })
      .shadow({ radius: 10, color: '#4D0052A8', offsetY: 4 })
      Column({ space: 4 }) {
        Text(this.savedUser === '' ? '统一身份认证' : maskUser(this.savedUser))
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.INK)
        Row({ space: 4 }) {
          Circle().width(6).height(6).fill(this.savedUser === '' ? Theme.INK3 : Theme.OK)
          Text(this.savedUser === '' ? '登录一次，之后自动填写' : '已加密保存 · 自动填写')
            .fontSize(12)
            .fontColor(Theme.INK2)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Row({ space: 2 }) {
          Text(this.savedUser === '' ? '去登录' : '进教务').fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([Color.White])
        }
      }
      .height(36)
      .padding({ left: 16, right: 10 })
      .linearGradient({ angle: 90, colors: [[Theme.HERO_LIGHT, 0], [Theme.HERO_MID, 1]] })
      .shadow({ radius: 10, color: '#400052A8', offsetY: 4 })
      .onClick(() => this.openPage(Urls.HOME))
    }
    .width('100%')
    .padding(16)
    .borderRadius(22)
    .backgroundColor(Theme.BG)
    .shadow({ radius: 24, color: '#1A003A7A', offsetY: 8 })
    .margin({ top: -48 })
  }

  @Builder
  PageRow(h: PageItem, divider: boolean) {
    Column() {
      if (divider) {
        Divider().color(Theme.LINE)
      }
      Row({ space: 12 }) {
        SymbolGlyph($r('sys.symbol.clock')).fontSize(18).fontColor([Theme.INK2])
        Column({ space: 2 }) {
          Text(h.title).fontSize(14).fontColor(Theme.INK).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(timeText(h.time)).fontSize(11).fontColor(Theme.INK2)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([Theme.INK3])
      }
      .height(56)
    }
    .onClick(() => this.openPage(h.url))
  }

  // ───────────────────────── 教务（网页） ─────────────────────────

  @Builder
  WebTab() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // 状态栏区域染成网页顶部的颜色；网页顶部是图片时不留这一条，网页直接铺上去
        Column().width('100%').height(this.webUnder ? 0 : this.topVp).backgroundColor(this.webTopColor)
        Web({ src: Urls.HOME, controller: this.controller })
          .onControllerAttached(() => {
            this.webReady = true;
            if (this.pendingUrl !== '') {
              const link = this.pendingUrl;
              this.pendingUrl = '';
              this.controller.loadUrl(link);
            }
          })
          .width('100%')
          .layoutWeight(1)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          // 键盘弹出只缩可视区、不重排网页，登录页这类整屏布局不会被挤变形
          .keyboardAvoidMode(WebKeyboardAvoidMode.RESIZE_VISUAL)
          // 系统自带的智能识别，不自己写：长按网页图片可识图取字（API 23）；网页里的电话、地址、日期变成可点的智能链接（API 20）
          .enableImageAnalyzer(true)
          .enableDataDetector(true)
          .javaScriptProxy({
            object: this.bridge,
            name: 'cquBridge',
            methodList: ['onLogin'],
            controller: this.controller
          })
          .onPageBegin((e: OnPageBeginEvent) => {
            this.loading = true;
            this.loadError = '';
            this.showFill = false;
            this.curUrl = e.url;
            // 登录页顶部是校园横幅图，一开始就让网页铺到状态栏下，免得渲染完再跳一下
            if (this.isLoginPage(e.url)) {
              this.webUnder = true;
              this.applyStatusBar();
            }
          })
          .onProgressChange((e: OnProgressChangeEvent) => {
            this.progress = e.newProgress;
            this.loading = e.newProgress < 100;
          })
          .onTitleReceive((e: OnTitleReceiveEvent) => {
            this.pageTitle = e.title;
          })
          .onPageEnd((e: OnPageEndEvent) => {
            this.loading = false;
            this.curUrl = e.url;
            this.refreshNavState();
            LocalStore.addHistory(this.controller.getTitle(), e.url);
            this.afterPageLoad(e.url);
          })
          .onRefreshAccessedHistory(() => {
            this.refreshNavState();
            setTimeout(() => this.sampleTopColor(), 600);
          })
          .onErrorReceive((e: OnErrorReceiveEvent) => {
            if (e.request.isMainFrame()) {
              this.loadError = e.error.getErrorInfo();
              this.loading = false;
            }
          })
      }
      .width('100%')
      .height('100%')

      // 顶部加载进度条
      if (this.loading) {
        Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(3)
          .color(Theme.GOLD)
          .backgroundColor(Color.Transparent)
          .position({ x: 0, y: this.webUnder ? 0 : this.topVp })
      }

      if (this.loadError !== '') {
        this.ErrorView()
      }

      // 页签栏上方：登录提示条（只在登录页出现）
      if (!this.kbVisible && this.showFill) {
        Column() {
          this.FillBanner()
        }
        .padding({ left: 16, right: 16, bottom: BAR_SPACE - 14 + this.bottomVp })
        .hitTestBehavior(HitTestMode.Transparent)
      }
      // 网页导航胶囊：单独定位在右下角，自身尺寸就是命中区域，按住它拖动时下面的网页收不到触摸；
      // 登录页用不上前进后退，收起免得挡住「账号激活」
      if (!this.kbVisible && !this.isLoginPage(this.curUrl)) {
        this.WebNav()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }

  @Builder
  // 可用状态按 key 在 Builder 内部读取：@Builder 按值传入的布尔参数不会随状态变化刷新（前进后退曾因此一直是灰的）
  NavBtn(icon: Resource, key: string, action: () => void) {
    Column() {
      SymbolGlyph(icon).fontSize(18).fontColor([this.navEnabled(key) ? Theme.INK : Theme.INK3])
    }
    .width(42)
    .height(42)
    .justifyContent(FlexAlign.Center)
    .enabled(this.navEnabled(key))
    .onClick(action)
  }

  private navEnabled(key: string): boolean {
    return key === 'back' ? this.canBack : key === 'fwd' ? this.canForward : true;
  }

  /** 拖动范围：左右不出屏幕，上下在网页顶栏和页签栏之间 */
  private clampNav(x: number, y: number): void {
    const w = this.navMin ? 44 : 4 * 42 + 42 + 8;
    const minX = -(this.screenW - 32 - w);
    const minY = -(this.screenH - this.topVp - 60 - (BAR_SPACE - 14 + this.bottomVp) - 44 - 16);
    this.navX = Math.min(0, Math.max(minX, x));
    this.navY = Math.min(0, Math.max(minY, y));
  }

  private toggleNavMin(): void {
    this.getUIContext().animateTo({ duration: 260, curve: Curve.Friction }, () => {
      this.navMin = !this.navMin;
      this.clampNav(this.navX, this.navY); // 展开后变宽，靠左时往回收，不出屏幕
    });
  }

  @Builder
  WebNav() {
    Row() {
      if (this.navMin) {
        this.NavBtn($r('sys.symbol.compass'), '', () => this.toggleNavMin())
      } else {
        this.NavBtn($r('sys.symbol.chevron_left'), 'back', () => this.webBack())
        this.NavBtn($r('sys.symbol.chevron_right'), 'fwd', () => this.webForward())
        this.NavBtn($r('sys.symbol.house'), '', () => this.go(Urls.HOME))
        this.NavBtn($r('sys.symbol.arrow_clockwise'), '', () => {
          this.loadError = '';
          this.controller.refresh();
        })
        this.NavBtn($r('sys.symbol.arrow_down_right_and_arrow_up_left'), '', () => this.toggleNavMin())
      }
    }
    .padding({ left: this.navMin ? 1 : 4, right: this.navMin ? 1 : 4 })
    .borderRadius(22)
    // 支持时用系统液态玻璃材质（API 26，会接管背景、描边和阴影）；不支持时用半透明白 + 背景模糊模拟玻璃
    .backgroundColor(this.glassOk ? Color.Transparent : '#B3FFFFFF')
    .backgroundBlurStyle(this.glassOk ? BlurStyle.NONE : BlurStyle.COMPONENT_THICK)
    .border(this.glassOk ? { width: 0 } : { width: 1, color: '#E6FFFFFF' })
    .shadow(this.glassOk ? { radius: 0, color: Color.Transparent } : { radius: 18, color: '#26003A7A', offsetY: 6 })
    .systemMaterial(this.glassOk ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THICK,
      materialColor: '#99FFFFFF',
      interactive: true,
      applyShadow: true
    }) : undefined)
    .position({ right: 16, bottom: BAR_SPACE - 14 + this.bottomVp })
    .translate({ x: this.navX, y: this.navY })
    // 按住拖动换位置；点按仍然是各个按钮的点击
    // 用优先手势：否则滑动会先被下面的网页抢走；点按不受影响（滑动超过 6vp 才算拖动）
    .priorityGesture(
      PanGesture({ distance: 6 })
        .onActionStart(() => {
          this.dragX0 = this.navX;
          this.dragY0 = this.navY;
        })
        .onActionUpdate((e: GestureEvent) => {
          this.clampNav(this.dragX0 + e.offsetX, this.dragY0 + e.offsetY);
        })
    )
  }

  @Builder
  FillBanner() {
    Row({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.key')).fontSize(18).fontColor([Theme.GOLD])
      Column({ space: 1 }) {
        Text('已自动填写').fontSize(14).fontWeight(FontWeight.Medium).fontColor(Color.White)
        Text(maskUser(this.savedUser)).fontSize(11).fontColor('#B3FFFFFF')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Button('一键登录')
        .fontSize(13)
        .height(32)
        .fontColor(Theme.HERO_DARK)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(Theme.GOLD)
        .onClick(() => {
          this.controller.runJavaScript(Inject.SUBMIT);
          this.showFill = false;
        })
      SymbolGlyph($r('sys.symbol.xmark'))
        .fontSize(14)
        .fontColor(['#B3FFFFFF'])
        .onClick(() => {
          this.showFill = false;
        })
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 10, bottom: 10 })
    .borderRadius(20)
    .linearGradient({ angle: 135, colors: [[Theme.HERO_DARK, 0], [Theme.HERO_LIGHT, 1]] })
    .shadow({ radius: 20, color: '#33003A7A', offsetY: 6 })
  }

  @Builder
  ErrorView() {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.wifi_slash')).fontSize(48).fontColor([Theme.INK2])
      Text('页面加载失败').fontSize(18).fontWeight(FontWeight.Medium).fontColor(Theme.INK)
      Text(`请检查网络后重试（${this.loadError}）`)
        .fontSize(13)
        .fontColor(Theme.INK2)
        .textAlign(TextAlign.Center)
      Button('重新加载')
        .backgroundColor(Theme.ACCENT)
        .onClick(() => {
          this.loadError = '';
          this.controller.refresh();
        })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 32, right: 32 })
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Theme.BG)
  }

  // ───────────────────────── 我的 ─────────────────────────

  @Builder
  MineTab() {
    Scroll() {
      Column() {
        Text('我的')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.INK)
          .width('100%')
          .padding({ left: 20, top: this.topVp + 16, bottom: 14 })

        // 账号
        Column() {
          Row({ space: 14 }) {
            Image($r('app.media.app_logo')).width(48).height(48).borderRadius(13)
            Column({ space: 4 }) {
              Text(this.savedUser === '' ? '未保存账号' : maskUser(this.savedUser))
                .fontSize(17).fontWeight(FontWeight.Bold).fontColor(Theme.INK)
              Text(this.savedUser === '' ? '在登录页登录一次即可保存' : '保存在系统 Asset Store，卸载即删除')
                .fontSize(12).fontColor(Theme.INK2)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            if (this.savedUser !== '') {
              this.PillBtn($r('sys.symbol.trash'), '清除', Theme.DANGER, '#14E5484D', () => {
                CredentialStore.remove().then(() => {
                  this.savedUser = '';
                  this.toast('已清除保存的账号');
                });
              })
            } else {
              this.PillBtn($r('sys.symbol.key'), '去登录', Theme.ACCENT, Theme.ACCENT_SOFT,
                () => this.openPage(Urls.HOME))
            }
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .borderRadius(22)
        .backgroundColor(Theme.BG)

        // 收藏
        Row() {
          this.SectionHead('我的收藏')
          this.PillBtn($r('sys.symbol.star'), '收藏当前页', Theme.ACCENT, Theme.ACCENT_SOFT, () => {
            const ok = LocalStore.addBookmark(this.pageTitle === '' ? this.curUrl : this.pageTitle, this.curUrl);
            this.bookmarks = LocalStore.bookmarks();
            this.toast(ok ? '已收藏' : '已经收藏过了');
          })
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 22, bottom: 10 })
        Grid() {
          ForEach(this.bookmarks, (b: PageItem, i: number) => {
            GridItem() {
              Column({ space: 6 }) {
                Text(b.title.substring(0, 1))
                  .fontSize(19)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Color.White)
                  .width(48)
                  .height(48)
                  .textAlign(TextAlign.Center)
                  .borderRadius(15)
                  .linearGradient({ angle: 145, colors: [[TILE_COLORS[i % TILE_COLORS.length][0], 0],
                    [TILE_COLORS[i % TILE_COLORS.length][1], 1]] })
                  .shadow({ radius: 10, color: alpha(TILE_COLORS[i % TILE_COLORS.length][1], '4D'), offsetY: 4 })
                Text(b.title).fontSize(12).fontColor(Theme.INK).maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .stateStyles({ pressed: { .opacity(0.6) }, normal: { .opacity(1) } })
              .onClick(() => this.openPage(b.url))
              .gesture(LongPressGesture().onAction(() => {
                LocalStore.removeBookmark(b.url);
                this.bookmarks = LocalStore.bookmarks();
                this.toast(`已移除「${b.title}」`);
              }))
            }
          }, (b: PageItem) => b.url)
        }
        .columnsTemplate('1fr 1fr 1fr 1fr')
        .rowsGap(14)
        .width('100%')
        .padding({ top: 16, bottom: 10, left: 8, right: 8 })
        .borderRadius(22)
        .backgroundColor(Theme.BG)
        Text('长按收藏可移除').fontSize(11).fontColor(Theme.INK3).width('100%').padding({ left: 4, top: 6 })

        // 历史
        Row() {
          this.SectionHead('浏览历史')
          if (this.historyList.length > 0) {
            this.PillBtn($r('sys.symbol.trash'), '清空', Theme.DANGER, '#14E5484D', () => {
              LocalStore.clearHistory();
              this.historyList = [];
            })
          }
        }
        .width('100%')
        .padding({ left: 4, right: 4, top: 22, bottom: 10 })
        Column() {
          if (this.historyList.length === 0) {
            Text('还没有浏览记录').fontSize(13).fontColor(Theme.INK2).padding(16).width('100%')
          }
          ForEach(this.historyList.slice(0, 10), (h: PageItem, i: number) => {
            this.PageRow(h, i > 0)
          }, (h: PageItem) => h.url + h.time)
        }
        .width('100%')
        .borderRadius(22)
        .backgroundColor(Theme.BG)
        .padding({ left: 16, right: 16 })

        // 其他
        Column() {
          this.MineRow($r('sys.symbol.share'), '分享当前页', '#5CCBFA', '#1E8FD0', () => this.share())
          Divider().color(Theme.LINE).margin({ left: 46 })
          this.MineRow($r('sys.symbol.arrow_counterclockwise'), '清除缓存与登录状态', '#FF9C8A', '#E5484D',
            () => this.clearCache())
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .borderRadius(22)
        .backgroundColor(Theme.BG)
        .margin({ top: 22 })

        Text('渝大掌上 1.0.0 · ArkWeb').fontSize(11).fontColor(Theme.INK3).margin({ top: 20 })
      }
      .padding({ left: 16, right: 16, bottom: BAR_SPACE + this.bottomVp })
    }
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.PAGE)
    .align(Alignment.Top)
  }

  @Builder
  MineRow(icon: Resource, text: string, c1: string, c2: string, action: () => void) {
    Row({ space: 12 }) {
      this.IconTile(icon, c1, c2, 34)
      Text(text).fontSize(15).fontColor(Theme.INK).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([Theme.INK3])
    }
    .width('100%')
    .height(58)
    .stateStyles({ pressed: { .opacity(0.6) }, normal: { .opacity(1) } })
    .onClick(action)
  }
}
