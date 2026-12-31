/**
 * 本地数据库（ArkData 关系型数据库 RelationalStore）。
 * - trip：行程（名称、出行方式、起点、是否自动排时）
 * - stop：目的地，按 seq 排序；uid 全局唯一
 * - photo：打卡照片，按 stop_uid 关联到目的地，调整顺序不受影响
 * 保存行程时在一个事务里重写该行程的全部目的地，保证一致。
 */
import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { CheckinPhoto, Trip, TripBrief, TripStop, TravelMode } from '../model/TripModels';

const SQL_TRIP: string = 'CREATE TABLE IF NOT EXISTS trip (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
  'name TEXT NOT NULL, ' +
  'mode INTEGER NOT NULL DEFAULT 0, ' +
  'auto_schedule INTEGER NOT NULL DEFAULT 1, ' +
  'start_uid TEXT, start_name TEXT, start_lat REAL, start_lng REAL, start_depart INTEGER, ' +
  'created_at INTEGER NOT NULL)';
const SQL_STOP: string = 'CREATE TABLE IF NOT EXISTS stop (' +
  'uid TEXT PRIMARY KEY, ' +
  'trip_id INTEGER NOT NULL, ' +
  'seq INTEGER NOT NULL, ' +
  'name TEXT NOT NULL, ' +
  'lat REAL NOT NULL, lng REAL NOT NULL, ' +
  'arrive INTEGER NOT NULL, depart INTEGER NOT NULL)';
const SQL_PHOTO: string = 'CREATE TABLE IF NOT EXISTS photo (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
  'trip_id INTEGER NOT NULL, ' +
  'stop_uid TEXT NOT NULL, ' +
  'local_uri TEXT NOT NULL, ' +
  'album_uri TEXT, ' +
  'taken_at INTEGER NOT NULL)';
const SQL_IDX: string = 'CREATE INDEX IF NOT EXISTS idx_stop_trip ON stop(trip_id, seq)';

export class TripDb {
  private static store: relationalStore.RdbStore | null = null;

  static async init(context: common.Context): Promise<void> {
    if (TripDb.store !== null) {
      return;
    }
    const config: relationalStore.StoreConfig = {
      name: 'xingji_trip.db',
      securityLevel: relationalStore.SecurityLevel.S1
    };
    TripDb.store = await relationalStore.getRdbStore(context, config);
    await TripDb.store.executeSql(SQL_TRIP);
    await TripDb.store.executeSql(SQL_STOP);
    await TripDb.store.executeSql(SQL_PHOTO);
    await TripDb.store.executeSql(SQL_IDX);
  }

  private static db(): relationalStore.RdbStore {
    if (TripDb.store === null) {
      throw new Error('TripDb not initialized');
    }
    return TripDb.store;
  }

  /** 新建行程，返回 id */
  static async createTrip(name: string, mode: TravelMode): Promise<number> {
    const row: relationalStore.ValuesBucket = {
      name: name,
      mode: mode,
      auto_schedule: 1,
      created_at: Date.now()
    };
    return await TripDb.db().insert('trip', row);
  }

  /** 全部行程摘要，新的在前 */
  static async listTrips(): Promise<TripBrief[]> {
    const sql: string = 'SELECT t.id, t.name, t.created_at, ' +
      '(SELECT COUNT(*) FROM stop s WHERE s.trip_id = t.id) AS stop_count, ' +
      '(SELECT COUNT(*) FROM photo p WHERE p.trip_id = t.id) AS photo_count ' +
      'FROM trip t ORDER BY t.created_at DESC';
    const rs: relationalStore.ResultSet = await TripDb.db().querySql(sql);
    const list: TripBrief[] = [];
    while (rs.goToNextRow()) {
      const b: TripBrief = new TripBrief();
      b.id = rs.getLong(rs.getColumnIndex('id'));
      b.name = rs.getString(rs.getColumnIndex('name'));
      b.createdAt = rs.getLong(rs.getColumnIndex('created_at'));
      b.stopCount = rs.getLong(rs.getColumnIndex('stop_count'));
      b.photoCount = rs.getLong(rs.getColumnIndex('photo_count'));
      list.push(b);
    }
    rs.close();
    return list;
  }

  /** 读出一条完整行程（含目的地和照片） */
  static async loadTrip(id: number): Promise<Trip | undefined> {
    const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('trip');
    p.equalTo('id', id);
    const rs: relationalStore.ResultSet = await TripDb.db().query(p);
    if (!rs.goToFirstRow()) {
      rs.close();
      return undefined;
    }
    const trip: Trip = new Trip();
    trip.id = id;
    trip.name = rs.getString(rs.getColumnIndex('name'));
    trip.mode = rs.getLong(rs.getColumnIndex('mode')) as TravelMode;
    trip.autoSchedule = rs.getLong(rs.getColumnIndex('auto_schedule')) === 1;
    trip.createdAt = rs.getLong(rs.getColumnIndex('created_at'));
    if (!rs.isColumnNull(rs.getColumnIndex('start_uid'))) {
      const s: TripStop = new TripStop();
      s.uid = rs.getString(rs.getColumnIndex('start_uid'));
      s.name = rs.getString(rs.getColumnIndex('start_name'));
      s.lat = rs.getDouble(rs.getColumnIndex('start_lat'));
      s.lng = rs.getDouble(rs.getColumnIndex('start_lng'));
      s.depart = rs.getLong(rs.getColumnIndex('start_depart'));
      s.arrive = s.depart;
      trip.start = s;
    }
    rs.close();

    const sp: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('stop');
    sp.equalTo('trip_id', id).orderByAsc('seq');
    const srs: relationalStore.ResultSet = await TripDb.db().query(sp);
    const stops: TripStop[] = [];
    while (srs.goToNextRow()) {
      const s: TripStop = new TripStop();
      s.uid = srs.getString(srs.getColumnIndex('uid'));
      s.name = srs.getString(srs.getColumnIndex('name'));
      s.lat = srs.getDouble(srs.getColumnIndex('lat'));
      s.lng = srs.getDouble(srs.getColumnIndex('lng'));
      s.arrive = srs.getLong(srs.getColumnIndex('arrive'));
      s.depart = srs.getLong(srs.getColumnIndex('depart'));
      stops.push(s);
    }
    srs.close();

    // 照片按站点分组
    const pp: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('photo');
    pp.equalTo('trip_id', id).orderByAsc('taken_at');
    const prs: relationalStore.ResultSet = await TripDb.db().query(pp);
    while (prs.goToNextRow()) {
      const ph: CheckinPhoto = TripDb.readPhoto(prs);
      const owner: TripStop | undefined = stops.find((s: TripStop) => s.uid === ph.stopUid);
      if (owner !== undefined) {
        owner.photos.push(ph);
      }
    }
    prs.close();
    trip.stops = stops;
    return trip;
  }

  private static readPhoto(rs: relationalStore.ResultSet): CheckinPhoto {
    const ph: CheckinPhoto = new CheckinPhoto();
    ph.id = rs.getLong(rs.getColumnIndex('id'));
    ph.stopUid = rs.getString(rs.getColumnIndex('stop_uid'));
    ph.localUri = rs.getString(rs.getColumnIndex('local_uri'));
    const ai: number = rs.getColumnIndex('album_uri');
    ph.albumUri = rs.isColumnNull(ai) ? '' : rs.getString(ai);
    ph.takenAt = rs.getLong(rs.getColumnIndex('taken_at'));
    return ph;
  }

  /** 保存行程头信息与全部目的地（事务内先删后插） */
  static async saveTrip(trip: Trip): Promise<void> {
    const db: relationalStore.RdbStore = TripDb.db();
    const head: relationalStore.ValuesBucket = {
      name: trip.name,
      mode: trip.mode,
      auto_schedule: trip.autoSchedule ? 1 : 0,
      start_uid: trip.start?.uid ?? null,
      start_name: trip.start?.name ?? null,
      start_lat: trip.start?.lat ?? null,
      start_lng: trip.start?.lng ?? null,
      start_depart: trip.start?.depart ?? null
    };
    db.beginTransaction();
    try {
      const tp: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('trip');
      tp.equalTo('id', trip.id);
      await db.update(head, tp);
      const del: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('stop');
      del.equalTo('trip_id', trip.id);
      await db.delete(del);
      for (let i = 0; i < trip.stops.length; i++) {
        const s: TripStop = trip.stops[i];
        const row: relationalStore.ValuesBucket = {
          uid: s.uid,
          trip_id: trip.id,
          seq: i,
          name: s.name,
          lat: s.lat,
          lng: s.lng,
          arrive: Math.round(s.arrive),
          depart: Math.round(s.depart)
        };
        await db.insert('stop', row);
      }
      db.commit();
    } catch (e) {
      db.rollBack();
      throw e as Error;
    }
  }

  static async renameTrip(id: number, name: string): Promise<void> {
    const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('trip');
    p.equalTo('id', id);
    const row: relationalStore.ValuesBucket = { name: name };
    await TripDb.db().update(row, p);
  }

  /** 删除行程及其目的地、照片记录，返回被删照片的沙箱路径以便清理文件 */
  static async deleteTrip(id: number): Promise<string[]> {
    const files: string[] = await TripDb.photoFiles('trip_id', `${id}`);
    for (const table of ['photo', 'stop']) {
      const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(table);
      p.equalTo('trip_id', id);
      await TripDb.db().delete(p);
    }
    const tp: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('trip');
    tp.equalTo('id', id);
    await TripDb.db().delete(tp);
    return files;
  }

  /** 删除某个目的地的全部照片记录，返回沙箱路径 */
  static async deletePhotosOfStop(uid: string): Promise<string[]> {
    const files: string[] = await TripDb.photoFiles('stop_uid', uid);
    const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('photo');
    p.equalTo('stop_uid', uid);
    await TripDb.db().delete(p);
    return files;
  }

  private static async photoFiles(col: string, value: string): Promise<string[]> {
    const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('photo');
    p.equalTo(col, value);
    const rs: relationalStore.ResultSet = await TripDb.db().query(p, ['local_uri']);
    const out: string[] = [];
    while (rs.goToNextRow()) {
      out.push(rs.getString(0));
    }
    rs.close();
    return out;
  }

  static async insertPhoto(tripId: number, ph: CheckinPhoto): Promise<number> {
    const row: relationalStore.ValuesBucket = {
      trip_id: tripId,
      stop_uid: ph.stopUid,
      local_uri: ph.localUri,
      album_uri: ph.albumUri,
      taken_at: ph.takenAt
    };
    return await TripDb.db().insert('photo', row);
  }

  static async deletePhoto(id: number): Promise<void> {
    const p: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('photo');
    p.equalTo('id', id);
    await TripDb.db().delete(p);
  }
}
