/**
 * 单个城市的天气详情（首页 Swiper 的一页）。
 * 最重要的信息放最上面：城市、温度、天气、高低温、一句话结论（要不要带伞），细节往下排。
 * 下拉刷新调用 WeatherStore.refreshOne。
 */
import { LengthMetrics } from '@kit.ArkUI';
import { CityWeather, WeatherData } from '../model/WeatherModels';
import { aqiText, codeText } from '../common/WeatherCode';
import { headline, hhmm, needUmbrella, rainSoon } from '../common/Advice';
import { TEXT_DIM, TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { WeatherStore } from '../service/WeatherStore';
import { AirCard, DailyCard, HourlyCard, LifeCard, MetricsGrid, PrecipCard } from './WeatherSections';

@ComponentV2
export struct CityWeatherView {
  @Param cw: CityWeather | undefined = undefined;
  /** 顶部留白（状态栏 + 顶栏高度） */
  @Param topPad: number = 100;
  @Param bottomPad: number = 20;
  @Local refreshing: boolean = false;

  /** 首屏摘要：城市、大温度、天气、高低温、一句话结论 */
  @Builder
  hero(d: WeatherData) {
    Column({ space: 4 }) {
      Row({ space: 4 }) {
        if (this.cw?.city.located) {
          Image($r('app.media.ic_nav')).width(16).height(16)
        }
        Text(this.cw?.city.name ?? '').fontSize(30).fontColor(TEXT_MAIN).fontWeight(FontWeight.Medium)
      }

      Text(`${d.current.temp}°`)
        .fontSize(96)
        .fontWeight(FontWeight.Lighter)
        .fontColor(TEXT_MAIN)
        .margin({ left: 24 })
        .textShadow({ radius: 20, color: 'rgba(0,0,0,0.18)' })
      Text(codeText(d.current.code)).fontSize(20).fontColor(TEXT_MAIN)
      Text(d.days.length > 0 ? `最高 ${d.days[0].tMax}°  最低 ${d.days[0].tMin}°  体感 ${d.current.feelsLike}°` : '')
        .fontSize(15)
        .fontColor(TEXT_SUB)

      // 一句话结论：先回答要不要带伞
      Row({ space: 8 }) {
        Image(needUmbrella(d) ? $r('app.media.ic_umbrella') : $r('app.media.ic_check'))
          .width(18)
          .height(18)
        Text(headline(d)).fontSize(14).fontColor(TEXT_MAIN).layoutWeight(1).lineHeight(20)
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .borderRadius(16)
      .backgroundColor('rgba(0,0,0,0.16)')
      .margin({ top: 14 })

      Row({ space: 10 }) {
        if (d.air.aqi >= 0) {
          Text(`空气 ${aqiText(d.air.aqi)} ${d.air.aqi}`)
            .fontSize(12)
            .fontColor(TEXT_MAIN)
            .padding({ left: 10, right: 10, top: 3, bottom: 3 })
            .borderRadius(10)
            .backgroundColor('rgba(255,255,255,0.16)')
        }
        Text(this.cw?.loading ? '正在更新…' : `${hhmm(d.updatedAt)} 更新`).fontSize(12).fontColor(TEXT_DIM)
      }
      .margin({ top: 8 })

      if ((this.cw?.error ?? '').length > 0) {
        Text(this.cw?.error ?? '').fontSize(12).fontColor('#FFD9A0').margin({ top: 4 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 12, bottom: 20 })
  }

  build() {
    Refresh({ refreshing: $$this.refreshing }) {
      Scroll() {
        Column({ space: 12 }) {
          if (this.cw !== undefined && this.cw.data !== undefined) {
            this.hero(this.cw.data)
            if (rainSoon(this.cw.data)) {
              PrecipCard({ data: this.cw.data })
            }
            HourlyCard({ data: this.cw.data })
            DailyCard({ data: this.cw.data })
            AirCard({ data: this.cw.data })
            MetricsGrid({ data: this.cw.data })
            LifeCard({ data: this.cw.data })
            Text('数据来源：Open-Meteo').fontSize(11).fontColor(TEXT_DIM).margin({ top: 4, bottom: 8 })
          } else {
            // 首次加载还没有缓存
            Column({ space: 12 }) {
              Text(this.cw?.city.name ?? '').fontSize(30).fontColor(TEXT_MAIN)
              if ((this.cw?.error ?? '').length > 0) {
                Text('网络不可用，下拉重试').fontSize(15).fontColor(TEXT_SUB)
              } else {
                LoadingProgress().width(40).height(40).color(TEXT_MAIN)
                Text('正在获取天气…').fontSize(15).fontColor(TEXT_SUB)
              }
            }
            .width('100%')
            .padding({ top: 120 })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: this.topPad, bottom: this.bottomPad + 16 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(28) })
    }
    .onRefreshing(() => {
      if (this.cw === undefined) {
        this.refreshing = false;
        return;
      }
      WeatherStore.get().refreshOne(this.cw).finally(() => {
        this.refreshing = false;
      });
    })
  }
}
