/**
 * 全局天气数据中心（单例，状态管理 V2 可观察）。
 * 页面只读 store.list；增删改排序和刷新都走这里，并同步写数据库。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import { City, CityWeather, GeoResult, WeatherData } from '../model/WeatherModels';
import { WeatherApi } from './WeatherApi';
import { WeatherDb } from './WeatherDb';

const TAG: string = 'WeatherStore';
/** 缓存超过 30 分钟视为过期，启动或回到前台时自动刷新 */
export const STALE_MS: number = 30 * 60 * 1000;

@ObservedV2
export class WeatherStore {
  private static inst: WeatherStore | undefined = undefined;

  @Trace list: CityWeather[] = [];
  /** 首页当前显示的城市下标 */
  @Trace currentIndex: number = 0;
  @Trace ready: boolean = false;

  /** 懒加载单例（静态初始化早于装饰器生效，不能直接 new 在静态字段上） */
  static get(): WeatherStore {
    if (WeatherStore.inst === undefined) {
      WeatherStore.inst = new WeatherStore();
    }
    return WeatherStore.inst;
  }

  /** 从数据库载入城市和缓存；首次启动预置武汉、北京、上海 */
  async load(): Promise<void> {
    let cities: City[] = await WeatherDb.listCities();
    if (cities.length === 0) {
      await this.seedDefaults();
      cities = await WeatherDb.listCities();
    }
    const items: CityWeather[] = [];
    for (const c of cities) {
      const cw: CityWeather = new CityWeather(c);
      cw.data = await WeatherDb.loadCache(c.id);
      items.push(cw);
    }
    this.list = items;
    this.ready = true;
    this.refreshStale();
  }

  private async seedDefaults(): Promise<void> {
    const seeds: string[][] = [
      ['武汉', '湖北', '30.58333', '114.26667'],
      ['北京', '北京', '39.9075', '116.39723'],
      ['上海', '上海', '31.22222', '121.45806']
    ];
    for (let i = 0; i < seeds.length; i++) {
      const c: City = new City();
      c.name = seeds[i][0];
      c.admin = seeds[i][1];
      c.country = '中国';
      c.latitude = Number(seeds[i][2]);
      c.longitude = Number(seeds[i][3]);
      c.sortOrder = i;
      await WeatherDb.insertCity(c);
    }
  }

  /** 只刷新没有数据或已过期的城市 */
  refreshStale(): void {
    const now: number = Date.now();
    this.list.forEach((cw: CityWeather) => {
      if (cw.data === undefined || now - cw.data.updatedAt > STALE_MS) {
        this.refreshOne(cw);
      }
    });
  }

  /** 刷新全部城市（下拉刷新） */
  async refreshAll(): Promise<void> {
    await Promise.all(this.list.map((cw: CityWeather): Promise<void> => this.refreshOne(cw)));
  }

  /** 刷新单个城市：成功写缓存，失败保留旧数据并记录错误 */
  async refreshOne(cw: CityWeather): Promise<void> {
    if (cw.loading) {
      return;
    }
    cw.loading = true;
    try {
      const data: WeatherData = await WeatherApi.fetchWeather(cw.city.latitude, cw.city.longitude);
      cw.data = data;
      cw.error = '';
      await WeatherDb.saveCache(cw.city.id, data);
    } catch (e) {
      cw.error = '网络不可用，显示的是缓存数据';
      hilog.warn(0x0000, TAG, 'refresh %{public}s failed: %{public}s', cw.city.name, JSON.stringify(e));
    } finally {
      cw.loading = false;
    }
  }

  /** 是否已添加（按名称 + 坐标近似判断） */
  contains(name: string, lat: number, lon: number): boolean {
    return this.list.some((cw: CityWeather): boolean =>
    cw.city.name === name || (Math.abs(cw.city.latitude - lat) < 0.05 && Math.abs(cw.city.longitude - lon) < 0.05));
  }

  /** 添加搜索到的城市，返回它在列表中的下标 */
  async addCity(g: GeoResult): Promise<number> {
    const exist: number = this.list.findIndex((cw: CityWeather): boolean => cw.city.name === g.name);
    if (exist >= 0) {
      return exist;
    }
    const c: City = new City();
    c.name = g.name;
    c.admin = g.admin;
    c.country = g.country;
    c.latitude = g.latitude;
    c.longitude = g.longitude;
    c.sortOrder = this.list.length;
    c.id = await WeatherDb.insertCity(c);
    const cw: CityWeather = new CityWeather(c);
    this.list = [...this.list, cw];
    this.refreshOne(cw);
    return this.list.length - 1;
  }

  /** 设置「我的位置」城市：已有则更新，没有就插到最前面 */
  async setLocatedCity(name: string, admin: string, lat: number, lon: number): Promise<void> {
    const idx: number = this.list.findIndex((cw: CityWeather): boolean => cw.city.located);
    if (idx >= 0) {
      const cw: CityWeather = this.list[idx];
      // City 不是可观察类，整体替换对象才能触发界面刷新
      const c2: City = new City();
      c2.id = cw.city.id;
      c2.name = name;
      c2.admin = admin;
      c2.country = cw.city.country;
      c2.latitude = lat;
      c2.longitude = lon;
      c2.sortOrder = cw.city.sortOrder;
      c2.located = true;
      cw.city = c2;
      await WeatherDb.updateCity(c2);
      await this.refreshOne(cw);
      return;
    }
    const c: City = new City();
    c.name = name;
    c.admin = admin;
    c.country = '中国';
    c.latitude = lat;
    c.longitude = lon;
    c.located = true;
    c.id = await WeatherDb.insertCity(c);
    const cw: CityWeather = new CityWeather(c);
    this.list = [cw, ...this.list];
    await this.persistOrder();
    this.currentIndex = 0;
    await this.refreshOne(cw);
  }

  /** 删除城市 */
  async removeCity(id: number): Promise<void> {
    await WeatherDb.deleteCity(id);
    this.list = this.list.filter((cw: CityWeather): boolean => cw.city.id !== id);
    if (this.currentIndex >= this.list.length) {
      this.currentIndex = Math.max(0, this.list.length - 1);
    }
  }

  /** 拖拽排序：from 移到 to */
  async move(from: number, to: number): Promise<void> {
    if (from === to || from < 0 || to < 0 || from >= this.list.length || to >= this.list.length) {
      return;
    }
    const arr: CityWeather[] = [...this.list];
    const item: CityWeather = arr.splice(from, 1)[0];
    arr.splice(to, 0, item);
    this.list = arr;
    await this.persistOrder();
  }

  private async persistOrder(): Promise<void> {
    await WeatherDb.saveOrder(this.list.map((cw: CityWeather): number => cw.city.id));
  }
}
