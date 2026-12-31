/**
 * 曲库列表：按拼音首字母 / 歌手 / 专辑 / 最近添加分组，分组标题吸顶；
 * 右侧 AlphabetIndexer 首字母索引条快速跳转；正在播放的歌不在屏幕内时显示「定位」按钮。
 * 列表用 Repeat 虚拟滚动，几百首歌只创建屏幕附近的行。
 */
import { Library } from '../model/Library';
import { Player } from '../model/Player';
import { Song, accentOf } from '../model/Song';
import { CoverView, Finger } from './CoverView';
import { C } from '../common/Theme';
import { IconBtn, Haptic, pressFx, CardList } from './Controls';
import { Title3D } from './Title3D';
import { AmbientCtl } from './Ambient';

// 一组歌：key 是分组名（字母/歌手/专辑/搜索结果标题），songs 是组内歌曲
class Group {
  key: string = '';
  songs: Song[] = [];
}

// 顶部分类：歌曲（按拼音首字母）/ 歌手 / 专辑 / 最近添加
const TABS: string[] = ['歌曲', '歌手', '专辑', '最近'];
// 右侧索引条的字母表，# 代表非字母开头
const AZ: string[] = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ#'.split('');
const AZ_ITEM: number = 17;   // 索引条每个字母的高度（itemSize）
const AZ_PAD: number = 4;     // 索引条自带的上内边距

/** 曲库中的一行歌曲：封面 + 歌名/歌手·专辑 + 右侧节拍指纹和 BPM */
@ComponentV2
struct SongRow {
  @Param song: Song | undefined = undefined;
  // 是否正在播放：true 时歌名变主题色、整行淡底高亮
  @Param isCur: boolean = false;
  @Param accent: string = C.DEFAULT_ACCENT;

  build() {
    Row({ space: 12 }) {
      CoverView({ song: this.song, side: 48 })
      Column({ space: 3 }) {
        Text(this.song?.d.title ?? '').fontSize(15).fontWeight(FontWeight.Medium)
          .fontColor(this.isCur ? this.accent : C.TEXT).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${this.song?.d.artist ?? ''}${this.song?.d.album ? ' · ' + this.song?.d.album : ''}`)
          .fontSize(12).fontColor(C.TEXT3).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Column({ space: 3 }) {
        // 节拍指纹小图 + 下面一行 BPM（未分析显示 ··）
        Finger({ vals: this.song?.d.finger ?? [], color: this.isCur ? this.accent : C.TEXT2 })
        Text(this.song && this.song.d.bpm > 0 ? `${this.song.d.bpm}` : '··').fontSize(9).fontColor(C.TEXT3)
      }.alignItems(HorizontalAlign.End)
    }
    // 行高 64，左右留白；margin 让高亮底不贴到玻璃面板边
    .height(64).padding({ left: 8, right: 12 })
    .margin({ left: 6, right: 6 })
    .borderRadius(20)
    // 正在播放的那一行：主题色淡底 + 细亮边
    .backgroundColor(this.isCur && this.song ? accentOf(this.song.d.hue, this.song.d.sat, 0.14) : Color.Transparent)
    .border({ width: this.isCur ? 0.6 : 0, color: this.isCur && this.song ? accentOf(this.song.d.hue, this.song.d.sat, 0.3) : Color.Transparent })
  }
}

@ComponentV2
export struct LibraryView {
  // 顶部避让高度（状态栏），由 Index 传入
  @Param topPad: number = 36;
  // 列表底部留白，给悬浮页签和迷你条让位（有歌在播放时更大）
  @Param bottomSpace: number = 170;
  @Param accent: string = C.DEFAULT_ACCENT;
  @Event onImport: () => void = () => {};
  @Local tab: number = 0;
  // 索引条当前选中的字母下标
  @Local azSel: number = 0;
  @Local azTouch: boolean = false;     // 手指按在索引条上时显示跟随气泡
  // 正在播放的那首是否在屏幕内；不在时显示「定位」按钮
  @Local curVisible: boolean = true;
  @Local searching: boolean = false;   // 搜索模式：分类胶囊换成搜索框
  @Local query: string = '';
  private scroller: ListScroller = new ListScroller();

  /** 搜索：按歌名、歌手、专辑模糊匹配（忽略大小写和空格），歌名命中的排前面 */
  private searchHits(songs: Song[]): Song[] {
    const q: string = this.query.replace(/\s+/g, '').toLowerCase();
    if (!q) {
      return [];
    }
    const norm = (t: string): string => t.replace(/\s+/g, '').toLowerCase();
    // 三个桶：歌名命中 / 歌手命中 / 专辑命中；最后按这个顺序拼接，歌名优先
    const scored: Song[][] = [[], [], []];
    for (const s of songs) {
      if (norm(s.d.title).includes(q)) {
        scored[0].push(s);
      } else if (norm(s.d.artist).includes(q)) {
        scored[1].push(s);
      } else if (norm(s.d.album).includes(q)) {
        scored[2].push(s);
      }
    }
    return scored[0].concat(scored[1], scored[2]);
  }

  /** 退出搜索，恢复分类视图 */
  private closeSearch(): void {
    this.searching = false;
    // 清空关键词并退出搜索后，回到列表顶部
    this.query = '';
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
  }

  /** 按当前分类分组（曲库变化或切分类时重算） */
  @Computed
  get groups(): Group[] {
    // 读一下 version 只是为了建立依赖：导入新歌后 @Computed 会重新计算
    const ver: number = Library.get().version;   // 依赖：导入新歌后重算
    const songs: Song[] = Library.get().songs.slice();
    if (this.searching) {
      const g: Group = new Group();
      g.songs = this.searchHits(songs);
      g.key = `搜索结果 · ${g.songs.length} 首`;
      // ver >= 0 恒为真，仅用来让编译器认为 ver 被使用；没有命中则返回空数组
      return ver >= 0 && g.songs.length > 0 ? [g] : [];
    }
    const map: Map<string, Song[]> = new Map<string, Song[]>();
    // 分组键：歌手页按歌手、专辑页按专辑、歌曲页按首字母（缺失时归入「未知…」或 #）
    const keyOf = (s: Song): string => {
      if (this.tab === 1) {
        return s.d.artist || '未知歌手';
      }
      if (this.tab === 2) {
        return s.d.album || '未知专辑';
      }
      return s.d.initial || '#';
    };
    if (this.tab === 3) {
      songs.sort((a: Song, b: Song): number => b.d.addedAt - a.d.addedAt);
      const g: Group = new Group();
      g.key = `最近添加 · ${songs.length} 首`;
      g.songs = songs;
      return ver >= 0 ? [g] : [];
    }
    for (const s of songs) {
      const k: string = keyOf(s);
      if (!map.has(k)) {
        map.set(k, []);
      }
      map.get(k)!.push(s);
    }
    const out: Group[] = [];
    map.forEach((v: Song[], k: string) => {
      // 组内按歌名拼音排序
      v.sort((a: Song, b: Song): number => a.d.title.localeCompare(b.d.title, 'zh'));
      const g: Group = new Group();
      g.key = k;
      g.songs = v;
      out.push(g);
    });
    out.sort((a: Group, b: Group): number => {
      if (this.tab === 0) {
        // 字母组按字母序，# 组排最后（用 ZZ 代替 # 参与比较）
        return (a.key === '#' ? 'ZZ' : a.key).localeCompare(b.key === '#' ? 'ZZ' : b.key);
      }
      return a.key.localeCompare(b.key, 'zh');
    });
    return out;
  }

  /** 当前分类下所有歌按显示顺序展开（定位当前歌用） */
  private flat(): Song[] {
    const all: Song[] = [];
    for (const g of this.groups) {
      all.push(...g.songs);
    }
    return all;
  }

  /** 正在播放的歌在第几组第几个 */
  private curPos(): number[] {
    const id: string = Player.get().current?.d.id ?? '';
    const gs: Group[] = this.groups;
    for (let g = 0; g < gs.length; g++) {
      const i: number = gs[g].songs.findIndex((s: Song): boolean => s.d.id === id);
      if (i >= 0) {
        return [g, i];
      }
    }
    return [-1, -1];
  }

  /** 分组标题（字母、歌手、专辑） */
  @Builder
  header(key: string, n: number) {
    // 「歌曲」页歌曲一首挨一首平铺，不显示字母标题（首字母只在右侧索引条里）；歌手、专辑页保留分组名
    if (this.tab === 0 && !this.searching) {
      // 歌曲页不显示分组标题（用 0 高度占位，因为 header 必须有内容）
      Column().height(0)
    } else {
      Row() {
        Text(key).fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.accent)
        if (!this.searching) {
          Text(`  ${n}`).fontSize(11).fontColor(C.TEXT3)
        }
      }
      .width('100%').height(36).padding({ left: 16, top: 8 })
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column() {
        // 页头
        // 页头：左边 3D 标题，右边搜索和导入两个玻璃圆按钮
        Row({ space: 4 }) {
          Title3D({ text: '曲库', accent: this.accent })
          Blank()
          IconBtn({ icon: $r('app.media.ic_search'), iconSize: 21, side: 44, glassBg: true, active: this.searching,
            // 搜索按钮是开关：搜索中再点就退出搜索
            accent: this.accent, onTap: () => this.searching ? this.closeSearch() : (this.searching = true) })
          IconBtn({ icon: $r('app.media.ic_import'), iconSize: 22, side: 44, glassBg: true, onTap: () => this.onImport() })
        }.width('100%').padding({ left: 22, right: 16, top: this.topPad + 6 })

        // 标题下方的一行概况（歌曲数、歌手数、导入进度）
        Text(this.stats()).fontSize(12).fontColor(C.TEXT3).width('100%').padding({ left: 22, top: 2 })

        if (this.searching) {
          // 搜索框：输入即筛选，右侧取消退出搜索
          Row({ space: 10 }) {
            Row({ space: 8 }) {
              // 搜索框左侧的放大镜图标
              Image($r('app.media.ic_search')).width(17).height(17).fillColor(C.TEXT3)
              // 搜索框：输入即筛选（onChange 实时更新 query，@Computed groups 自动重算）
              TextInput({ text: this.query, placeholder: '歌名、歌手或专辑' })
                .defaultFocus(true)
                .layoutWeight(1).height(40).padding(0).fontSize(15).fontColor(C.TEXT)
                .placeholderColor(C.TEXT3).caretColor(this.accent)
                .backgroundColor(Color.Transparent)
                // 键盘右下角显示「搜索」键
                .enterKeyType(EnterKeyType.Search)
                .onChange((v: string) => {
                  this.query = v;
                })
              if (this.query) {
                Image($r('app.media.ic_close')).width(15).height(15).fillColor(C.TEXT2)
                  .padding(4).onClick(() => {
                    this.query = '';
                  })
              }
            }
            .layoutWeight(1).height(42).padding({ left: 14, right: 10 }).borderRadius(21)
            .backgroundColor('rgba(255,255,255,0.10)')
            .border({ width: 0.6, color: 'rgba(255,255,255,0.16)', radius: 21 })
            // 退出搜索，恢复分类视图
            Text('取消').fontSize(15).fontColor(this.accent)
              .onClick(() => {
                Haptic.tap();
                this.closeSearch();
              })
          }
          .width('100%').padding({ left: 22, right: 22, top: 12, bottom: 6 })
          .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -12 })).animation({ duration: 220 }))
        } else {
        // 分类胶囊
        Row({ space: 8 }) {
          // 选中的胶囊填主题色并带光晕，未选中的是淡色玻璃；切换时 200ms 过渡
          ForEach(TABS, (t: string, i: number) => {
            Text(t).fontSize(14).fontWeight(this.tab === i ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.tab === i ? C.INK : C.TEXT2)
              .padding({ left: 16, right: 16 }).height(34).borderRadius(17)
              .backgroundColor(this.tab === i ? this.accent : 'rgba(255,255,255,0.08)')
              .border({ width: this.tab === i ? 0 : 0.5, color: 'rgba(255,255,255,0.1)', radius: 17 })
              .shadow(this.tab === i ? { radius: 14, color: accentOf(Player.get().current?.d.hue ?? 30, 0.6, 0.35), offsetY: 4 } :
                { radius: 0, color: Color.Transparent })
              .animation({ duration: 200, curve: Curve.EaseOut })
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
              .onClick(() => {
                Haptic.tap();
                // 切分类后回到顶部
                this.tab = i;
                this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
              })
          }, (t: string) => t)
        }.width('100%').padding({ left: 22, top: 14, bottom: 8 })
        }

        // 三种空状态：搜索无结果 / 曲库为空（含导入中）；否则显示列表
        if (this.searching && this.groups.length === 0) {
          Column({ space: 12 }) {
            Image($r('app.media.ic_search')).width(40).height(40).fillColor(C.TEXT3)
            // 有关键词显示「没有找到…」，没输入时提示输入
            Text(this.query.trim() ? `没有找到「${this.query.trim()}」` : '输入歌名、歌手或专辑')
              .fontSize(15).fontColor(C.TEXT2)
          }.layoutWeight(1).justifyContent(FlexAlign.Center).padding({ bottom: this.bottomSpace })
        } else if (Library.get().songs.length === 0) {
          Column({ space: 12 }) {
            Image($r('app.media.ic_lib')).width(44).height(44).fillColor(C.TEXT3)
            // 空曲库：导入中显示进度文案，否则引导用户去导入
            Text(Library.get().importing ? '正在导入…' : '曲库还是空的').fontSize(15).fontColor(C.TEXT2)
          }.layoutWeight(1).justifyContent(FlexAlign.Center)
        } else {
          List({ scroller: this.scroller }) {
            ForEach(this.groups, (g: Group) => {
              // 每个分组一个 ListItemGroup，标题吸顶
              ListItemGroup({ header: this.header(g.key, g.songs.length) }) {
                // Repeat + virtualScroll：只创建屏幕附近的行，几百首歌也不卡
                Repeat<Song>(g.songs)
                  .each((ri: RepeatItem<Song>) => {
                    ListItem() {
                      SongRow({
                        song: ri.item, accent: this.accent,
                        isCur: Player.get().current?.d.id === ri.item.d.id
                      })
                    }
                    .clickEffect(pressFx())
                    .onClick(() => {
                      Haptic.tap();
                      // 点歌：队列 = 当前分类下按显示顺序展开的所有歌，队列名随分类变化
                      Player.get().play(ri.item, this.flat(), this.searching ? '搜索结果' :
                        (['全部歌曲', '曲库 · 按歌手', '曲库 · 按专辑', '最近添加'][this.tab] ?? '曲库'));
                    })
                  })
                  .key((s: Song) => s.d.id)
                  .virtualScroll()
              }
              .margin({ left: 4, right: 4 })
            // 分组键带分类号和歌曲数：切分类或数量变化时才重建
            }, (g: Group) => `${this.tab}_${g.key}_${g.songs.length}`)
            ListItem() {
              // 列表末尾的空白项，防止最后几首被悬浮栏遮住
              Column().height(this.searching ? 8 : this.bottomSpace)
            }
          }
          // 搜索结果按内容高度显示（结果少时不留大块空玻璃），多了再滚动
          // 搜索时列表按内容高度显示；平时占满剩余高度
          .layoutWeight(this.searching ? 0 : 1)
          .flexShrink(1)
          // 歌曲页右侧多留 26 给字母索引条；搜索时底部留出悬浮栏高度
          .margin({ left: 12, right: this.tab === 0 && !this.searching ? 26 : 12, bottom: this.searching ? this.bottomSpace : 0 })
          .attributeModifier(new CardList(28))
          .clip(true)
          .sticky(StickyStyle.None)
          // 列表首项离玻璃面板顶边 6vp
          .contentStartOffset(6)
          // 预创建屏幕外 6 项，快速滑动时不出现空白
          .cachedCount(6)
          .scrollBar(BarState.Off)
          // 到顶/到底有弹性回弹
          .edgeEffect(EdgeEffect.Spring)
          .onScrollStart(() => AmbientCtl.scrolling = true)
          .onScrollStop(() => AmbientCtl.scrolling = false)
          // 列表滚动时，让索引条的高亮字母跟着首个可见分组走（手指在索引条上时不抢）
          .onScrollIndex((start: number) => {
            const g: Group | undefined = this.groups[start];
            if (this.tab === 0 && g !== undefined && !this.azTouch) {
              const k: number = AZ.indexOf(g.key);
              if (k >= 0 && k !== this.azSel) {
                this.azSel = k;
              }
            }
          })
          .onScrollVisibleContentChange((s: VisibleListContentInfo, e: VisibleListContentInfo) => {
            const cp: number[] = this.curPos();
            if (cp[0] < 0) {
              this.curVisible = true;
              return;
            }
            // 把「分组号 + 组内序号」编码成一个数（组内不会超过 10000 首），便于比较当前歌是否在可见区间
            const a: number = s.index * 10000 + (s.itemIndexInGroup ?? 0);
            const b: number = e.index * 10000 + (e.itemIndexInGroup ?? 9999);
            const c: number = cp[0] * 10000 + cp[1];
            this.curVisible = c >= a && c <= b;
          })
        }
      }.width('100%').height('100%')

      // 首字母索引条
      // 只有「歌曲」页、非搜索、曲库非空时才显示索引条
      if (this.tab === 0 && !this.searching && Library.get().songs.length > 0) {
        AlphabetIndexer({ arrayValue: AZ, selected: this.azSel })
          // 顶部偏移 = 避让高度 + 页头、统计行、分类胶囊的总高度约 130
          .margin({ top: this.topPad + 130, right: 2 })
          // 每个字母高 17，气泡位置也用这个值换算
          .itemSize(AZ_ITEM).font({ size: 10, weight: FontWeight.Medium })
          .color(C.TEXT3).selectedColor(C.INK).selectedBackgroundColor(this.accent)
          // 关掉系统自带的弹出气泡，改用下面自绘的、紧贴字母左边的气泡
          .usingPopup(false)
          .onTouch((e: TouchEvent) => {
            if (e.type === TouchType.Down) {
              this.azTouch = true;
            } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
              this.azTouch = false;
            }
          })
          .onSelect((i: number) => {
            Haptic.tap();
            // 气泡跟手指选中的字母走；没有歌的字母（X、Y…）或列表已到底时列表不滚，不能等滚动回调来改
            // 立即更新选中字母（没有歌的字母列表不会滚动，不能等滚动回调）
            this.azSel = i;
            const gi: number = this.groups.findIndex((g: Group): boolean => g.key === AZ[i]);
            if (gi >= 0) {
              this.scroller.scrollToIndex(gi);
            }
          })
      }

      // 跟随气泡：贴在选中字母左边，随手指上下移动
      // 气泡：圆形缺右下角的水滴形，纵向位置 = 索引条起点 + 字母序号 × 字高，居中对齐
      if (this.tab === 0 && !this.searching && Library.get().songs.length > 0) {
        // 气泡里显示当前字母
        Text(AZ[this.azSel]).fontSize(24).fontWeight(FontWeight.Bold).fontColor(C.INK).textAlign(TextAlign.Center)
          .width(52).height(52).borderRadius({ topLeft: 26, bottomLeft: 26, topRight: 26, bottomRight: 6 })
          .backgroundColor(this.accent)
          .shadow({ radius: 14, color: 'rgba(0,0,0,0.45)' })
          .position({ right: 30, top: this.topPad + 130 + AZ_PAD + this.azSel * AZ_ITEM + AZ_ITEM / 2 - 26 })
          // 手指按下才显示，并带弹出缩放；hitTestBehavior None 保证气泡不挡手势
          .opacity(this.azTouch ? 1 : 0).scale({ x: this.azTouch ? 1 : 0.6, y: this.azTouch ? 1 : 0.6 })
          .animation({ duration: 160, curve: Curve.EaseOut })
          .hitTestBehavior(HitTestMode.None)
      }

      // 定位到正在播放
      // 当前歌滚出屏幕时，右下角出现圆形「定位」按钮
      if (Player.get().current !== undefined && !this.curVisible) {
        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.ic_locate')).width(22).height(22).fillColor(C.INK)
        }
        // 定位按钮：44 圆形、主题色底
        .width(44).height(44).backgroundColor(this.accent)
        .shadow({ radius: 16, color: 'rgba(0,0,0,0.5)' })
        .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.85 })
        // 位置：靠右，离底边比留白少 30，正好悬在迷你条上方
        .position({ right: 34, bottom: this.bottomSpace - 30 })
        .transition(TransitionEffect.scale({ x: 0.5, y: 0.5 }).combine(TransitionEffect.OPACITY).animation({ duration: 200 }))
        .onClick(() => {
          Haptic.tap();
          const cp: number[] = this.curPos();
          if (cp[0] >= 0) {
            // 带动画滚到那首歌，并让它停在屏幕中央
            this.scroller.scrollToItemInGroup(cp[0], cp[1], true, ScrollAlign.CENTER);
          }
        })
      }
    }
    .width('100%').height('100%')
  }

  /** 标题下方的曲库概况：N 首 · N 位歌手 */
  private stats(): string {
    const lib: Library = Library.get();
    // 用 Set 去重统计歌手数
    const artists: Set<string> = new Set<string>(lib.songs.map((s: Song): string => s.d.artist));
    let tail: string = '';
    // 导入中追加「分析中 已分析/总数」进度
    if (lib.importing) {
      tail = ` · 分析中 ${lib.progress.analyzed}/${lib.progress.total}`;
    }
    return `${lib.songs.length} 首 · ${artists.size} 位歌手${tail}`;
  }
}

export function accentFor(s: Song | undefined): string {
  return s ? accentOf(s.d.hue, s.d.sat) : C.DEFAULT_ACCENT;
}
