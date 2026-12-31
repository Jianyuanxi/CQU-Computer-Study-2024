/**
 * 天气数据模型。
 * City 对应数据库 cities 表；CityWeather 是界面使用的可观察对象（状态管理 V2）。
 */

/** 城市（存数据库） */
export class City {
  id: number = 0;
  name: string = '';
  /** 省份/地区，如「湖北」 */
  admin: string = '';
  country: string = '';
  latitude: number = 0;
  longitude: number = 0;
  /** 排序序号，越小越靠前 */
  sortOrder: number = 0;
  /** 是否为定位得到的「我的位置」 */
  located: boolean = false;
}

/** 实况天气 */
export class CurrentWeather {
  temp: number = 0;
  feelsLike: number = 0;
  humidity: number = 0;
  code: number = 0;
  isDay: boolean = true;
  pressure: number = 0;
  windSpeed: number = 0;
  windDir: number = 0;
  /** 能见度，单位 km */
  visibility: number = 0;
  uv: number = 0;
  precipitation: number = 0;
}

/** 逐小时预报 */
export class HourItem {
  /** 显示用标签：「现在」「18时」 */
  label: string = '';
  temp: number = 0;
  code: number = 0;
  isDay: boolean = true;
  /** 降水概率 % */
  pop: number = 0;
}

/** 逐日预报 */
export class DayItem {
  /** 显示用标签：「今天」「周日」 */
  label: string = '';
  date: string = '';
  code: number = 0;
  tMax: number = 0;
  tMin: number = 0;
  pop: number = 0;
  precipSum: number = 0;
  uvMax: number = 0;
  sunrise: string = '';
  sunset: string = '';
}

/** 空气质量 */
export class AirQuality {
  aqi: number = -1;
  pm25: number = 0;
  pm10: number = 0;
  o3: number = 0;
  no2: number = 0;
}

/** 一个城市的完整天气（缓存时整体序列化为 JSON） */
export class WeatherData {
  current: CurrentWeather = new CurrentWeather();
  hours: HourItem[] = [];
  days: DayItem[] = [];
  /** 未来 2 小时每 15 分钟降水量 mm，共 8 个 */
  minutely: number[] = [];
  air: AirQuality = new AirQuality();
  /** 拉取时间戳 ms */
  updatedAt: number = 0;
}

/** 界面层：城市 + 天气 + 加载状态 */
@ObservedV2
export class CityWeather {
  @Trace city: City;
  @Trace data: WeatherData | undefined = undefined;
  @Trace loading: boolean = false;
  /** 最近一次刷新失败的提示（离线时仍显示缓存） */
  @Trace error: string = '';

  constructor(city: City) {
    this.city = city;
  }
}

/** 搜索结果（地理编码） */
export class GeoResult {
  name: string = '';
  admin: string = '';
  admin2: string = '';
  country: string = '';
  latitude: number = 0;
  longitude: number = 0;
}
