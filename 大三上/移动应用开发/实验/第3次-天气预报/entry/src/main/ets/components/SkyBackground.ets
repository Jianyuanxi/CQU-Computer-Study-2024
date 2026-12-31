/**
 * 全屏天空背景。
 * animated = true：XComponent + 原生 OpenGL ES 渲染（libsky.so），体积云、日月星、雨雪雾、闪电，
 *   按当前城市的天气代码、日出日落和风速设置场景，按设备当前时间区分早晨、白天、黄昏、夜晚。
 * animated = false：只画静态渐变（城市列表、搜索页用）。
 * 底层始终有一层渐变，原生画面出第一帧之前不会露白。
 * 使用方需给它加 expandSafeArea，让背景延伸到状态栏和导航条下面。
 */
import sky from 'libsky.so';
import { SkyTheme, skyKind } from '../common/WeatherCode';
import { skyStops } from '../common/Theme';
import { CityWeather } from '../model/WeatherModels';

const ALL_THEMES: SkyTheme[] = ['sunny', 'cloudy', 'fog', 'rain', 'snow', 'storm', 'night', 'nightCloudy'];
const SKY_ID: string = 'sky_main';
/** 调试用：true 时每 8 秒轮播下列场景（截图、录演示视频用），正式版为 false */
const DEBUG_CYCLE: boolean = false;
/** [天气, 时刻] */
const DEBUG_SCENES: number[][] = [[0, 9.5], [1, 14], [2, 12], [3, 12], [4, 15], [5, 11], [6, 10], [0, 7.2], [1, 17.2], [3, 21]];

/** "2026-11-21T06:52" → 6.87（小时）；解析失败返回默认值 */
function isoHour(s: string, def: number): number {
  const m: RegExpMatchArray | null = s.match(/T(\d{1,2}):(\d{2})/);
  if (m === null) {
    return def;
  }
  return Number(m[1]) + Number(m[2]) / 60;
}

@ComponentV2
export struct SkyBackground {
  @Param theme: SkyTheme = 'cloudy';
  /** 是否用原生动态天空 */
  @Param animated: boolean = true;
  /** 当前城市天气（动态天空用） */
  @Param cw: CityWeather | undefined = undefined;

  private timer: number = -1;

  aboutToAppear(): void {
    if (this.animated && DEBUG_CYCLE) {
      // 临时：轮播各天气和时段截图验收
      let i: number = 0;
      this.timer = setInterval(() => {
        const c: number[] = DEBUG_SCENES[i % DEBUG_SCENES.length];
        sky.setScene(SKY_ID, c[0], c[1], 6.88, 17.38, 12);
        i++;
      }, 8000);
      return;
    }
    if (this.animated) {
      this.pushScene();
      // 每分钟按当前时间刷新一次太阳位置和晨昏色
      this.timer = setInterval(() => this.pushScene(), 60000);
    }
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  @Monitor('cw', 'cw.data')
  onWeatherChange(): void {
    if (this.animated) {
      this.pushScene();
    }
  }

  /** 把天气、时刻、日出日落、风速交给原生渲染线程 */
  private pushScene(): void {
    const now: Date = new Date();
    const hour: number = now.getHours() + now.getMinutes() / 60;
    let kind: number = 1;
    let sunrise: number = 6.5;
    let sunset: number = 18;
    let wind: number = 10;
    const d = this.cw?.data;
    if (d !== undefined) {
      kind = skyKind(d.current.code);
      wind = d.current.windSpeed;
      if (d.days.length > 0) {
        sunrise = isoHour(d.days[0].sunrise, sunrise);
        sunset = isoHour(d.days[0].sunset, sunset);
      }
    }
    sky.setScene(SKY_ID, kind, hour, sunrise, sunset, wind);
  }

  build() {
    Stack() {
      // 每个主题一层渐变，只有当前主题不透明，切换时淡入淡出
      ForEach(ALL_THEMES, (th: SkyTheme) => {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({ angle: 180, colors: skyStops(th) })
          .opacity(th === this.theme ? 1 : 0)
          .animation({ duration: 900, curve: Curve.EaseOut })
      }, (th: SkyTheme) => th)
      if (this.animated) {
        XComponent({ id: SKY_ID, type: XComponentType.SURFACE, libraryname: 'sky' })
          .width('100%')
          .height('100%')
          .onLoad(() => this.pushScene())
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }
}
