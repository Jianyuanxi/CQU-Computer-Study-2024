/**
 * 网络层：调用 Open-Meteo 免费接口（无需 key）。
 * - forecast：实况、24 小时、7 天、未来 2 小时分钟级降水
 * - air-quality：空气质量
 * - geocoding：按中文名搜索城市
 */
import { http } from '@kit.NetworkKit';
import { AirQuality, CurrentWeather, DayItem, GeoResult, HourItem, WeatherData } from '../model/WeatherModels';

const FORECAST_URL: string = 'https://api.open-meteo.com/v1/forecast';
const AIR_URL: string = 'https://air-quality-api.open-meteo.com/v1/air-quality';
const GEO_URL: string = 'https://geocoding-api.open-meteo.com/v1/search';
const TIMEOUT_MS: number = 12000;

/* ---------- 接口返回的 JSON 结构 ---------- */
interface CurrentResp {
  time: string;
  temperature_2m: number;
  relative_humidity_2m: number;
  apparent_temperature: number;
  is_day: number;
  precipitation: number;
  weather_code: number;
  surface_pressure: number;
  wind_speed_10m: number;
  wind_direction_10m: number;
  visibility: number;
  uv_index: number;
}

interface HourlyResp {
  time: string[];
  temperature_2m: number[];
  weather_code: number[];
  precipitation_probability: number[];
  is_day: number[];
}

interface DailyResp {
  time: string[];
  weather_code: number[];
  temperature_2m_max: number[];
  temperature_2m_min: number[];
  sunrise: string[];
  sunset: string[];
  uv_index_max: number[];
  precipitation_sum: number[];
  precipitation_probability_max: number[];
}

interface MinutelyResp {
  time: string[];
  precipitation: number[];
}

interface ForecastResp {
  current: CurrentResp;
  hourly: HourlyResp;
  daily: DailyResp;
  minutely_15?: MinutelyResp;
  error?: boolean;
  reason?: string;
}

interface AirCurrentResp {
  us_aqi?: number;
  pm2_5?: number;
  pm10?: number;
  ozone?: number;
  nitrogen_dioxide?: number;
}

interface AirResp {
  current?: AirCurrentResp;
}

interface GeoItemResp {
  name: string;
  latitude: number;
  longitude: number;
  country?: string;
  admin1?: string;
  admin2?: string;
}

interface GeoResp {
  results?: GeoItemResp[];
}

const WEEK: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];

/** 发 GET 请求并返回文本；非 200 抛错 */
async function getText(url: string): Promise<string> {
  const req: http.HttpRequest = http.createHttp();
  try {
    const resp: http.HttpResponse = await req.request(url, {
      method: http.RequestMethod.GET,
      connectTimeout: TIMEOUT_MS,
      readTimeout: TIMEOUT_MS,
      expectDataType: http.HttpDataType.STRING
    });
    if (resp.responseCode !== 200) {
      throw new Error(`HTTP ${resp.responseCode}`);
    }
    return resp.result as string;
  } finally {
    req.destroy();
  }
}

function round1(v: number): number {
  return Math.round(v * 10) / 10;
}

export class WeatherApi {
  /** 拉取一个坐标的完整天气（预报 + 空气质量并行） */
  static async fetchWeather(lat: number, lon: number): Promise<WeatherData> {
    const q: string = `latitude=${lat}&longitude=${lon}&timezone=auto`;
    const fUrl: string = `${FORECAST_URL}?${q}` +
      '&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,' +
      'surface_pressure,wind_speed_10m,wind_direction_10m,visibility,uv_index' +
      '&hourly=temperature_2m,weather_code,precipitation_probability,is_day' +
      '&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,' +
      'precipitation_sum,precipitation_probability_max' +
      '&minutely_15=precipitation&forecast_minutely_15=8&forecast_hours=24&forecast_days=7';
    const aUrl: string = `${AIR_URL}?${q}&current=us_aqi,pm2_5,pm10,ozone,nitrogen_dioxide`;

    // 空气质量失败不影响主数据
    const results: string[] = await Promise.all([getText(fUrl), getText(aUrl).catch((): string => '{}')]);
    const f: ForecastResp = JSON.parse(results[0]) as ForecastResp;
    if (f.error) {
      throw new Error(f.reason ?? '接口返回错误');
    }
    const a: AirResp = JSON.parse(results[1]) as AirResp;
    return WeatherApi.toModel(f, a);
  }

  /** 把接口 JSON 转成界面模型 */
  static toModel(f: ForecastResp, a: AirResp): WeatherData {
    const d: WeatherData = new WeatherData();
    const c: CurrentWeather = new CurrentWeather();
    c.temp = Math.round(f.current.temperature_2m);
    c.feelsLike = Math.round(f.current.apparent_temperature);
    c.humidity = f.current.relative_humidity_2m;
    c.code = f.current.weather_code;
    c.isDay = f.current.is_day === 1;
    c.pressure = Math.round(f.current.surface_pressure);
    c.windSpeed = round1(f.current.wind_speed_10m);
    c.windDir = f.current.wind_direction_10m;
    c.visibility = round1((f.current.visibility ?? 0) / 1000);
    c.uv = round1(f.current.uv_index ?? 0);
    c.precipitation = f.current.precipitation;
    d.current = c;

    const h: HourlyResp = f.hourly;
    for (let i = 0; i < h.time.length; i++) {
      const item: HourItem = new HourItem();
      item.label = i === 0 ? '现在' : `${Number(h.time[i].substring(11, 13))}时`;
      item.temp = i === 0 ? c.temp : Math.round(h.temperature_2m[i]);
      item.code = h.weather_code[i];
      item.isDay = h.is_day[i] === 1;
      item.pop = h.precipitation_probability[i] ?? 0;
      d.hours.push(item);
    }

    const dl: DailyResp = f.daily;
    for (let i = 0; i < dl.time.length; i++) {
      const day: DayItem = new DayItem();
      day.date = dl.time[i];
      day.label = i === 0 ? '今天' : WEEK[new Date(`${dl.time[i]}T00:00:00`).getDay()];
      day.code = dl.weather_code[i];
      day.tMax = Math.round(dl.temperature_2m_max[i]);
      day.tMin = Math.round(dl.temperature_2m_min[i]);
      day.pop = dl.precipitation_probability_max[i] ?? 0;
      day.precipSum = round1(dl.precipitation_sum[i] ?? 0);
      day.uvMax = round1(dl.uv_index_max[i] ?? 0);
      day.sunrise = dl.sunrise[i].substring(11, 16);
      day.sunset = dl.sunset[i].substring(11, 16);
      d.days.push(day);
    }

    if (f.minutely_15 !== undefined) {
      d.minutely = f.minutely_15.precipitation.map((v: number): number => v ?? 0);
    }

    const air: AirQuality = new AirQuality();
    if (a.current !== undefined && a.current.us_aqi !== undefined) {
      air.aqi = Math.round(a.current.us_aqi);
      air.pm25 = Math.round(a.current.pm2_5 ?? 0);
      air.pm10 = Math.round(a.current.pm10 ?? 0);
      air.o3 = Math.round(a.current.ozone ?? 0);
      air.no2 = Math.round(a.current.nitrogen_dioxide ?? 0);
    }
    d.air = air;
    d.updatedAt = Date.now();
    return d;
  }

  /** 按名称搜索城市（中文） */
  static async searchCity(keyword: string): Promise<GeoResult[]> {
    const url: string = `${GEO_URL}?name=${encodeURIComponent(keyword)}&count=10&language=zh&format=json`;
    const g: GeoResp = JSON.parse(await getText(url)) as GeoResp;
    const list: GeoResult[] = [];
    (g.results ?? []).forEach((r: GeoItemResp) => {
      const item: GeoResult = new GeoResult();
      item.name = r.name;
      item.admin = r.admin1 ?? '';
      item.admin2 = r.admin2 ?? '';
      item.country = r.country ?? '';
      item.latitude = r.latitude;
      item.longitude = r.longitude;
      list.push(item);
    });
    return list;
  }
}
