/**
 * 天空主题：每种天气一组自上而下的渐变色。
 * 白色文字在所有渐变上都保持足够对比度（底部颜色不会太浅）。
 */
import { SkyTheme } from './WeatherCode';

export const TEXT_MAIN: string = '#FFFFFF';
export const TEXT_SUB: string = 'rgba(255,255,255,0.78)';
export const TEXT_DIM: string = 'rgba(255,255,255,0.6)';
export const LINE: string = 'rgba(255,255,255,0.14)';
export const ACCENT_BLUE: string = '#A9D4FF';
export const SUN_YELLOW: string = '#FFD45C';

/** 主题 → 渐变色停靠点 */
export function skyStops(theme: SkyTheme): Array<[ResourceColor, number]> {
  switch (theme) {
    case 'sunny':
      return [['#1B64C4', 0], ['#3A86D8', 0.45], ['#5F9FDC', 1]];
    case 'cloudy':
      return [['#43597A', 0], ['#647C9C', 0.5], ['#8E9FB5', 1]];
    case 'fog':
      return [['#5A6573', 0], ['#7A8592', 0.5], ['#97A0AA', 1]];
    case 'rain':
      return [['#202F43', 0], ['#384B62', 0.5], ['#5D7087', 1]];
    case 'snow':
      return [['#3A5779', 0], ['#5A789B', 0.5], ['#8BA4C1', 1]];
    case 'storm':
      return [['#141829', 0], ['#262B48', 0.5], ['#454A69', 1]];
    case 'night':
      return [['#07112A', 0], ['#132952', 0.55], ['#2A4680', 1]];
    default:
      return [['#121A2C', 0], ['#26344E', 0.55], ['#3E4C66', 1]];
  }
}

/** 城市卡片用的线性渐变（左上到右下） */
export function cardGradient(theme: SkyTheme): LinearGradientOptions {
  return { angle: 160, colors: skyStops(theme) };
}
