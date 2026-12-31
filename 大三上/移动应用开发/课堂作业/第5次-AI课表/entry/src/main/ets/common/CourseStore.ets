// 数据层：课程存关系型数据库（relationalStore），设置存首选项（preferences）
import { relationalStore, preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Course } from '../model/Course';

const TABLE: string = 'course';
const CREATE_SQL: string = 'CREATE TABLE IF NOT EXISTS course (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, teacher TEXT, location TEXT, ' +
  'weekday INTEGER, start_section INTEGER, end_section INTEGER, start_week INTEGER, end_week INTEGER, color INTEGER)';

export class AppSettings {
  termStart: string = '2026-09-07';
  totalWeeks: number = 16;
  keyA: string = '';
  modelA: string = 'glm-4v-flash';
  keyB: string = '';
  // 模型 B 提供方：modelscope（魔搭 Qwen）或 zhipu（智谱 GLM-4.1V-Thinking，作为备用）
  providerB: string = 'modelscope';
  modelB: string = 'Qwen/Qwen3.5-35B-A3B';
  localFirst: boolean = true;
}

class CourseStore {
  private rdb: relationalStore.RdbStore | null = null;
  private pref: preferences.Preferences | null = null;
  settings: AppSettings = new AppSettings();

  async init(ctx: common.UIAbilityContext): Promise<void> {
    const config: relationalStore.StoreConfig = { name: 'aicourse.db', securityLevel: relationalStore.SecurityLevel.S1 };
    this.rdb = await relationalStore.getRdbStore(ctx, config);
    await this.rdb.executeSql(CREATE_SQL);
    this.pref = await preferences.getPreferences(ctx, 'settings');
    const s = this.settings;
    s.termStart = this.pref.getSync('termStart', s.termStart) as string;
    s.totalWeeks = this.pref.getSync('totalWeeks', s.totalWeeks) as number;
    s.keyA = this.pref.getSync('keyA', s.keyA) as string;
    s.modelA = this.pref.getSync('modelA', s.modelA) as string;
    s.keyB = this.pref.getSync('keyB', s.keyB) as string;
    s.providerB = this.pref.getSync('providerB', s.providerB) as string;
    s.modelB = this.pref.getSync('modelB', s.modelB) as string;
    s.localFirst = this.pref.getSync('localFirst', s.localFirst) as boolean;
  }

  async saveSettings(): Promise<void> {
    if (!this.pref) {
      return;
    }
    const s = this.settings;
    this.pref.putSync('termStart', s.termStart);
    this.pref.putSync('totalWeeks', s.totalWeeks);
    this.pref.putSync('keyA', s.keyA);
    this.pref.putSync('modelA', s.modelA);
    this.pref.putSync('keyB', s.keyB);
    this.pref.putSync('providerB', s.providerB);
    this.pref.putSync('modelB', s.modelB);
    this.pref.putSync('localFirst', s.localFirst);
    await this.pref.flush();
  }

  async all(): Promise<Course[]> {
    const list: Course[] = [];
    if (!this.rdb) {
      return list;
    }
    const pred = new relationalStore.RdbPredicates(TABLE);
    pred.orderByAsc('weekday').orderByAsc('start_section');
    const rs = await this.rdb.query(pred);
    while (rs.goToNextRow()) {
      const c: Course = {
        id: rs.getLong(rs.getColumnIndex('id')),
        name: rs.getString(rs.getColumnIndex('name')),
        teacher: rs.getString(rs.getColumnIndex('teacher')),
        location: rs.getString(rs.getColumnIndex('location')),
        weekday: rs.getLong(rs.getColumnIndex('weekday')),
        startSection: rs.getLong(rs.getColumnIndex('start_section')),
        endSection: rs.getLong(rs.getColumnIndex('end_section')),
        startWeek: rs.getLong(rs.getColumnIndex('start_week')),
        endWeek: rs.getLong(rs.getColumnIndex('end_week')),
        color: rs.getLong(rs.getColumnIndex('color'))
      };
      list.push(c);
    }
    rs.close();
    return list;
  }

  private toBucket(c: Course): relationalStore.ValuesBucket {
    const b: relationalStore.ValuesBucket = {
      name: c.name, teacher: c.teacher, location: c.location, weekday: c.weekday,
      start_section: c.startSection, end_section: c.endSection, start_week: c.startWeek,
      end_week: c.endWeek, color: c.color
    };
    return b;
  }

  async insert(c: Course): Promise<void> {
    if (this.rdb) {
      await this.rdb.insert(TABLE, this.toBucket(c));
    }
  }

  async insertMany(list: Course[]): Promise<void> {
    if (!this.rdb || list.length === 0) {
      return;
    }
    const buckets: relationalStore.ValuesBucket[] = list.map((c: Course) => this.toBucket(c));
    await this.rdb.batchInsert(TABLE, buckets);
  }

  async update(c: Course): Promise<void> {
    if (!this.rdb) {
      return;
    }
    const pred = new relationalStore.RdbPredicates(TABLE);
    pred.equalTo('id', c.id);
    await this.rdb.update(this.toBucket(c), pred);
  }

  async remove(id: number): Promise<void> {
    if (!this.rdb) {
      return;
    }
    const pred = new relationalStore.RdbPredicates(TABLE);
    pred.equalTo('id', id);
    await this.rdb.delete(pred);
  }

  async clear(): Promise<void> {
    if (this.rdb) {
      await this.rdb.delete(new relationalStore.RdbPredicates(TABLE));
    }
  }
}

export const store: CourseStore = new CourseStore();
