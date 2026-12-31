/**
 * 添加城市：中文搜索（Open-Meteo 地理编码，输入停顿 400ms 后请求）、定位当前城市、热门城市一键添加。
 * 已添加的城市标出「已添加」，点它直接回到首页对应页。
 */
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { promptAction, window } from '@kit.ArkUI';
import { bottomInset, topInset } from '../common/SafeArea';
import { TEXT_DIM, TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { GeoResult } from '../model/WeatherModels';
import { WeatherApi } from '../service/WeatherApi';
import { WeatherStore } from '../service/WeatherStore';
import { LocatedPlace, LocationService } from '../service/LocationService';
import { SkyBackground } from '../components/SkyBackground';
import { PageHeader } from '../components/PageHeader';

/** 热门城市：名称、省份、纬度、经度 */
const HOT_CITIES: string[][] = [
  ['北京', '北京', '39.9075', '116.39723'], ['上海', '上海', '31.22222', '121.45806'],
  ['广州', '广东', '23.11667', '113.25'], ['深圳', '广东', '22.54554', '114.0683'],
  ['杭州', '浙江', '30.29365', '120.16142'], ['成都', '四川', '30.66667', '104.06667'],
  ['武汉', '湖北', '30.58333', '114.26667'], ['西安', '陕西', '34.25833', '108.92861'],
  ['南京', '江苏', '32.06167', '118.77778'], ['重庆', '重庆', '29.56278', '106.55278'],
  ['哈尔滨', '黑龙江', '45.75', '126.65'], ['三亚', '海南', '18.24306', '109.505'],
  ['拉萨', '西藏', '29.65', '91.1'], ['乌鲁木齐', '新疆', '43.80096', '87.60046'],
  ['香港', '香港', '22.27832', '114.17469'], ['东京', '日本', '35.6895', '139.69171']
];

@ComponentV2
export struct SearchPage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local store: WeatherStore = WeatherStore.get();
  @Local keyword: string = '';
  @Local results: GeoResult[] = [];
  @Local searching: boolean = false;
  @Local tip: string = '';
  @Local locating: boolean = false;
  private timer: number = -1;
  /** 递增序号，丢弃过期的搜索响应 */
  private seq: number = 0;

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
    }
  }

  /** 输入防抖：停顿 400ms 再请求 */
  private onInput(v: string): void {
    this.keyword = v;
    if (this.timer >= 0) {
      clearTimeout(this.timer);
    }
    if (v.trim().length === 0) {
      this.results = [];
      this.tip = '';
      return;
    }
    this.timer = setTimeout(() => {
      this.doSearch(v.trim());
    }, 400);
  }

  private async doSearch(k: string): Promise<void> {
    const my: number = ++this.seq;
    this.searching = true;
    this.tip = '';
    try {
      const list: GeoResult[] = await WeatherApi.searchCity(k);
      if (my !== this.seq) {
        return;
      }
      this.results = list;
      this.tip = list.length === 0 ? `没有找到「${k}」，试试换个写法` : '';
    } catch (e) {
      if (my === this.seq) {
        this.results = [];
        this.tip = '网络不可用，请稍后再试';
      }
    } finally {
      if (my === this.seq) {
        this.searching = false;
      }
    }
  }

  /** 添加（或跳到已添加的）城市并回到首页 */
  private async pick(g: GeoResult): Promise<void> {
    const idx: number = await this.store.addCity(g);
    this.store.currentIndex = idx;
    this.pathStack.clear();
  }

  private async locate(): Promise<void> {
    if (this.locating) {
      return;
    }
    this.locating = true;
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const p: LocatedPlace = await LocationService.locate(ctx);
      await this.store.setLocatedCity(p.name, p.admin, p.latitude, p.longitude);
      this.store.currentIndex = 0;
      promptAction.openToast({ message: `已定位到 ${p.name}` });
      this.pathStack.clear();
    } catch (e) {
      const msg: string = e instanceof Error ? e.message : '定位失败';
      hilog.warn(0x0000, 'SearchPage', 'locate failed: %{public}s', msg);
      promptAction.openToast({ message: msg });
    } finally {
      this.locating = false;
    }
  }

  private hotGeo(h: string[]): GeoResult {
    const g: GeoResult = new GeoResult();
    g.name = h[0];
    g.admin = h[1];
    g.country = h[1] === '日本' ? '日本' : '中国';
    g.latitude = Number(h[2]);
    g.longitude = Number(h[3]);
    return g;
  }

  /** 一行搜索结果 */
  @Builder
  resultRow(g: GeoResult) {
    Row({ space: 10 }) {
      Image($r('app.media.ic_loc')).width(18).height(18).opacity(0.7)
      Column({ space: 2 }) {
        Text(g.name).fontSize(16).fontColor(TEXT_MAIN)
        Text([g.admin2, g.admin, g.country].filter((s: string): boolean => s.length > 0 && s !== g.name).join(' · '))
          .fontSize(12)
          .fontColor(TEXT_SUB)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.store.contains(g.name, g.latitude, g.longitude)) {
        Text('已添加').fontSize(12).fontColor(TEXT_DIM)
      } else {
        Image($r('app.media.ic_plus')).width(20).height(20)
      }
    }
    .width('100%')
    .height(60)
    .padding({ left: 14, right: 14 })
    .onClick(() => {
      this.pick(g);
    })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        SkyBackground({ theme: 'nightCloudy', animated: false })
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

        Column() {
          PageHeader({ title: '添加城市', onBack: () => {
            this.pathStack.pop();
          } })
          Search({ value: this.keyword, placeholder: '输入城市名，如 苏州、大理' })
            .height(44)
            .placeholderColor(TEXT_DIM)
            .fontColor(TEXT_MAIN)
            .textFont({ size: 15 })
            .backgroundColor('rgba(255,255,255,0.12)')
            .searchIcon({ src: $r('app.media.ic_search'), size: 18 })
            .defaultFocus(true)
            .onChange((v: string) => {
              this.onInput(v);
            })
            .onSubmit((v: string) => {
              if (v.trim().length > 0) {
                this.doSearch(v.trim());
              }
            })

          if (this.keyword.trim().length > 0) {
            // 搜索结果
            if (this.searching) {
              Row({ space: 8 }) {
                LoadingProgress().width(22).height(22).color(TEXT_MAIN)
                Text('搜索中…').fontSize(14).fontColor(TEXT_SUB)
              }
              .margin({ top: 20 })
            } else if (this.tip.length > 0) {
              Text(this.tip).fontSize(14).fontColor(TEXT_SUB).margin({ top: 20 })
            }
            List() {
              ForEach(this.results, (g: GeoResult) => {
                ListItem() {
                  this.resultRow(g)
                }
              }, (g: GeoResult) => `${g.name}_${g.latitude}_${g.longitude}`)
            }
            .divider({ strokeWidth: 1, color: 'rgba(255,255,255,0.10)', startMargin: 42 })
            .layoutWeight(1)
            .margin({ top: 12 })
            .borderRadius(18)
            .backgroundColor(this.results.length > 0 ? 'rgba(255,255,255,0.08)' : 'rgba(0,0,0,0)')
            .contentEndOffset(bottomInset(this.avoid))
          } else {
            // 定位 + 热门城市
            Row({ space: 10 }) {
              if (this.locating) {
                LoadingProgress().width(20).height(20).color(TEXT_MAIN)
              } else {
                Image($r('app.media.ic_nav')).width(20).height(20)
              }
              Column({ space: 2 }) {
                Text(this.locating ? '正在定位…' : '定位当前城市').fontSize(16).fontColor(TEXT_MAIN)
                Text('使用系统定位服务，添加为「我的位置」').fontSize(12).fontColor(TEXT_SUB)
              }
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .height(64)
            .padding({ left: 14 })
            .margin({ top: 16 })
            .borderRadius(18)
            .backgroundColor('rgba(255,255,255,0.12)')
            .onClick(() => {
              this.locate();
            })

            Text('热门城市').fontSize(13).fontColor(TEXT_DIM).margin({ top: 22, bottom: 10 }).alignSelf(ItemAlign.Start)
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(HOT_CITIES, (h: string[]) => {
                Text(h[0])
                  .fontSize(14)
                  .fontColor(this.store.contains(h[0], Number(h[2]), Number(h[3])) ? TEXT_DIM : TEXT_MAIN)
                  .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                  .margin({ right: 10, bottom: 10 })
                  .borderRadius(18)
                  .backgroundColor('rgba(255,255,255,0.12)')
                  .border({ width: 1, color: 'rgba(255,255,255,0.16)' })
                  .onClick(() => {
                    this.pick(this.hotGeo(h));
                  })
              }, (h: string[]) => h[0])
            }
            .width('100%')
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: topInset(this.avoid) })
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
  }
}
