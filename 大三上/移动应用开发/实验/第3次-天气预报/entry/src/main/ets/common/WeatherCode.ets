/**
 * WMO 天气代码（Open-Meteo 使用）→ 中文描述、图标、背景主题。
 */
import { CityWeather } from '../model/WeatherModels';

/** 背景主题，决定天空渐变色和粒子动效 */
export type SkyTheme = 'sunny' | 'cloudy' | 'fog' | 'rain' | 'snow' | 'storm' | 'night' | 'nightCloudy';

/** 天气代码对应的中文描述 */
export function codeText(code: number): string {
  switch (code) {
    case 0: return '晴';
    case 1: return '晴间少云';
    case 2: return '多云';
    case 3: return '阴';
    case 45:
    case 48: return '雾';
    case 51:
    case 53:
    case 55: return '毛毛雨';
    case 56:
    case 57: return '冻毛毛雨';
    case 61: return '小雨';
    case 63: return '中雨';
    case 65: return '大雨';
    case 66:
    case 67: return '冻雨';
    case 71: return '小雪';
    case 73: return '中雪';
    case 75: return '大雪';
    case 77: return '雪粒';
    case 80: return '小阵雨';
    case 81: return '阵雨';
    case 82: return '强阵雨';
    case 85:
    case 86: return '阵雪';
    case 95: return '雷阵雨';
    case 96:
    case 99: return '雷阵雨伴冰雹';
    default: return '未知';
  }
}

/** 是否属于降水（雨、雪、雷） */
export function isWet(code: number): boolean {
  return code >= 51;
}

/** 图标资源名（media 目录下的 svg） */
export function codeIcon(code: number, isDay: boolean): Resource {
  if (code === 0) {
    return isDay ? $r('app.media.wx_sun') : $r('app.media.wx_moon');
  }
  if (code === 1 || code === 2) {
    return isDay ? $r('app.media.wx_pcloud') : $r('app.media.wx_pmoon');
  }
  if (code === 3) {
    return $r('app.media.wx_cloud');
  }
  if (code === 45 || code === 48) {
    return $r('app.media.wx_fog');
  }
  if (code >= 95) {
    return $r('app.media.wx_storm');
  }
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) {
    return $r('app.media.wx_snow');
  }
  return $r('app.media.wx_rain');
}

/** 天气代码 + 昼夜 → 背景主题 */
export function codeTheme(code: number, isDay: boolean): SkyTheme {
  if (code >= 95) {
    return 'storm';
  }
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) {
    return 'snow';
  }
  if (code >= 51) {
    return 'rain';
  }
  if (code === 45 || code === 48) {
    return 'fog';
  }
  if (code <= 1) {
    return isDay ? 'sunny' : 'night';
  }
  return isDay ? 'cloudy' : 'nightCloudy';
}

/** 天气代码 → 原生天空场景编号：0 晴 1 多云 2 阴 3 雨 4 雷雨 5 雪 6 雾 */
export function skyKind(code: number): number {
  if (code >= 95) {
    return 4;
  }
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) {
    return 5;
  }
  if (code >= 51) {
    return 3;
  }
  if (code === 45 || code === 48) {
    return 6;
  }
  if (code <= 1) {
    return 0;
  }
  return code === 2 ? 1 : 2;
}

/** 城市天气 → 背景主题；还没有数据时用多云 */
export function themeOf(cw: CityWeather | undefined): SkyTheme {
  if (cw === undefined || cw.data === undefined) {
    return 'cloudy';
  }
  return codeTheme(cw.data.current.code, cw.data.current.isDay);
}

/** 风向角度 → 中文方位（风从哪里来） */
export function windDirText(deg: number): string {
  const names: string[] = ['北风', '东北风', '东风', '东南风', '南风', '西南风', '西风', '西北风'];
  return names[Math.round(((deg % 360) + 360) % 360 / 45) % 8];
}

/** 风速 km/h → 蒲福风级 */
export function windLevel(kmh: number): number {
  const limits: number[] = [1, 6, 12, 20, 29, 39, 50, 62, 75, 89, 103, 118];
  for (let i = 0; i < limits.length; i++) {
    if (kmh < limits[i]) {
      return i;
    }
  }
  return 12;
}

/** 空气质量等级（美标 AQI） */
export function aqiText(aqi: number): string {
  if (aqi < 0) {
    return '暂无';
  }
  if (aqi <= 50) {
    return '优';
  }
  if (aqi <= 100) {
    return '良';
  }
  if (aqi <= 150) {
    return '轻度污染';
  }
  if (aqi <= 200) {
    return '中度污染';
  }
  return '重度污染';
}

/** 紫外线等级 */
export function uvText(uv: number): string {
  if (uv <= 2) {
    return '弱';
  }
  if (uv <= 5) {
    return '中等';
  }
  if (uv <= 7) {
    return '强';
  }
  return '很强';
}
