/**
 * 设置某个天空 XComponent 的场景。
 * @param id XComponent 的 id
 * @param weather 0 晴 1 多云 2 阴 3 雨 4 雷雨 5 雪 6 雾
 * @param hour 当前时刻（小时，含小数）
 * @param sunrise 日出（小时）
 * @param sunset 日落（小时）
 * @param wind 风速 km/h
 */
export const setScene: (id: string, weather: number, hour: number, sunrise: number, sunset: number, wind: number) => void;
