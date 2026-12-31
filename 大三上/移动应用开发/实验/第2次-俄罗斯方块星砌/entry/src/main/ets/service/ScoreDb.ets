/**
 * 排行榜（关系型数据库 RelationalStore）。
 * 表 scores：每局结束（无尽模式结束 / 关卡通关）记录一条。
 */
import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const CREATE_SQL: string = 'CREATE TABLE IF NOT EXISTS scores (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
  'mode TEXT NOT NULL, ' +       // endless / stage
  'stage INTEGER NOT NULL, ' +   // 关卡 id，无尽为 0
  'score INTEGER NOT NULL, ' +
  'lines INTEGER NOT NULL, ' +
  'level INTEGER NOT NULL, ' +
  'played_at INTEGER NOT NULL)';

/** 一条成绩记录 */
export class ScoreRecord {
  mode: string = 'endless';
  stage: number = 0;
  score: number = 0;
  lines: number = 0;
  level: number = 1;
  playedAt: number = 0;
}

export class ScoreDb {
  private static store: relationalStore.RdbStore | null = null;

  static async init(context: common.Context): Promise<void> {
    try {
      const config: relationalStore.StoreConfig = {
        name: 'xingqi_scores.db',
        securityLevel: relationalStore.SecurityLevel.S1
      };
      ScoreDb.store = await relationalStore.getRdbStore(context, config);
      await ScoreDb.store.executeSql(CREATE_SQL);
    } catch (e) {
      hilog.error(0x0000, 'ScoreDb', 'init failed: %{public}s', JSON.stringify(e));
    }
  }

  static async insert(r: ScoreRecord): Promise<void> {
    if (ScoreDb.store === null) {
      return;
    }
    const row: relationalStore.ValuesBucket = {
      'mode': r.mode,
      'stage': r.stage,
      'score': r.score,
      'lines': r.lines,
      'level': r.level,
      'played_at': r.playedAt
    };
    try {
      await ScoreDb.store.insert('scores', row);
    } catch (e) {
      hilog.error(0x0000, 'ScoreDb', 'insert failed: %{public}s', JSON.stringify(e));
    }
  }

  /** 按分数降序取前 limit 条 */
  static async top(mode: string, limit: number): Promise<ScoreRecord[]> {
    const list: ScoreRecord[] = [];
    if (ScoreDb.store === null) {
      return list;
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('scores');
    predicates.equalTo('mode', mode).orderByDesc('score').limitAs(limit);
    try {
      const rs: relationalStore.ResultSet = await ScoreDb.store.query(predicates);
      while (rs.goToNextRow()) {
        const r: ScoreRecord = new ScoreRecord();
        r.mode = rs.getString(rs.getColumnIndex('mode'));
        r.stage = rs.getLong(rs.getColumnIndex('stage'));
        r.score = rs.getLong(rs.getColumnIndex('score'));
        r.lines = rs.getLong(rs.getColumnIndex('lines'));
        r.level = rs.getLong(rs.getColumnIndex('level'));
        r.playedAt = rs.getLong(rs.getColumnIndex('played_at'));
        list.push(r);
      }
      rs.close();
    } catch (e) {
      hilog.error(0x0000, 'ScoreDb', 'query failed: %{public}s', JSON.stringify(e));
    }
    return list;
  }

  static async clear(): Promise<void> {
    if (ScoreDb.store !== null) {
      await ScoreDb.store.executeSql('DELETE FROM scores');
    }
  }
}
