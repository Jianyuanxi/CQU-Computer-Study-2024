/**
 * 详情页的各个信息模块：24 小时、7 天、分钟级降水、空气质量、指标网格、生活建议。
 * 每个模块都是 @ComponentV2，天气数据整体替换时自动刷新。
 */
import { DayItem, HourItem, WeatherData } from '../model/WeatherModels';
import { aqiText, codeIcon, uvText, windDirText, windLevel } from '../common/WeatherCode';
import { ACCENT_BLUE, LINE, SUN_YELLOW, TEXT_DIM, TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { LifeTip, lifeTips } from '../common/Advice';
import { GlassCard } from './GlassCard';

const HOUR_W: number = 56;

/* ===================== 24 小时预报 ===================== */
@ComponentV2
export struct HourlyCard {
  @Param data: WeatherData = new WeatherData();

  /** 温度折线的点：x 为每格中心，y 按温度映射到 0~24 */
  private points(): Array<number[]> {
    const hs: HourItem[] = this.data.hours;
    if (hs.length === 0) {
      return [];
    }
    let lo: number = hs[0].temp;
    let hi: number = hs[0].temp;
    hs.forEach((x: HourItem) => {
      lo = Math.min(lo, x.temp);
      hi = Math.max(hi, x.temp);
    });
    const span: number = hi - lo === 0 ? 1 : hi - lo;
    return hs.map((x: HourItem, i: number): number[] => [i * HOUR_W + HOUR_W / 2, 4 + (1 - (x.temp - lo) / span) * 24]);
  }

  build() {
    GlassCard({ title: '24 小时预报', icon: $r('app.media.ic_clock') }) {
      Scroll() {
        Column() {
          Row() {
            ForEach(this.data.hours, (x: HourItem, i: number) => {
              Column({ space: 6 }) {
                Text(x.label).fontSize(12).fontColor(i === 0 ? TEXT_MAIN : TEXT_SUB)
                Image(codeIcon(x.code, x.isDay)).width(24).height(24)
                Text(x.pop >= 20 ? `${x.pop}%` : ' ').fontSize(10).fontColor(ACCENT_BLUE).height(12)
              }
              .width(HOUR_W)
            }, (x: HourItem, i: number) => `${i}_${x.label}_${x.code}`)
          }

          // 温度折线 + 圆点
          Stack({ alignContent: Alignment.TopStart }) {
            Polyline({ width: this.data.hours.length * HOUR_W, height: 32 })
              .points(this.points())
              .fillOpacity(0)
              .stroke('rgba(255,255,255,0.75)')
              .strokeWidth(2)
              .strokeLineJoin(LineJoinStyle.Round)
              .strokeLineCap(LineCapStyle.Round)
            ForEach(this.points(), (p: number[], i: number) => {
              Circle({ width: 6, height: 6 })
                .fill(i === 0 ? SUN_YELLOW : TEXT_MAIN)
                .position({ x: p[0] - 3, y: p[1] - 3 })
            }, (p: number[], i: number) => `${i}_${p[1]}`)
          }
          .width(this.data.hours.length * HOUR_W)
          .height(34)
          .margin({ top: 6 })

          Row() {
            ForEach(this.data.hours, (x: HourItem) => {
              Text(`${x.temp}°`)
                .fontSize(14)
                .fontColor(TEXT_MAIN)
                .width(HOUR_W)
                .textAlign(TextAlign.Center)
            }, (x: HourItem, i: number) => `${i}_${x.temp}`)
          }
          .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
    }
  }
}

/* ===================== 7 天预报 ===================== */
@ComponentV2
export struct DailyCard {
  @Param data: WeatherData = new WeatherData();

  private globalMin(): number {
    return this.data.days.reduce((m: number, d: DayItem): number => Math.min(m, d.tMin), 99);
  }

  private globalMax(): number {
    return this.data.days.reduce((m: number, d: DayItem): number => Math.max(m, d.tMax), -99);
  }

  build() {
    GlassCard({ title: '7 天预报', icon: $r('app.media.ic_cal') }) {
      Column() {
        ForEach(this.data.days, (d: DayItem, i: number) => {
          DayRow({
            day: d,
            gMin: this.globalMin(),
            gMax: this.globalMax(),
            nowTemp: i === 0 ? this.data.current.temp : undefined,
            showLine: i > 0
          })
        }, (d: DayItem) => `${d.date}_${d.tMin}_${d.tMax}_${d.code}`)
      }
    }
  }
}

/** 一天：星期、图标、最低温、温度区间条、最高温 */
@ComponentV2
struct DayRow {
  @Param day: DayItem = new DayItem();
  @Param gMin: number = 0;
  @Param gMax: number = 1;
  @Param nowTemp: number | undefined = undefined;
  @Param showLine: boolean = false;

  private ratio(v: number): number {
    const span: number = this.gMax - this.gMin === 0 ? 1 : this.gMax - this.gMin;
    return Math.min(1, Math.max(0, (v - this.gMin) / span));
  }

  build() {
    Column() {
      if (this.showLine) {
        Divider().color(LINE).strokeWidth(1)
      }
      Row({ space: 8 }) {
        Text(this.day.label).fontSize(15).fontColor(TEXT_MAIN).width(40)
        Column() {
          Image(codeIcon(this.day.code, true)).width(24).height(24)
          if (this.day.pop >= 30) {
            Text(`${this.day.pop}%`).fontSize(10).fontColor(ACCENT_BLUE)
          }
        }
        .width(32)
        Text(`${this.day.tMin}°`).fontSize(15).fontColor(TEXT_DIM).width(34).textAlign(TextAlign.End)
        // 温度区间条：灰色底条 + 彩色区间，今天额外标出当前温度
        Stack({ alignContent: Alignment.Start }) {
          Row().width('100%').height(5).borderRadius(3).backgroundColor('rgba(0,0,0,0.2)')
          Row()
            .width(`${(this.ratio(this.day.tMax) - this.ratio(this.day.tMin)) * 100}%`)
            .height(5)
            .borderRadius(3)
            .linearGradient({ angle: 90, colors: [['#7CC8F0', 0], ['#F5D36B', 0.6], ['#F59A5B', 1]] })
            .position({ x: `${this.ratio(this.day.tMin) * 100}%` })
          if (this.nowTemp !== undefined) {
            Circle({ width: 9, height: 9 })
              .fill(TEXT_MAIN)
              .stroke('rgba(0,0,0,0.25)')
              .strokeWidth(2)
              .position({ x: `${this.ratio(this.nowTemp) * 100}%` })
              .translate({ x: -4.5 })
          }
        }
        .layoutWeight(1)
        .height(10)
        Text(`${this.day.tMax}°`).fontSize(15).fontColor(TEXT_MAIN).width(34).textAlign(TextAlign.End)
      }
      .width('100%')
      .height(46)
    }
  }
}

/* ===================== 分钟级降水 ===================== */
@ComponentV2
export struct PrecipCard {
  @Param data: WeatherData = new WeatherData();

  private maxV(): number {
    return Math.max(1, ...this.data.minutely);
  }

  build() {
    GlassCard({ title: '未来两小时降水', icon: $r('app.media.ic_drop') }) {
      Row({ space: 6 }) {
        ForEach(this.data.minutely, (v: number, i: number) => {
          Column()
            .layoutWeight(1)
            .height(`${Math.max(6, v / this.maxV() * 100)}%`)
            .borderRadius({ topLeft: 4, topRight: 4, bottomLeft: 2, bottomRight: 2 })
            .linearGradient({ angle: 180, colors: [['#BFE0FF', 0], ['#6FB0F0', 1]] })
        }, (v: number, i: number) => `${i}_${v}`)
      }
      .width('100%')
      .height(56)
      .alignItems(VerticalAlign.Bottom)
      Row() {
        Text('现在').fontSize(11).fontColor(TEXT_DIM)
        Blank()
        Text('1 小时后').fontSize(11).fontColor(TEXT_DIM)
        Blank()
        Text('2 小时后').fontSize(11).fontColor(TEXT_DIM)
      }
      .width('100%')
      .margin({ top: 6 })
    }
  }
}

/* ===================== 空气质量 ===================== */
@ComponentV2
export struct AirCard {
  @Param data: WeatherData = new WeatherData();

  @Builder
  pollutant(name: string, v: number) {
    Column({ space: 2 }) {
      Text(name).fontSize(12).fontColor(TEXT_DIM)
      Text(`${v}`).fontSize(15).fontColor(TEXT_MAIN).fontWeight(FontWeight.Medium)
    }
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    GlassCard({ title: '空气质量', icon: $r('app.media.ic_leaf') }) {
      Row({ space: 8 }) {
        Text(this.data.air.aqi >= 0 ? `${this.data.air.aqi}` : '--').fontSize(30).fontColor(TEXT_MAIN)
        Text(aqiText(this.data.air.aqi)).fontSize(16).fontColor(TEXT_MAIN)
      }
      .alignItems(VerticalAlign.Bottom)
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(6)
          .borderRadius(3)
          .linearGradient({
            angle: 90,
            colors: [['#5FD38A', 0], ['#F2D64B', 0.2], ['#F59A45', 0.4], ['#EC5A5A', 0.6], ['#A65AD6', 0.8], ['#7A2E3E', 1]]
          })
        Circle({ width: 12, height: 12 })
          .fill(TEXT_MAIN)
          .position({ x: `${Math.min(1, Math.max(0, this.data.air.aqi) / 300) * 100}%` })
          .translate({ x: -6 })
      }
      .width('100%')
      .height(12)
      .margin({ top: 10, bottom: 10 })
      Row() {
        this.pollutant('PM2.5', this.data.air.pm25)
        Blank()
        this.pollutant('PM10', this.data.air.pm10)
        Blank()
        this.pollutant('O₃', this.data.air.o3)
        Blank()
        this.pollutant('NO₂', this.data.air.no2)
      }
      .width('100%')
    }
  }
}

/* ===================== 指标网格 ===================== */
@ComponentV2
export struct MetricsGrid {
  @Param data: WeatherData = new WeatherData();

  /** 日出日落弧线上太阳的位置 0~1 */
  private sunRatio(): number {
    if (this.data.days.length === 0) {
      return 0;
    }
    const toMin = (s: string): number => Number(s.substring(0, 2)) * 60 + Number(s.substring(3, 5));
    const now: Date = new Date();
    const cur: number = now.getHours() * 60 + now.getMinutes();
    const rise: number = toMin(this.data.days[0].sunrise);
    const set: number = toMin(this.data.days[0].sunset);
    return Math.min(1, Math.max(0, (cur - rise) / Math.max(1, set - rise)));
  }

  @Builder
  tile(icon: Resource, title: string, value: string, unit: string, note: string) {
    GlassCard({ title: title, icon: icon, fillHeight: true }) {
      Row() {
        Text(value).fontSize(30).fontColor(TEXT_MAIN)
        Text(unit).fontSize(15).fontColor(TEXT_MAIN).margin({ left: 2, bottom: 4 })
      }
      .alignItems(VerticalAlign.Bottom)
      Blank()
      Text(note).fontSize(12).fontColor(TEXT_SUB).lineHeight(18)
    }
  }

  build() {
    Grid() {
      GridItem() {
        this.tile($r('app.media.ic_thermo'), '体感温度', `${this.data.current.feelsLike}°`, '',
          this.data.current.feelsLike < this.data.current.temp - 1 ? '有风偏冷，体感比实际低'
            : this.data.current.feelsLike > this.data.current.temp + 1 ? '湿度大，体感偏闷热' : '与实际温度接近')
      }

      GridItem() {
        this.tile($r('app.media.ic_drop'), '湿度', `${this.data.current.humidity}`, '%',
          `露点 ${Math.round(this.data.current.temp - (100 - this.data.current.humidity) / 5)}°`)
      }

      GridItem() {
        GlassCard({ title: '风', icon: $r('app.media.ic_wind'), fillHeight: true }) {
          // 罗盘：箭头指向风的去向
          Stack() {
            Circle({ width: 64, height: 64 })
              .fillOpacity(0)
              .stroke('rgba(255,255,255,0.3)')
              .strokeWidth(1.5)
              .strokeDashArray([2, 4])
            Text('北').fontSize(9).fontColor(TEXT_DIM).position({ x: 28, y: -2 })
            Polygon({ width: 16, height: 52 })
              .points([[8, 0], [14, 26], [8, 52], [2, 26]])
              .fill('rgba(255,255,255,0.9)')
              .rotate({ angle: this.data.current.windDir + 180 })
          }
          .width(64)
          .height(64)
          .alignSelf(ItemAlign.Center)
          Blank()
          Text(`${windDirText(this.data.current.windDir)} ${windLevel(this.data.current.windSpeed)} 级 · ${this.data.current.windSpeed} km/h`)
            .fontSize(12)
            .fontColor(TEXT_SUB)
        }
      }

      GridItem() {
        GlassCard({ title: '紫外线', icon: $r('app.media.ic_uv'), fillHeight: true }) {
          Text(`${this.data.current.uv}`).fontSize(30).fontColor(TEXT_MAIN)
          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width('100%')
              .height(5)
              .borderRadius(3)
              .linearGradient({
                angle: 90,
                colors: [['#5FD38A', 0], ['#F2D64B', 0.3], ['#F59A45', 0.55], ['#EC5A5A', 0.75], ['#A65AD6', 1]]
              })
            Circle({ width: 9, height: 9 })
              .fill(TEXT_MAIN)
              .position({ x: `${Math.min(1, this.data.current.uv / 11) * 100}%` })
              .translate({ x: -4.5 })
          }
          .width('100%')
          .height(10)
          .margin({ top: 8 })
          Blank()
          Text(`${uvText(this.data.current.uv)} · 今日最高 ${this.data.days.length > 0 ? this.data.days[0].uvMax : 0}`)
            .fontSize(12)
            .fontColor(TEXT_SUB)
        }
      }

      GridItem() {
        GlassCard({ title: '日出日落', icon: $r('app.media.ic_sunrise'), fillHeight: true }) {
          SunArc({ ratio: this.sunRatio() })
          Blank()
          Row() {
            Text(this.data.days.length > 0 ? `日出 ${this.data.days[0].sunrise}` : '').fontSize(12).fontColor(TEXT_SUB)
            Blank()
            Text(this.data.days.length > 0 ? `日落 ${this.data.days[0].sunset}` : '').fontSize(12).fontColor(TEXT_SUB)
          }
          .width('100%')
        }
      }

      GridItem() {
        this.tile($r('app.media.ic_gauge'), '气压', `${this.data.current.pressure}`, 'hPa',
          this.data.current.pressure >= 1015 ? '偏高，天气较稳定' : '偏低，容易有降水')
      }

      GridItem() {
        this.tile($r('app.media.ic_eye'), '能见度', `${this.data.current.visibility}`, 'km',
          this.data.current.visibility >= 10 ? '视野清晰' : this.data.current.visibility >= 3 ? '能见度一般' : '能见度差，注意出行')
      }

      GridItem() {
        this.tile($r('app.media.ic_rain'), '降水量', `${this.data.days.length > 0 ? this.data.days[0].precipSum : 0}`, 'mm',
          this.data.days.length > 1 && this.data.days[1].pop >= 50 ? '今日累计 · 明天仍有降水' : '今日累计 · 明天无明显降水')
      }
    }
    .columnsTemplate('1fr 1fr')
    .rowsTemplate('1fr 1fr 1fr 1fr')
    .columnsGap(12)
    .rowsGap(12)
    .width('100%')
    .height(4 * 158 + 3 * 12)
  }
}

/** 日出日落半圆弧：已走过的部分高亮，太阳标出当前位置 */
@ComponentV2
struct SunArc {
  @Param ratio: number = 0;

  build() {
    // 用 Polyline 采样画弧（Shape 的 points 单位是 vp，Path 的 commands 单位是 px，会画得过小）
    Stack({ alignContent: Alignment.TopStart }) {
      Polyline({ width: 120, height: 62 })
        .points(this.arc(1))
        .fillOpacity(0)
        .stroke('rgba(255,255,255,0.35)')
        .strokeWidth(1.5)
        .strokeDashArray([3, 4])
      Polyline({ width: 120, height: 62 })
        .points(this.arc(this.ratio))
        .fillOpacity(0)
        .stroke(SUN_YELLOW)
        .strokeWidth(2)
        .strokeLineCap(LineCapStyle.Round)
      Circle({ width: 10, height: 10 })
        .fill(SUN_YELLOW)
        .position({ x: this.sunX(this.ratio) - 5, y: this.sunY(this.ratio) - 5 })
      Row().width(120).height(1).backgroundColor('rgba(255,255,255,0.35)').position({ x: 0, y: 58 })
    }
    .width(120)
    .height(62)
  }

  /** 从日出（左端）到比例 r 处的弧线采样点 */
  private arc(r: number): Array<number[]> {
    const pts: Array<number[]> = [];
    const n: number = Math.max(2, Math.round(r * 30));
    for (let i = 0; i <= n; i++) {
      const t: number = r * i / n;
      pts.push([this.sunX(t), this.sunY(t)]);
    }
    return pts;
  }

  private sunX(r: number): number {
    return 60 + 50 * Math.cos(Math.PI * (1 - r));
  }

  private sunY(r: number): number {
    return 58 - 50 * Math.sin(Math.PI * (1 - r));
  }
}

/* ===================== 生活建议 ===================== */
@ComponentV2
export struct LifeCard {
  @Param data: WeatherData = new WeatherData();

  build() {
    GlassCard({ title: '生活建议', icon: $r('app.media.ic_shirt') }) {
      Row() {
        ForEach(lifeTips(this.data), (tip: LifeTip, i: number) => {
          Column({ space: 4 }) {
            Image(tip.icon).width(22).height(22)
            Text(tip.title).fontSize(13).fontColor(TEXT_MAIN).fontWeight(FontWeight.Medium).margin({ top: 4 })
            Text(tip.text).fontSize(11).fontColor(TEXT_SUB).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .border({ width: { left: i === 0 ? 0 : 1 }, color: LINE })
        }, (tip: LifeTip) => `${tip.title}_${tip.text}`)
      }
      .width('100%')
    }
  }
}
