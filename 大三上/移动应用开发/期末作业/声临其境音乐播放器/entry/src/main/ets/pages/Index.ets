/**
 * 主页：曲库 / 歌单 / 我的 三个分页 + 胶囊迷你播放条 + 底部导航；背景是随节拍律动的点阵。
 * 点迷你播放条用全屏模态（bindContentCover）打开播放页。
 */
import { window, curves } from '@kit.ArkUI';
import { HdsTabs, hdsMaterial, HdsBarLayoutMode } from '@kit.UIDesignKit';
import { picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { Library, PlaylistData } from '../model/Library';
import { Player, LoopMode } from '../model/Player';
import { OnlineFill } from '../model/OnlineFill';
import { Song, fmtTime, hsv, hex, accentOf } from '../model/Song';
import { Backdrop } from '../view/Backdrop';
import { topInset, bottomInset } from '../common/SafeArea';
import { C } from '../common/Theme';
import { CoverView } from '../view/CoverView';
import { LibraryView, accentFor } from '../view/LibraryView';
import { NowPlaying } from '../view/NowPlaying';
import { Ambient, AmbientCtl } from '../view/Ambient';
import { IconBtn, Haptic, pressFx, CardCol, CardRow, CardList, Glass, TabItem, SpinIcon, SHEET_BG, SHEET_BLUR } from '../view/Controls';
import { Title3D } from '../view/Title3D';
import { StatsOverview, ReportSheet } from '../view/StatsPanel';
import { StatsPage } from '../view/StatsPage';
import { PeriodKind } from '../model/Stats';

// 播放页四种视觉的名称、副标题、预览图（下标与 Player.visMode 对应）
const VIS_NAMES: string[] = ['山海', '星渊', '霓裳', '浮影'];
const VIS_SUBS: string[] = ['声浪化作起伏的光之山脉', '星尘随低音聚散呼吸', '光的波纹层层推开', '封面化作漫天光尘'];
const VIS_IMGS: Resource[] = [$r('app.media.vis_0'), $r('app.media.vis_1'), $r('app.media.vis_2'), $r('app.media.vis_3')];

/** 智能歌单：filter 决定哪些歌属于它，hueOff 是相对封面主题色的色相偏移（让四张卡片色调不同） */
class SmartList {
  name: string = '';
  sub: string = '';
  icon: Resource = $r('app.media.ic_lib');
  hueOff: number = 0;
  filter: (s: Song) => boolean = (s: Song): boolean => true;
}

/** 应用唯一的页面：底部三个页签（曲库/歌单/我的）+ 迷你播放条 + 全屏播放页模态 + 统计页覆盖层 */
@Entry
@ComponentV2
struct Index {
  // 系统避让区（状态栏、导航条高度，vp），窗口变化时自动更新
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  // 当前页签：0 曲库、1 歌单、2 我的
  @Local page: number = 0;
  // 播放页（全屏模态）是否打开
  @Local showNow: boolean = false;
  // 选中的智能歌单下标，-1 表示停在歌单总览
  @Local listSel: number = -1;
  // 页面高度，用于换算迷你条唱片的位置（节拍涟漪的起点）
  @Local pageH: number = 800;
  // 每点一次「联网补全」+1，图标据此转一圈
  @Local syncTurn: number = 0;
  // 选中的自建歌单 id（空串表示没选自建歌单）
  @Local customSel: string = '';       // 打开的自建歌单 id
  // 「我的歌单」区是否正在输入新歌单名
  @Local creating: boolean = false;
  // 新歌单名输入框内容（$$ 双向绑定）
  @Local newName: string = '';
  @Local visZoom: boolean = false;     // 视觉预览图推拉动画的开关
  // 视觉预览网格的高度：两行正方形，由网格宽度换算，onAreaChange 里更新
  @Local visGridH: number = 340;
  @Local statsOpen: boolean = false;    // 听歌统计页（覆盖层）
  @Local statsSub: number = -1;         // 统计子页：-1 无，0 时长、1 排行、2 时段
  @Local reportSheet: boolean = false;  // 听歌报告海报

  // 四个智能歌单：按收藏、播放次数、BPM 范围自动归类，不占存储
  private lists: SmartList[] = [
    { name: '我喜欢', sub: '收藏的歌', icon: $r('app.media.ic_heart_fill'), hueOff: 0, filter: (s: Song): boolean => s.d.fav },
    { name: '最常播放', sub: '播放 ≥2 次', icon: $r('app.media.ic_play_circle'), hueOff: 60,
      filter: (s: Song): boolean => s.d.plays >= 2 },
    { name: '快节奏', sub: '≥120 BPM', icon: $r('app.media.ic_lightning'), hueOff: 140,
      filter: (s: Song): boolean => s.d.bpm >= 120 },
    { name: '舒缓', sub: '<100 BPM', icon: $r('app.media.ic_moon'), hueOff: 220,
      filter: (s: Song): boolean => s.d.bpm > 0 && s.d.bpm < 100 }
  ];

  /** 当前歌曲的主题色（界面按钮、高亮跟着封面换色） */
  private accent(): string {
    return accentFor(Player.get().current);
  }

  /** 选择音频文件导入（可多选，同名 .lrc 一起选上会自动关联） */
  async importSongs(): Promise<void> {
    const opt: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    // 一次最多选 500 个文件（批量导入整个文件夹）
    opt.maxSelectNumber = 500;
    // 把 .lrc 也放行：和歌曲同名的歌词文件一起选上会自动关联
    opt.fileSuffixFilters = ['音频|.mp3,.flac,.m4a,.aac,.ogg,.opus,.wav,.wma,.amr,.ape,.lrc'];
    const ctx: common.Context = this.getUIContext().getHostContext()!;
    const uris: string[] = await new picker.DocumentViewPicker(ctx).select(opt);
    if (uris.length > 0) {
      // 导入完成后，把缺歌词/封面/歌手的歌排进联网补全队列
      await Library.get().importUris(uris);
      OnlineFill.get().enqueueMissing();
    }
  }

  /** 悬浮页签上方的迷你播放条（放进 HdsTabs 的 miniBar） */
  @Builder
  miniBar() {
    // 点迷你条打开全屏播放页
    MiniBar({ onOpen: () => this.showNow = true })
  }

  /** 底栏页签（放进系统 HdsTabs 悬浮栏）：图标在上、文字常驻在下，选中时图标伸缩 */
  /** 底栏页签：图标 + 文字，选中时图标伸缩 */
  @Builder
  tabItem(i: number, icon: Resource, label: string) {
    TabItem({ icon: icon, label: label, selected: this.page === i, accent: this.accent(), accentSoft: this.accentA(0.16) })
  }

  /** 主题色加透明度 */
  private accentA(a: number): string {
    const s: Song | undefined = Player.get().current;
    // 没有歌曲时用默认色相 30（暖橙）、饱和度 0.5
    return accentOf(s?.d.hue ?? 30, s?.d.sat ?? 0.5, a);
  }

  /** 「歌单」页：四个智能歌单 + 我的歌单 */
  @Builder
  playlistPage() {
    // 总览和详情放在同一个 Stack 里，切换时靠 transition 做滑动换页
    Stack({ alignContent: Alignment.Top }) {
      if (this.listSel < 0 && !this.customSel) {
        Scroll() {
        Column() {
        Row() {
          // 页面大标题：立体叠层 + 辉光 + 扫光
          Title3D({ text: '歌单', accent: this.accent() })
        }.width('100%').padding({ left: 22, top: topInset(this.avoid) + 6 })
        // 副标题：说明智能歌单的整理依据
        Text('按收藏、播放次数和节拍自动整理').fontSize(12).fontColor(C.TEXT3).width('100%').padding({ left: 22, top: 2 })
        // 2 列网格摆四张智能歌单卡片
        Grid() {
          ForEach(this.lists, (l: SmartList, i: number) => {
            GridItem() {
              Column({ space: 6 }) {
                // 卡片左上角的图标，白色填充
                Image(l.icon).width(30).height(30).fillColor('rgba(255,255,255,0.92)')
                // 把名称和数量挤到卡片底部
                Blank()
                Text(l.name).fontSize(17).fontWeight(FontWeight.Bold).fontColor(Color.White)
                // 歌曲数 + 规则说明，如「12 首 · ≥120 BPM」
                Text(`${this.countOf(l)} 首 · ${l.sub}`).fontSize(11).fontColor('rgba(255,255,255,0.72)').maxLines(1)
              }
              // 卡片固定高 150、圆角 28，内容左对齐
              .alignItems(HorizontalAlign.Start).padding(16).height(150).width('100%').borderRadius(28)
              // 彩色玻璃：半透明渐变 + 背景模糊，透出后面的封面光
              .linearGradient({ angle: 145, colors: [[this.tint(l.hueOff, 0.7, 'B8'), 0], [this.tint(l.hueOff + 30, 0.3, '70'), 1]] })
              // 背景模糊 24：透出后面封面的色光，但看不清细节
              .backdropBlur(24)
              .border({
                width: { top: 1, left: 0.5, right: 0.5, bottom: 0 },
                color: { top: 'rgba(255,255,255,0.35)', left: 'rgba(255,255,255,0.12)', right: 'rgba(255,255,255,0.12)',
                  bottom: Color.Transparent },
                radius: 28
              })
              // 彩色投影，色相与卡片一致，增强悬浮感
              .shadow({ radius: 24, color: this.tint(l.hueOff, 0.25), offsetY: 10 })
              // 按下缩到 95%（系统点击效果）
              .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.95 })
              .onClick(() => {
                Haptic.tap();
                this.openList(i, '');
              })
            }
          }, (l: SmartList) => l.name)
        }
        // 两列等宽，行列间距 12
        .columnsTemplate('1fr 1fr').columnsGap(12).rowsGap(12).padding({ left: 18, right: 18, top: 18 })
        // 两行高度：150×2 + 行距 12 + 上边距 18
        .height(330)
        // 下面接「我的歌单」区
        this.myPlaylists()
        // 底部留白：避免最后一项被悬浮页签和迷你条挡住
        Column().height(180)
        }
        }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top)
      // 滚动期间暂停背景粒子层，保证列表滚动流畅
      .onScrollStart(() => AmbientCtl.scrolling = true).onScrollStop(() => AmbientCtl.scrolling = false)
        // 换页：总览往左让一点并变暗，像被详情页推开
        .transition(TransitionEffect.translate({ x: -90 }).combine(TransitionEffect.opacity(0)))
      } else {
        this.playlistDetail()
      }
    }.width('100%').height('100%')
  }

  /** 打开或关闭歌单详情，带换页动画（弹簧曲线，约 0.45 秒） */
  private openList(i: number, id: string): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.45, 0.9) }, () => {
      this.listSel = i;
      this.customSel = id;
    });
  }

  /**
   * 歌单详情：封面拼贴头图 + 歌单名和统计 + 播放全部/随机播放 + 三张统计卡 + 歌曲列表（玻璃面板按内容高度）
   * + 「节拍相近」推荐（歌单之外 BPM 接近的歌），歌少时页面也不空。
   */
  /** 歌单详情：封面头图、播放全部/随机、统计卡、歌曲列表、节拍相近推荐 */
  @Builder
  playlistDetail() {
    Scroll() {
      Column() {
        Row() {
          // 返回按钮：回到歌单总览（带换页动画）
          IconBtn({ icon: $r('app.media.ic_back'), iconSize: 22, side: 44, glassBg: true, onTap: () => {
            this.openList(-1, '');
          } })
        }.width('100%').padding({ left: 16, top: topInset(this.avoid) + 6 })

        // 头图：左边封面拼贴（四张以内自动排），右边名字和统计
        Row({ space: 18 }) {
          this.collage(this.listSongs())
          Column({ space: 6 }) {
            Text(this.customSel ? '我的歌单' : '智能歌单').fontSize(12).fontColor(this.accent())
              .padding({ left: 8, right: 8, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(this.accentA(0.16))
            // 歌单名大字，带主题色辉光（textShadow 无偏移 = 光晕）
            Text(this.curListName()).fontSize(28).fontWeight(FontWeight.Bolder).fontColor(C.TEXT).maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .textShadow({ radius: 18, color: this.accentA(0.55), offsetX: 0, offsetY: 0 })
            Text(this.listDesc()).fontSize(12).fontColor(C.TEXT2).maxLines(2)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%').padding({ left: 22, right: 22, top: 14 })

        // 操作按钮
        Row({ space: 12 }) {
          Row({ space: 6 }) {
            Image($r('app.media.ic_play')).width(18).height(18).fillColor(C.INK)
            // 主按钮：主题色实心 + 同色投影；下面的「随机播放」是玻璃次按钮
            Text('播放全部').fontSize(15).fontColor(C.INK).fontWeight(FontWeight.Medium)
          }.layoutWeight(1).height(46).justifyContent(FlexAlign.Center).borderRadius(23)
          .backgroundColor(this.accent()).shadow({ radius: 20, color: this.accentA(0.4), offsetY: 6 })
          // 歌单没有歌时按钮变淡，并且点击不执行
          .opacity(this.listSongs().length > 0 ? 1 : 0.4)
          .clickEffect(pressFx())
          .onClick(() => {
            const arr: Song[] = this.listSongs();
            if (arr.length > 0) {
              Haptic.tap();
              // 播放全部：切回列表循环，从第一首开始
              Player.get().mode = LoopMode.LIST;
              Player.get().play(arr[0], arr, this.curListName());
            }
          })
          Row({ space: 6 }) {
            Image($r('app.media.ic_shuffle')).width(18).height(18).fillColor(C.TEXT)
            Text('随机播放').fontSize(15).fontColor(C.TEXT)
          }.layoutWeight(1).height(46).justifyContent(FlexAlign.Center).attributeModifier(new CardRow(23))
          // 同上
          .opacity(this.listSongs().length > 0 ? 1 : 0.4)
          .clickEffect(pressFx())
          .onClick(() => {
            const arr: Song[] = this.listSongs();
            if (arr.length > 0) {
              Haptic.tap();
              // 随机播放：切到随机模式，随机挑一首起播
              Player.get().mode = LoopMode.SHUFFLE;
              Player.get().play(arr[Math.floor(Math.random() * arr.length)], arr, this.curListName());
            }
          })
        }.width('100%').padding({ left: 18, right: 18, top: 18 })

        // 三张统计卡
        Row({ space: 10 }) {
          // 三张统计卡：歌曲数 / 总时长 / 平均 BPM，各占 1/3 宽
          StatCard({ value: `${this.listSongs().length}`, label: '首歌曲' }).layoutWeight(1)
          StatCard({ value: this.totalMin(this.listSongs()), label: '总时长' }).layoutWeight(1)
          StatCard({ value: this.avgBpm(this.listSongs()), label: '平均 BPM' }).layoutWeight(1)
        }.width('100%').padding({ left: 18, right: 18, top: 14 })

        // 歌曲列表：玻璃面板按内容高度
        // 小节标题「歌曲」，下面是玻璃面板里的歌曲列表
        Text('歌曲').fontSize(17).fontWeight(FontWeight.Bold).fontColor(C.TEXT).width('100%')
          .padding({ left: 22, top: 22, bottom: 8 })
        Column() {
          // key 用歌曲 id：歌单变化时只重建受影响的行
          ForEach(this.listSongs(), (s: Song, i: number) => {
            // i 是序号，行首显示 1、2、3…（正在播放的行换成音波图标）
            this.detailRow(s, i)
          }, (s: Song) => s.d.id)
          if (this.listSongs().length === 0) {
            Text(this.customSel ? '还没有歌：在播放页「⋯」里收藏到这个歌单' : '这里还没有歌').fontSize(14).fontColor(C.TEXT3)
              .width('100%').textAlign(TextAlign.Center).padding(32)
          }
        }.padding(6).margin({ left: 18, right: 18 }).attributeModifier(new CardCol(24))

        // 节拍相近的推荐
        if (this.similar().length > 0) {
          // 推荐区：BPM 与本歌单平均值最接近、又不在歌单里的 5 首歌
          Text('节拍相近').fontSize(17).fontWeight(FontWeight.Bold).fontColor(C.TEXT).width('100%')
            .padding({ left: 22, top: 22, bottom: 2 })
          Text('不在这个歌单里、BPM 接近的歌').fontSize(12).fontColor(C.TEXT3).width('100%').padding({ left: 22, bottom: 8 })
          Column() {
            ForEach(this.similar(), (s: Song, i: number) => {
              // 传 -1：推荐列表不显示序号
              this.detailRow(s, -1)
            }, (s: Song) => 'sim' + s.d.id)
          }.padding(6).margin({ left: 18, right: 18 }).attributeModifier(new CardCol(24))
        }
        // 底部留白：避免最后一项被悬浮页签和迷你条挡住
        Column().height(180)
      }
    }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top)
      // 滚动期间暂停背景粒子层
      .onScrollStart(() => AmbientCtl.scrolling = true).onScrollStop(() => AmbientCtl.scrolling = false)
    // 换页：详情从右边滑入，返回时滑回右边
    .transition(TransitionEffect.translate({ x: 360 }).combine(TransitionEffect.OPACITY))
  }

  /** 封面拼贴：不足 4 首用第一首的封面整图，4 首以上田字格 */
  /** 歌单封面：取前 4 首的封面拼成 2×2 */
  @Builder
  collage(arr: Song[]) {
    Stack() {
      // 4 首及以上取前 4 张封面拼成田字格；不足则用第一首整图；没有歌显示占位图标
      if (arr.length >= 4) {
        Grid() {
          ForEach(arr.slice(0, 4), (s: Song) => {
            GridItem() {
              CoverView({ song: s, side: 63, radius: 0 })
            }
          }, (s: Song) => 'c' + s.d.id)
        }.columnsTemplate('1fr 1fr').rowsTemplate('1fr 1fr').width(126).height(126)
      } else if (arr.length >= 1) {
        CoverView({ song: arr[0], side: 126, radius: 0 })
      } else {
        Image($r('app.media.ic_lib')).width(44).height(44).fillColor(this.accentA(0.8))
      }
    }
    .width(126).height(126).borderRadius(22).clip(true)
    .linearGradient({ angle: 145, colors: [[this.accentA(0.35), 0], [this.accentA(0.08), 1]] })
    .border({ width: 1, color: 'rgba(255,255,255,0.22)', radius: 22 })
    .shadow({ radius: 30, color: this.accentA(0.45), offsetY: 10 })
  }

  /** 歌单详情里的一行歌曲 */
  @Builder
  detailRow(s: Song, i: number) {
    Row({ space: 12 }) {
      if (i >= 0) {
        if (Player.get().current?.d.id === s.d.id) {
          Image($r('app.media.ic_wave')).width(18).height(18).fillColor(this.accent())
        } else {
          Text(`${i + 1}`).fontSize(13).fontColor(C.TEXT3).width(18).textAlign(TextAlign.Center)
        }
      }
      CoverView({ song: s, side: 46 })
      Column({ space: 3 }) {
        Text(s.d.title).fontSize(15).fontColor(Player.get().current?.d.id === s.d.id ? this.accent() : C.TEXT)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${s.d.artist} · ${s.d.bpm > 0 ? s.d.bpm + ' BPM' : '未分析'}`).fontSize(12).fontColor(C.TEXT3).maxLines(1)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Text(fmtTime(s.d.durMs)).fontSize(12).fontColor(C.TEXT3)
    }
    .width('100%').height(62).padding({ left: 10, right: 12 }).borderRadius(18)
    // 正在播放的行用主题色淡底高亮
    .backgroundColor(Player.get().current?.d.id === s.d.id ? this.accentA(0.14) : Color.Transparent)
    .clickEffect(pressFx())
    .onClick(() => {
      Haptic.tap();
      // i < 0 表示点的是「节拍相近」推荐：队列就用推荐列表，队列名标为「节拍相近」
      if (i >= 0) {
        Player.get().play(s, this.listSongs(), this.curListName());
      } else {
        Player.get().play(s, this.similar(), '节拍相近');
      }
    })
  }

  /** 智能歌单的整理规则说明 */
  private listDesc(): string {
    if (this.customSel) {
      return '在播放页「⋯」里把正在听的歌收藏进来';
    }
    return this.listSel >= 0 ? `自动整理：${this.lists[this.listSel].sub}` : '';
  }

  /** 一组歌的总时长（分钟） */
  private totalMin(arr: Song[]): string {
    let ms: number = 0;
    for (const s of arr) {
      ms += s.d.durMs;
    }
    return `${Math.round(ms / 60000)} 分`;
  }

  /** 一组歌的平均 BPM */
  private avgBpm(arr: Song[]): string {
    const b: number[] = arr.filter((s: Song): boolean => s.d.bpm > 0).map((s: Song): number => s.d.bpm);
    return b.length > 0 ? `${Math.round(b.reduce((x: number, y: number): number => x + y, 0) / b.length)}` : '—';
  }

  /** 歌单之外、BPM 与歌单平均值最接近的 5 首（歌单为空时取全部歌曲里节拍居中的） */
  private similar(): Song[] {
    const inList: Song[] = this.listSongs();
    const ids: Set<string> = new Set<string>(inList.map((s: Song): string => s.d.id));
    const b: number[] = inList.filter((s: Song): boolean => s.d.bpm > 0).map((s: Song): number => s.d.bpm);
    // 歌单内歌曲的平均 BPM；歌单为空时以 110 为基准
    const avg: number = b.length > 0 ? b.reduce((x: number, y: number): number => x + y, 0) / b.length : 110;
    return Library.get().songs
      .filter((s: Song): boolean => !ids.has(s.d.id) && s.d.bpm > 0)
      // 与平均 BPM 差距越小越靠前，取最近的 5 首
      .sort((a: Song, c: Song): number => Math.abs(a.d.bpm - avg) - Math.abs(c.d.bpm - avg))
      .slice(0, 5);
  }

  /** 「我的歌单」：自建歌单列表 + 新建；长按删除 */
  /** 自建歌单列表：点开详情，长按删除 */
  @Builder
  myPlaylists() {
    Row() {
      Text('我的歌单').fontSize(18).fontWeight(FontWeight.Bold).fontColor(C.TEXT).layoutWeight(1)
      if (this.creating) {
        // 点「新建」后原地变成输入框，回车创建；$$ 双向绑定 newName
        TextInput({ placeholder: '歌单名，回车创建', text: $$this.newName })
          .width(180).height(36).fontSize(14).fontColor(C.TEXT).placeholderColor(C.TEXT3)
          .backgroundColor(C.CARD2).borderRadius(18).defaultFocus(true)
          .onSubmit(() => {
            const n: string = this.newName.trim();
            if (n) {
              Library.get().createPlaylist(n);
            }
            this.creating = false;
            this.newName = '';
          })
      } else {
        Text('＋ 新建').fontSize(14).fontColor(this.accent()).height(34).padding({ left: 14, right: 14 })
          .borderRadius(17).backgroundColor(C.CARD2)
          .clickEffect(pressFx())
          .onClick(() => {
            Haptic.tap();
            this.creating = true;
          })
      }
    }.width('100%').padding({ left: 22, right: 18, top: 26, bottom: 10 })
    if (Library.get().playlists.length === 0) {
      // 空状态提示
      Text('还没有自建歌单。新建后，在播放页「⋯」里把正在听的歌收藏进去').fontSize(13).fontColor(C.TEXT3)
        .width('100%').padding({ left: 22, right: 22 })
    }
    Column({ space: 8 }) {
      ForEach(Library.get().playlists, (p: PlaylistData) => {
        Row({ space: 12 }) {
          // 歌单封面：取第一首歌的封面（歌单为空时 undefined，CoverView 会显示占位）
          CoverView({ song: Library.get().playlistSongs(p)[0], side: 52 })
          Column({ space: 3 }) {
            Text(p.name).fontSize(16).fontWeight(FontWeight.Medium).fontColor(C.TEXT).maxLines(1)
            Text(`${Library.get().playlistSongs(p).length} 首 · 长按删除`).fontSize(12).fontColor(C.TEXT3)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Image($r('app.media.ic_right')).width(16).height(16).fillColor(C.TEXT3)
        }
        .width('100%').height(72).padding({ left: 10, right: 14 }).attributeModifier(new CardRow(22))
        .clickEffect(pressFx())
        .onClick(() => {
          Haptic.tap();
          this.openList(-1, p.id);
        })
        // 长按弹确认框删除歌单（只删歌单，不删里面的歌曲）
        .gesture(LongPressGesture().onAction(() => {
          Haptic.tap();
          this.getUIContext().showAlertDialog({
            title: `删除歌单「${p.name}」？`, message: '只删除歌单，不删除里面的歌曲',
            primaryButton: { value: '取消', action: () => {} },
            secondaryButton: { value: '删除', fontColor: '#FF6B6B', action: () => Library.get().deletePlaylist(p.id) }
          });
        }))
      // 键带歌曲数：歌单增减歌曲后这一行会刷新
      }, (p: PlaylistData) => `${p.id}_${p.ids.length}`)
    }.padding({ left: 18, right: 18 })
  }

  /** 当前打开的歌单名，播放时作为队列名 */
  private curListName(): string {
    if (this.customSel) {
      return Library.get().playlists.find((p: PlaylistData): boolean => p.id === this.customSel)?.name ?? '歌单';
    }
    return this.listSel >= 0 ? this.lists[this.listSel].name : '';
  }

  /** 听歌报告弹窗（本周海报，可存相册） */
  @Builder
  reportBuilder() {
    ReportSheet({ kind: PeriodKind.WEEK, off: 0, accent: this.accent() })
  }

  /** 返回键：先退统计子页，再退统计页 */
  onBackPress(): boolean {
    // 返回键逐级退出：统计子页 -> 统计页 -> 歌单详情 -> 最后才交给系统（退出应用）
    if (this.statsSub >= 0) {
      // 先退子页，保持逐级返回
      this.animSub(-1);
      return true;
    }
    if (this.statsOpen) {
      // 再退统计页
      this.animStats(false);
      return true;
    }
    if (this.listSel >= 0 || this.customSel) {   // 歌单详情：返回歌单列表，不退出应用
      this.openList(-1, '');
      return true;
    }
    return false;
  }

  /** 打开/关闭听歌统计页（横向滑入滑出） */
  private animStats(open: boolean): void {
    // 340ms 快出慢入：统计页从右侧滑入 / 滑出
    this.getUIContext().animateTo({ duration: 340, curve: Curve.FastOutSlowIn }, () => {
      this.statsOpen = open;
      this.statsSub = -1;
    });
  }

  /** 统计页里打开/关闭时长、排行、时段子页 */
  private animSub(s: number): void {
    this.getUIContext().animateTo({ duration: 320, curve: Curve.FastOutSlowIn }, () => this.statsSub = s);
  }

  /** 「我的」页：曲库概况、四个快捷按钮、统计概览、视觉选择 */
  @Builder
  mePage() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 4 }) {
          Title3D({ text: '我的', accent: this.accent() })
          // 曲库概况一行带过（直接写在这里：@Builder 按值传参不会随数据刷新）
          // 曲库概况：总数、喜欢数、累计播放次数
          Text(`曲库 ${Library.get().songs.length} 首 · 喜欢 ${Library.get().songs.filter((s: Song): boolean => s.d.fav).length} · ` +
            `累计播放 ${this.totalPlays()} 次`).fontSize(12).fontColor(C.TEXT3).padding({ left: 4 })
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 6, top: topInset(this.avoid) + 6 })

        // 常用操作：一排四个，一下就能点到
        Row() {
          // 快捷按钮一排四个，各占 1/4 宽：导入 / 联网补全 / 统计 / 报告
          QuickTile({ icon: $r('app.media.ic_import'), label: '导入音乐', accent: this.accent(),
            onTap: () => this.importSongs() }).layoutWeight(1)
          // 联网补全：retry=true 会重试以前没补上的；队列有任务时图标下方显示数量
          QuickTile({ icon: $r('app.media.ic_sync'), label: '联网补全', accent: this.accent(), turn: this.syncTurn,
            sub: OnlineFill.get().pending > 0 || OnlineFill.get().busyId ? `队列 ${OnlineFill.get().pending + 1}` : '',
            onTap: () => {
              this.syncTurn++;
              OnlineFill.get().enqueueMissing(true);
            } }).layoutWeight(1)
          QuickTile({ icon: $r('app.media.ic_chart'), label: '听歌统计', accent: this.accent(),
            onTap: () => this.animStats(true) }).layoutWeight(1)
          QuickTile({ icon: $r('app.media.ic_poster'), label: '听歌报告', accent: this.accent(),
            onTap: () => this.reportSheet = true }).layoutWeight(1)
        }
        .width('100%').padding({ top: 14, bottom: 12 }).attributeModifier(new CardRow(28))
        // 听歌报告用半模态弹窗（LARGE 高度），双向绑定 reportSheet
        .bindSheet($$this.reportSheet, this.reportBuilder(), {
          height: SheetSize.LARGE, backgroundColor: SHEET_BG, dragBar: true, showClose: false, blurStyle: SHEET_BLUR
        })

        StatsOverview({ accent: this.accent(), onOpen: () => this.animStats(true) })

        this.visPicker()

        Column() {
          Row({ space: 14 }) {
            Stack() {
              Image($r('app.media.ic_wave')).width(20).height(20).fillColor(this.accent())
            }.width(40).height(40).borderRadius(20).backgroundColor(C.CARD2)
            Column({ space: 2 }) {
              // 节拍密度开关：稀（只在强拍冲击）/ 中 / 密（更多拍点触发）
              Text('节拍密度').fontSize(15).fontColor(C.TEXT)
              Text('播放页节拍冲击的多少').fontSize(12).fontColor(C.TEXT3)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Row({ space: 4 }) {
              // 节拍密度三档，写入 Player.density，tick 里据此筛选节拍
              ForEach(['稀', '中', '密'], (n: string, i: number) => {
                Text(n).fontSize(13).width(34).height(30).textAlign(TextAlign.Center).borderRadius(15)
                  .fontColor(Player.get().density === i ? C.INK : C.TEXT2)
                  .backgroundColor(Player.get().density === i ? this.accent() : C.CARD2)
                  .animation({ duration: 200 })
                  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.88 })
                  .onClick(() => {
                    Haptic.tap();
                    Player.get().density = i;
                  })
              }, (n: string) => n)
            }
          }.width('100%').padding({ left: 8, right: 8, top: 12, bottom: 12 })
        }.padding({ left: 8, right: 8, top: 4, bottom: 4 }).attributeModifier(new CardCol(28))

        // 底部留白：避免最后一项被悬浮页签和迷你条挡住
        Column().height(180)
      }.padding({ left: 16, right: 16 })
    }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top)
      // 滚动期间暂停背景粒子层
      .onScrollStart(() => AmbientCtl.scrolling = true).onScrollStop(() => AmbientCtl.scrolling = false)
  }

  /** 播放页视觉效果：四张实拍预览图，点一张就切换（预览图缓慢推拉，像在动） */
  /** 播放页视觉选择：四种视觉的实拍预览，点选即切换 */
  @Builder
  visPicker() {
    Column({ space: 12 }) {
      Row() {
        Text('播放页视觉').fontSize(16).fontWeight(FontWeight.Bold).fontColor(C.TEXT).layoutWeight(1)
        // 当前选中的视觉名
        Text(`当前：${VIS_NAMES[Player.get().visMode]}`).fontSize(12).fontColor(this.accent())
      }.width('100%').padding({ left: 4, right: 4 })
      Grid() {
        ForEach(VIS_NAMES, (n: string, i: number) => {
          GridItem() {
            Stack({ alignContent: Alignment.BottomStart }) {
              Image(VIS_IMGS[i]).width('100%').height('100%').objectFit(ImageFit.Cover)
                // 预览图缓慢放大再缩回（周期约 5 秒，每张错开 0.7 秒），像在动
                .scale({ x: this.visZoom ? 1.14 : 1, y: this.visZoom ? 1.14 : 1 })
                .animation({ duration: 5200 + i * 700, iterations: -1, playMode: PlayMode.Alternate, curve: Curve.EaseInOut })
              // 底部暗纱 + 文字
              Column({ space: 2 }) {
                Text(n).fontSize(15).fontWeight(FontWeight.Bold).fontColor(Color.White)
                Text(VIS_SUBS[i]).fontSize(10).fontColor('rgba(255,255,255,0.7)').maxLines(1)
              }
              .alignItems(HorizontalAlign.Start).width('100%').padding({ left: 12, right: 8, bottom: 10, top: 26 })
              // 底部暗纱：保证白字在任何封面上都看得清
              .linearGradient({ angle: 180, colors: [['rgba(0,0,0,0)', 0], ['rgba(0,0,0,0.72)', 1]] })
              if (Player.get().visMode === i) {
                // 选中标记：右上角主题色圆底对勾，出现时从 0.3 倍弹出
                Image($r('app.media.ic_check')).width(14).height(14).fillColor(C.INK)
                  .padding(4).borderRadius(11).backgroundColor(this.accent())
                  .position({ right: 10, top: 10 })
                  .transition(TransitionEffect.scale({ x: 0.3, y: 0.3 }).combine(TransitionEffect.OPACITY).animation({ duration: 220 }))
              }
            }
            .width('100%').aspectRatio(1).borderRadius(22).clip(true)
            .border({ width: Player.get().visMode === i ? 2 : 0.6,
              color: Player.get().visMode === i ? this.accent() : 'rgba(255,255,255,0.14)', radius: 22 })
            .shadow(Player.get().visMode === i ? { radius: 22, color: this.accentA(0.45), offsetY: 6 } :
              { radius: 14, color: 'rgba(0,0,0,0.3)', offsetY: 6 })
            .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.94 })
            .onClick(() => {
              Haptic.tap();
              // 切换视觉：保存设置，并通知原生渲染层换一套着色和相机参数
              Player.get().setVisMode(i);
            })
          }
        }, (n: string) => n)
      }
      .columnsTemplate('1fr 1fr').columnsGap(12).rowsGap(12)
      .width('100%').height(this.visGridH)
      .onAreaChange((o: Area, n: Area) => this.visGridH = (n.width as number) + 12)   // 两行正方形 = 宽 + 行距
      // 出现后才开启推拉动画
      .onAppear(() => this.visZoom = true)
    }.padding(14).attributeModifier(new CardCol(28))
  }


  /** 全屏模态里的播放页 */
  @Builder
  nowCover() {
    NowPlaying({
      topPad: topInset(this.avoid), bottomPad: bottomInset(this.avoid),
      onClose: () => this.showNow = false
    })
  }

  build() {
    // 页面根容器：背景层 + 粒子层 + 页签，统计页作为覆盖层盖在最上面
    Stack({ alignContent: Alignment.Bottom }) {
      // 最底层：当前封面的强模糊背景
      Backdrop({ song: Player.get().current })
      // 点阵粒子背景：播放页打开时暂停；节拍涟漪从迷你条唱片位置扩散
      Ambient({
        accent: this.accent(), active: !this.showNow, playing: Player.get().playing,
        originX: 40, originY: this.miniY()
      })
      // 系统 HDS 悬浮页签：图标 + 文字常驻、系统玻璃材质；迷你播放条放进它自带的 miniBar 位置
      HdsTabs({ barPosition: BarPosition.End, index: this.page }) {
        TabContent() {
          LibraryView({
            topPad: topInset(this.avoid), accent: this.accent(),
            bottomSpace: Player.get().current ? 170 : 100, onImport: () => this.importSongs()
          })
        }.tabBar(this.tabItem(0, $r('app.media.ic_lib'), '曲库'))

        TabContent() {
          this.playlistPage()
        }.tabBar(this.tabItem(1, $r('app.media.ic_list'), '歌单'))

        TabContent() {
          this.mePage()
        }.tabBar(this.tabItem(2, $r('app.media.ic_me'), '我的'))
      }
      // 内容延伸到页签下面，页签悬浮在内容之上
      .barOverlap(true)
      .barFloatingStyle({
        // 悬浮页签离屏幕底边 12vp
        barBottomMargin: 12,
        systemMaterialEffect: {
          // 使用系统自适应材质（HDS），自动跟随壁纸/背景选择玻璃效果
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        },
        // 有歌时才显示迷你播放条（竖向排在页签上方）
        miniBar: Player.get().current !== undefined ? {
          miniBarBuilder: () => this.miniBar(),
          // 迷你条在页签上方竖向排列
          barLayoutMode: HdsBarLayoutMode.VERTICAL
        } : undefined
      })
      // 切页：震动反馈，并重置歌单选择，保证回到总览
      .onChange((i: number) => {
        Haptic.tap();
        this.page = i;
        this.listSel = -1;
        this.customSel = '';
      })
      .width('100%').height('100%')
      .backgroundColor(Color.Transparent)

      // 听歌统计页：盖在页签上面，从右侧滑入
      if (this.statsOpen) {
        Stack() {
          Backdrop({ song: Player.get().current })
          StatsPage({
            accent: this.accent(), topPad: topInset(this.avoid), bottomPad: bottomInset(this.avoid),
            sub: this.statsSub,
            onSub: (s: number) => this.animSub(s),
            onClose: () => this.animStats(false),
            onReport: () => this.reportSheet = true
          })
        }
        .width('100%').height('100%')
        .transition(TransitionEffect.translate({ x: 420 }))
      }
    }
    .width('100%').height('100%')
    .backgroundColor(C.INK)
    // 页面高度变化时更新，miniY() 据此算出涟漪起点
    .onSizeChange((o: SizeOptions, n: SizeOptions) => this.pageH = n.height as number)
    // 内容延伸到状态栏和导航条下面（全面沉浸），文字控件自己用避让区让开
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    // 播放页做成全屏模态，背景色比主界面更深
    .bindContentCover($$this.showNow, this.nowCover(), { modalTransition: ModalTransition.DEFAULT, backgroundColor: '#060509' })
  }

  /** 迷你条小唱片中心的纵坐标（节拍涟漪从这里扩散） */
  private miniY(): number {
    // 小唱片中心：导航胶囊(58+6 边距) + 间距 6 + 播放条半高 33
    // 从下往上数：导航条避让 + 6 边距 + 58 页签高 + 6 间距 + 33 迷你条半高 = 唱片中心
    return this.pageH - bottomInset(this.avoid) - 6 - 58 - 6 - 33;
  }

  /** 主题色相偏移后的颜色；alpha 是两位十六进制透明度（ArkUI 支持 #AARRGGBB） */
  private tint(off: number, v: number, alpha?: string): string {
    // 在封面主题色相上加偏移，再取模回到 0~360
    const h: number = ((Player.get().current?.d.hue ?? 30) + off) % 360;
    // 饱和度固定 0.6，亮度 v 由调用方决定
    const c: string = hex(hsv(h, 0.6, v));   // ArkUI 颜色不支持 hsl()，转成 #RRGGBB
    // ArkUI 8 位色是 #AARRGGBB：把透明度放在 # 后面、去掉原来的 #
    return alpha ? `#${alpha}${c.substring(1)}` : c;
  }

  /** 智能歌单里的歌曲数 */
  private countOf(l: SmartList): number {
    return Library.get().songs.filter(l.filter).length;
  }

  /** 当前打开歌单的歌曲（智能歌单按规则筛选，自建歌单按收藏顺序） */
  private listSongs(): Song[] {
    if (this.customSel) {
      const p: PlaylistData | undefined = Library.get().playlists.find((x: PlaylistData): boolean => x.id === this.customSel);
      return p ? Library.get().playlistSongs(p) : [];
    }
    if (this.listSel < 0) {
      return [];
    }
    const l: SmartList = this.lists[this.listSel];
    const arr: Song[] = Library.get().songs.filter(l.filter);
    // 「最常播放」按播放次数从高到低排，其余保持曲库顺序
    if (l.name === '最常播放') {
      arr.sort((a: Song, b: Song): number => b.d.plays - a.d.plays);
    }
    return arr;
  }

  /** 曲库累计播放次数 */
  private totalPlays(): number {
    let n: number = 0;
    for (const s of Library.get().songs) {
      n += s.d.plays;
    }
    return n;
  }
}

/**
 * 迷你播放条（放进 HdsTabs 的 miniBar），静止不随节拍跳。
 * 单独做成组件：系统迷你条用自己的节点树渲染 @Builder，子组件收不到参数更新；组件自己读 Player，状态变了自己刷新。
 */
@ComponentV2
struct MiniBar {
  @Event onOpen: () => void = () => {};
  @Local spin: number = 0;          // 封面旋转角度（播放时顺时针匀速增加，暂停时停在原处）
  private spinTimer: number = -1;

  /** 迷你条出现：启动封面旋转计时（播放时转动） */
  aboutToAppear(): void {
    // 每 50ms 转 1°（20 秒一圈），配同样时长的线性动画补帧，看起来是连续转动
    this.spinTimer = setInterval(() => {
      if (Player.get().playing) {
        // 每 50ms 加 1 度
        this.spin += 1;
      }
    }, 50);
  }

  /** 迷你条销毁：停掉旋转计时 */
  aboutToDisappear(): void {
    clearInterval(this.spinTimer);
  }

  build() {
    Row({ space: 12 }) {
      Stack() {
        // 封面外圈的环形进度条
        Progress({ value: Player.get().posMs, total: Math.max(1, Player.get().durMs), type: ProgressType.Ring })
          .width(38).height(38).color(accentFor(Player.get().current)).backgroundColor('rgba(255,255,255,0.1)')
          .style({ strokeWidth: 2 })
        // 圆形封面，随 spin 角度旋转
        CoverView({ song: Player.get().current, side: 31, radius: 15.5 })
          .rotate({ angle: this.spin })
          // 50ms 线性补间，把每次 +1° 补成连续转动
          .animation({ duration: 50, curve: Curve.Linear })
      }.width(38).height(38).margin({ left: 4 })
      Column({ space: 2 }) {
        Text(Player.get().current?.d.title ?? '').fontSize(13).fontWeight(FontWeight.Medium).fontColor(C.TEXT)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${Player.get().current?.d.artist ?? ''}  ${fmtTime(Player.get().posMs)}`).fontSize(11).fontColor(C.TEXT3)
          .maxLines(1)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      IconBtn({
        icon: Player.get().playing ? $r('app.media.ic_pause') : $r('app.media.ic_play'), iconSize: 18, side: 36,
        filled: true, accent: accentFor(Player.get().current),
        onTap: () => Player.get().toggle()
      })
      IconBtn({ icon: $r('app.media.ic_next'), iconSize: 20, side: 36, onTap: () => Player.get().next(1) })
    }
    // 系统迷你条高度有限（约 48vp），控件都控制在 38 以内，加节拍弹跳也不出界
    .width('100%').height('100%').padding({ left: 4, right: 6 })
    .clickEffect(pressFx())
    .onClick(() => {
      Haptic.tap();
      this.onOpen();
    })
  }
}

/** 歌单详情的统计卡（数字会随歌单内容变，所以做成组件而不是 @Builder） */
@ComponentV2
struct StatCard {
  @Param value: string = '';
  @Param label: string = '';

  build() {
    Column({ space: 2 }) {
      Text(this.value).fontSize(20).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
      Text(this.label).fontSize(11).fontColor(C.TEXT3)
    }.width('100%').height(66).justifyContent(FlexAlign.Center).attributeModifier(new CardCol(20))
  }
}

/** 「我的」页的快捷按钮：圆形图标 + 名称，可带一行小字（如补全队列）；turn 每 +1 图标转一圈 */
@ComponentV2
struct QuickTile {
  @Param icon: Resource = $r('app.media.ic_import');
  @Param label: string = '';
  @Param sub: string = '';
  @Param accent: string = '#E3A35C';
  @Param turn: number = 0;
  @Event onTap: () => void = () => {};

  build() {
    Column({ space: 6 }) {
      Stack() {
        SpinIcon({ icon: this.icon, iconSize: 22, color: this.accent, turn: this.turn })
      }.width(48).height(48).borderRadius(24).backgroundColor(C.CARD2)
      Text(this.label).fontSize(12).fontColor(C.TEXT)
      // 没有小字时放一个空格占位，保证四个按钮高度一致
      Text(this.sub || ' ').fontSize(10).fontColor(this.accent).height(12)
    }
    .width('100%')
    .clickEffect(pressFx())
    .onClick(() => {
      Haptic.tap();
      this.onTap();
    })
  }
}
