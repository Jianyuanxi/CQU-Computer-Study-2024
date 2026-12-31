/**
 * 入口页：Navigation 容器 + 首页（当前城市天气详情）。
 * 首页左右滑动切换城市；左上角进入城市总览，右上角添加城市。
 * 全屏天空背景随当前城市天气变化，并延伸到状态栏和导航条下面。
 */
import { window } from '@kit.ArkUI';
import { bottomInset, topInset } from '../common/SafeArea';
import { themeOf } from '../common/WeatherCode';
import { TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { CityWeather } from '../model/WeatherModels';
import { WeatherStore } from '../service/WeatherStore';
import { SkyBackground } from '../components/SkyBackground';
import { GlassIconButton } from '../components/GlassCard';
import { CityWeatherView } from '../components/CityWeatherView';
import { CityListPage } from './CityListPage';
import { SearchPage } from './SearchPage';

/** 顶栏高度（不含状态栏） */
const BAR_H: number = 56;

@Entry
@ComponentV2
struct Index {
  @Provider('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local store: WeatherStore = WeatherStore.get();
  private swiperCtl: SwiperController = new SwiperController();

  @Builder
  pageMap(name: string, param: Object) {
    if (name === 'cities') {
      CityListPage()
    } else if (name === 'search') {
      SearchPage()
    }
  }

  private current(): CityWeather | undefined {
    return this.store.list.length > 0 ? this.store.list[Math.min(this.store.currentIndex, this.store.list.length - 1)]
      : undefined;
  }

  /** 顶栏：城市列表按钮、页面圆点、添加按钮 */
  @Builder
  topBar() {
    Row() {
      GlassIconButton({ icon: $r('app.media.ic_list'), onTap: () => {
        this.pathStack.pushPathByName('cities', null);
      } })
      Blank()
      Row({ space: 6 }) {
        ForEach(this.store.list, (cw: CityWeather, i: number) => {
          if (cw.city.located) {
            Image($r('app.media.ic_nav'))
              .width(10)
              .height(10)
              .opacity(i === this.store.currentIndex ? 1 : 0.45)
          } else {
            Circle({ width: 6, height: 6 })
              .fill(TEXT_MAIN)
              .fillOpacity(i === this.store.currentIndex ? 1 : 0.4)
          }
        }, (cw: CityWeather) => `${cw.city.id}`)
      }
      Blank()
      GlassIconButton({ icon: $r('app.media.ic_plus'), onTap: () => {
        this.pathStack.pushPathByName('search', null);
      } })
    }
    .width('100%')
    .height(BAR_H)
    .padding({ left: 16, right: 16 })
    .margin({ top: topInset(this.avoid) })
  }

  build() {
    Navigation(this.pathStack) {
      Stack({ alignContent: Alignment.Top }) {
        SkyBackground({ theme: themeOf(this.current()), cw: this.current() })
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

        if (this.store.ready && this.store.list.length > 0) {
          // 内容区从顶栏下方开始，滚动时上沿渐隐，不和状态栏文字叠在一起
          Column() {
            Swiper(this.swiperCtl) {
              ForEach(this.store.list, (cw: CityWeather) => {
                CityWeatherView({
                  cw: cw,
                  topPad: 0,
                  bottomPad: bottomInset(this.avoid)
                })
              }, (cw: CityWeather) => `${cw.city.id}`)
            }
            .index(this.store.currentIndex)
            .indicator(false)
            .loop(false)
            .cachedCount(1)
            .effectMode(EdgeEffect.Spring)
            .width('100%')
            .layoutWeight(1)
            .onChange((i: number) => {
              this.store.currentIndex = i;
            })
          }
          .width('100%')
          .height('100%')
          .padding({ top: topInset(this.avoid) + BAR_H })
        } else if (this.store.ready) {
          // 城市全部删光时的空状态
          Column({ space: 12 }) {
            Text('还没有城市').fontSize(22).fontColor(TEXT_MAIN)
            Text('点右上角 + 添加一个城市').fontSize(14).fontColor(TEXT_SUB)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          Column() {
            LoadingProgress().width(40).height(40).color(TEXT_MAIN)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        }

        this.topBar()
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .navDestination(this.pageMap)
  }
}
