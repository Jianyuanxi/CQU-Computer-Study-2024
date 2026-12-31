/**
 * 搜索地点：关键词或分类搜索（Map Kit site.searchByText），一键加为终点，或点结果在地图上查看。
 */
import { window } from '@kit.ArkUI';
import { map } from '@kit.MapKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { TripStore } from '../service/TripStore';
import { PlaceItem, PlaceService } from '../service/PlaceService';
import { LatLngPoint, TripStop } from '../model/TripModels';
import { distanceText } from '../common/TimeUtil';
import { bottomInset, topInset } from '../common/SafeArea';
import { MaterialHelper } from '../common/Material';
import { BlobBg, Chip, EmptyHint, RoundButton } from '../components/Widgets';
import {
  BLUE, BLUE_T, CYAN, CYAN_T, GRAD_MAIN, GREEN, GREEN_D, GREEN_T, INK, INK3, ORANGE_D, ORANGE_T, PINK_D, PINK_T,
  PURPLE_D, PURPLE_T
} from '../common/Theme';

/** 搜索分类：图标块各用一色，只为区分分类 */
class Category {
  label: string = '';
  icon: Resource = $r('sys.symbol.star');
  fg: string = BLUE;
  bg: string = BLUE_T;
}

function cat(label: string, icon: Resource, fg: string, bg: string): Category {
  const c: Category = new Category();
  c.label = label;
  c.icon = icon;
  c.fg = fg;
  c.bg = bg;
  return c;
}

const CATEGORIES: Category[] = [
  cat('景点', $r('sys.symbol.ticket_fill'), BLUE, BLUE_T),
  cat('美食', $r('sys.symbol.fork_knife'), ORANGE_D, ORANGE_T),
  cat('购物', $r('sys.symbol.bag'), PINK_D, PINK_T),
  cat('酒店', $r('sys.symbol.door_service'), PURPLE_D, PURPLE_T),
  cat('地铁站', $r('sys.symbol.subway'), GREEN_D, GREEN_T)
];

@ComponentV2
export struct SearchPlacePage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local store: TripStore = TripStore.get();
  @Local query: string = '';
  @Local results: PlaceItem[] = [];
  @Local loading: boolean = false;
  @Local searched: boolean = false;
  @Local message: string = '';
  /** 本页已加入行程的地点，按钮显示为 ✓ */
  @Local added: string[] = [];
  private seq: number = 0;

  /** 以当前位置为中心搜索；没有定位时以起点或最后一站为中心 */
  private center(): LatLngPoint | undefined {
    if (this.store.myLoc !== undefined) {
      return this.store.myLoc;
    }
    const n: number = this.store.trip.stops.length;
    const s: TripStop | undefined = n > 0 ? this.store.trip.stops[n - 1] : this.store.trip.start;
    return s !== undefined ? { latitude: s.lat, longitude: s.lng } : undefined;
  }

  private async doSearch(q: string): Promise<void> {
    const text: string = q.trim();
    if (text.length === 0) {
      return;
    }
    // 收起键盘，让结果列表完整露出
    this.getUIContext().getFocusController().clearFocus();
    const my: number = ++this.seq;
    this.loading = true;
    this.searched = true;
    try {
      const list: PlaceItem[] = await PlaceService.search(text, this.center());
      if (my !== this.seq) {
        return;
      }
      this.results = list;
      this.message = list.length === 0 ? '没有找到相关地点，换个关键词试试' : '';
    } catch (e) {
      hilog.error(0x0000, 'Search', 'search failed: %{public}s', JSON.stringify(e));
      if (my === this.seq) {
        this.results = [];
        this.message = '搜索失败，请检查网络';
      }
    }
    if (my === this.seq) {
      this.loading = false;
    }
  }

  private keyOf(p: PlaceItem): string {
    return `${p.name}@${p.lat.toFixed(5)},${p.lng.toFixed(5)}`;
  }

  private add(p: PlaceItem): void {
    if (this.store.trip.start === undefined) {
      this.store.setStart(p.name, p.lat, p.lng);
      this.toast(`已设为起点：${p.name}`);
    } else {
      this.store.addStop(p.name, p.lat, p.lng);
      this.store.fitRequest++;
      this.toast(`已加为终点 ${this.store.trip.stops.length}`);
    }
    this.added = [...this.added, this.keyOf(p)];
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1800 });
  }

  private distText(p: PlaceItem): string {
    const c: LatLngPoint | undefined = this.center();
    if (c === undefined) {
      return '';
    }
    return distanceText(map.calculateDistance(c, { latitude: p.lat, longitude: p.lng }));
  }

  build() {
    NavDestination() {
      Stack() {
        BlobBg()
        Column({ space: 12 }) {
          // 顶部玻璃搜索栏
          Row({ space: 8 }) {
            RoundButton({ icon: $r('sys.symbol.chevron_left'), btnSize: 42, onTap: () => this.pathStack.pop() })
            Search({ value: this.query, placeholder: '搜索景点、餐厅、车站' })
              .layoutWeight(1)
              .height(46)
              .defaultFocus(true)
              .searchButton('搜索')
              .backgroundColor('rgba(255,255,255,0)')
              .onChange((v: string) => {
                this.query = v;
              })
              .onSubmit((v: string) => this.doSearch(v))
              .id('searchInput')
          }
          .width('100%')
          .padding({ left: 4, right: 4, top: 4, bottom: 4 })
          .borderRadius(26)
          .systemMaterial(MaterialHelper.panel())
          .backgroundColor(MaterialHelper.fallbackBg(0.8))
          .backgroundBlurStyle(MaterialHelper.fallbackBlur())
          .border({ width: 1, color: 'rgba(255,255,255,0.9)' })
          .shadow({ radius: 18, color: 'rgba(30,45,90,0.12)', offsetY: 5 })

          // 分类
          Row() {
            ForEach(CATEGORIES, (c: Category) => {
              Column({ space: 6 }) {
                Stack() {
                  SymbolGlyph(c.icon).fontSize(22).fontColor([c.fg])
                }
                .width(50).height(50).borderRadius(17).backgroundColor(c.bg)
                Text(c.label).fontSize(12).fontWeight(FontWeight.Bold).fontColor(INK)
              }
              .layoutWeight(1)
              .onClick(() => {
                this.query = c.label;
                this.doSearch(c.label);
              })
              .id(`cat-${c.label}`)
            }, (c: Category) => c.label)
          }
          .width('100%')
          .padding({ top: 12, bottom: 12 })
          .borderRadius(22)
          .backgroundColor('rgba(255,255,255,0.72)')
          .border({ width: 1, color: 'rgba(255,255,255,0.9)' })

          if (this.loading) {
            LoadingProgress().width(36).height(36).color(BLUE).margin({ top: 30 })
          } else if (!this.searched) {
            EmptyHint({ icon: $r('sys.symbol.magnifyingglass'), title: '想去哪儿？', sub: '输入关键词，或点上面的分类',
              fg: BLUE, bg: BLUE_T })
          } else if (this.results.length === 0) {
            EmptyHint({ icon: $r('sys.symbol.magnifyingglass'), title: '没有结果', sub: this.message, fg: INK3,
              bg: '#EEF0F5' })
          } else {
            List({ space: 10 }) {
              ForEach(this.results, (p: PlaceItem, i: number) => {
                ListItem() {
                  this.resultRow(p)
                }
                .id(`result${i}`)
              }, (p: PlaceItem) => this.keyOf(p))
            }
            .layoutWeight(1)
            .contentEndOffset(bottomInset(this.avoid) + 20)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 14, right: 14, top: topInset(this.avoid) + 6 })
      }
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .hideTitleBar(true)
  }

  @Builder
  resultRow(p: PlaceItem) {
    Row({ space: 10 }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.mappin_and_rectangle')).fontSize(20).fontColor([BLUE])
      }
      .width(44).height(44).borderRadius(14).backgroundColor(BLUE_T)

      Column({ space: 5 }) {
        Text(p.name).fontSize(16).fontWeight(FontWeight.Bolder).fontColor(INK).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 6 }) {
          if (this.distText(p).length > 0) {
            Chip({ text: this.distText(p), icon: $r('sys.symbol.ruler'), fg: CYAN, bg: CYAN_T, chipHeight: 22,
              textSize: 11 })
          }
          Text(p.address).fontSize(12).fontColor(INK3).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        this.store.focus = { latitude: p.lat, longitude: p.lng };
        this.pathStack.pop();
      })

      if (this.added.includes(this.keyOf(p))) {
        Stack() {
          SymbolGlyph($r('sys.symbol.checkmark')).fontSize(18).fontColor([GREEN])
        }
        .width(40).height(40).borderRadius(20).backgroundColor(GREEN_T)
      } else {
        Stack() {
          SymbolGlyph($r('sys.symbol.plus')).fontSize(18).fontColor(['#FFFFFF'])
        }
        .width(40).height(40).borderRadius(20)
        .linearGradient({ angle: 135, colors: GRAD_MAIN })
        .onClick(() => this.add(p))
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(20)
    .backgroundColor('rgba(255,255,255,0.82)')
    .border({ width: 1, color: 'rgba(255,255,255,0.9)' })
  }
}
