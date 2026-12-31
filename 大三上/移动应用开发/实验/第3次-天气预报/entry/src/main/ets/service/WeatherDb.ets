/**
 * 本地数据库（关系型数据库 RelationalStore）。
 * - cities：用户添加的城市及排序
 * - weather_cache：每个城市最近一次拉到的天气 JSON，断网时直接显示
 */
import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { City, WeatherData } from '../model/WeatherModels';

const TAG: string = 'WeatherDb';
const SQL_CITIES: string = 'CREATE TABLE IF NOT EXISTS cities (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
  'name TEXT NOT NULL, ' +
  'admin TEXT, ' +
  'country TEXT, ' +
  'latitude REAL NOT NULL, ' +
  'longitude REAL NOT NULL, ' +
  'sort_order INTEGER NOT NULL, ' +
  'located INTEGER NOT NULL DEFAULT 0)';
const SQL_CACHE: string = 'CREATE TABLE IF NOT EXISTS weather_cache (' +
  'city_id INTEGER PRIMARY KEY, ' +
  'json TEXT NOT NULL, ' +
  'updated_at INTEGER NOT NULL)';

export class WeatherDb {
  private static store: relationalStore.RdbStore | null = null;

  static async init(context: common.Context): Promise<void> {
    if (WeatherDb.store !== null) {
      return;
    }
    const config: relationalStore.StoreConfig = {
      name: 'qingjian_weather.db',
      securityLevel: relationalStore.SecurityLevel.S1
    };
    WeatherDb.store = await relationalStore.getRdbStore(context, config);
    await WeatherDb.store.executeSql(SQL_CITIES);
    await WeatherDb.store.executeSql(SQL_CACHE);
  }

  /** 按排序读出全部城市 */
  static async listCities(): Promise<City[]> {
    const list: City[] = [];
    if (WeatherDb.store === null) {
      return list;
    }
    const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cities');
    p.orderByAsc('sort_order');
    const rs: relationalStore.ResultSet = await WeatherDb.store.query(p);
    while (rs.goToNextRow()) {
      const c: City = new City();
      c.id = rs.getLong(rs.getColumnIndex('id'));
      c.name = rs.getString(rs.getColumnIndex('name'));
      c.admin = rs.getString(rs.getColumnIndex('admin'));
      c.country = rs.getString(rs.getColumnIndex('country'));
      c.latitude = rs.getDouble(rs.getColumnIndex('latitude'));
      c.longitude = rs.getDouble(rs.getColumnIndex('longitude'));
      c.sortOrder = rs.getLong(rs.getColumnIndex('sort_order'));
      c.located = rs.getLong(rs.getColumnIndex('located')) === 1;
      list.push(c);
    }
    rs.close();
    return list;
  }

  /** 新增城市，返回自增 id */
  static async insertCity(c: City): Promise<number> {
    if (WeatherDb.store === null) {
      return -1;
    }
    const row: relationalStore.ValuesBucket = {
      'name': c.name,
      'admin': c.admin,
      'country': c.country,
      'latitude': c.latitude,
      'longitude': c.longitude,
      'sort_order': c.sortOrder,
      'located': c.located ? 1 : 0
    };
    return await WeatherDb.store.insert('cities', row);
  }

  /** 更新定位城市的名称和坐标 */
  static async updateCity(c: City): Promise<void> {
    if (WeatherDb.store === null) {
      return;
    }
    const row: relationalStore.ValuesBucket = {
      'name': c.name,
      'admin': c.admin,
      'latitude': c.latitude,
      'longitude': c.longitude
    };
    const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cities');
    p.equalTo('id', c.id);
    await WeatherDb.store.update(row, p);
  }

  /** 删除城市及其缓存（事务） */
  static async deleteCity(id: number): Promise<void> {
    if (WeatherDb.store === null) {
      return;
    }
    WeatherDb.store.beginTransaction();
    try {
      const p1: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cities');
      p1.equalTo('id', id);
      await WeatherDb.store.delete(p1);
      const p2: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('weather_cache');
      p2.equalTo('city_id', id);
      await WeatherDb.store.delete(p2);
      WeatherDb.store.commit();
    } catch (e) {
      WeatherDb.store.rollBack();
      hilog.error(0x0000, TAG, 'delete failed: %{public}s', JSON.stringify(e));
      throw e as Error;
    }
  }

  /** 按传入顺序重写排序号 */
  static async saveOrder(ids: number[]): Promise<void> {
    if (WeatherDb.store === null) {
      return;
    }
    for (let i = 0; i < ids.length; i++) {
      const row: relationalStore.ValuesBucket = { 'sort_order': i };
      const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cities');
      p.equalTo('id', ids[i]);
      await WeatherDb.store.update(row, p);
    }
  }

  /** 写入/覆盖天气缓存 */
  static async saveCache(cityId: number, data: WeatherData): Promise<void> {
    if (WeatherDb.store === null) {
      return;
    }
    const row: relationalStore.ValuesBucket = {
      'city_id': cityId,
      'json': JSON.stringify(data),
      'updated_at': data.updatedAt
    };
    await WeatherDb.store.insert('weather_cache', row, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
  }

  /** 读取天气缓存，没有返回 undefined */
  static async loadCache(cityId: number): Promise<WeatherData | undefined> {
    if (WeatherDb.store === null) {
      return undefined;
    }
    const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('weather_cache');
    p.equalTo('city_id', cityId);
    const rs: relationalStore.ResultSet = await WeatherDb.store.query(p);
    let data: WeatherData | undefined = undefined;
    if (rs.goToFirstRow()) {
      try {
        data = JSON.parse(rs.getString(rs.getColumnIndex('json'))) as WeatherData;
      } catch (e) {
        hilog.warn(0x0000, TAG, 'bad cache for %{public}d', cityId);
      }
    }
    rs.close();
    return data;
  }
}
