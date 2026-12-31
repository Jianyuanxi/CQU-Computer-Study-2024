import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ModeKey } from '../common/GameConfig';
import { TimeUtil } from '../common/TimeUtil';
import { LevelUtil } from './LevelUtil';
import { Achievement, findAchievement } from './Achievements';

/** 单个模式的统计 */
export class ModeStat {
  played: number = 0;
  won: number = 0;
  bestMs: number = 0;
}

/** 一局记录 */
export class GameRecord {
  stamp: number = 0;
  mode: string = '';
  label: string = '';
  won: boolean = false;
  ms: number = 0;
  exp: number = 0;
}

/** 持久化的全部数据（只含数据字段，便于 JSON 序列化） */
export class StatsData {
  nickname: string = '扫雷玩家';
  exp: number = 0;
  streak: number = 0;
  maxStreak: number = 0;
  beginner: ModeStat = new ModeStat();
  intermediate: ModeStat = new ModeStat();
  expert: ModeStat = new ModeStat();
  custom: ModeStat = new ModeStat();
  daily: ModeStat = new ModeStat();
  dailyDate: string = '';
  dailyBestMs: number = 0;
  records: GameRecord[] = [];
  achievements: string[] = [];
  vibration: boolean = true;
  noGuess: boolean = false;
}

/** 一局结束时提交的数据 */
export class GameOutcome {
  mode: string = '';
  label: string = '';
  won: boolean = false;
  ms: number = 0;
  hintsUsed: number = 0;
  noGuess: boolean = false;
  rows: number = 0;
  cols: number = 0;
  mines: number = 0;
}

/** 结算面板展示的结果 */
export class GameResult {
  won: boolean = false;
  ms: number = 0;
  exp: number = 0;
  score: number = 0;
  levelBefore: number = 0;
  levelAfter: number = 0;
  isNewBest: boolean = false;
  bestMs: number = 0;
  hintsUsed: number = 0;
  newAchievements: Achievement[] = [];
}

const STORE_NAME = 'minesweeper_store';
const DATA_KEY = 'stats_v1';
const MAX_RECORDS = 20;

/**
 * 战绩、等级、成就与设置的存储（用户首选项 Preferences 持久化）。
 * data 用 @Trace 修饰，每次整体替换，读取它的界面会自动刷新。
 */
@ObservedV2
export class StatsStore {
  // 懒加载单例：静态字段初始化发生在 @ObservedV2 装饰之前，直接 new 出来的实例不可观察
  private static inst: StatsStore | undefined = undefined;

  static get instance(): StatsStore {
    if (StatsStore.inst === undefined) {
      StatsStore.inst = new StatsStore();
    }
    return StatsStore.inst;
  }
  @Trace data: StatsData = new StatsData();
  private pref: preferences.Preferences | undefined = undefined;

  /** 在 UIAbility 启动时调用，读取本地数据 */
  init(context: common.Context): void {
    try {
      this.pref = preferences.getPreferencesSync(context, { name: STORE_NAME });
      const raw = this.pref.getSync(DATA_KEY, '') as string;
      if (raw.length > 0) {
        this.data = StatsStore.normalize(JSON.parse(raw) as StatsData);
      }
    } catch (e) {
      hilog.error(0x0000, 'StatsStore', 'init failed: %{public}s', JSON.stringify(e));
    }
  }

  /** 提交一局结果，更新统计 / 经验 / 成就，并返回结算信息 */
  recordGame(outcome: GameOutcome): GameResult {
    const d = this.cloneData();
    const result = new GameResult();
    result.won = outcome.won;
    result.ms = outcome.ms;
    result.hintsUsed = outcome.hintsUsed;
    result.levelBefore = LevelUtil.of(d.exp).index;

    const stat = StatsStore.modeStat(d, outcome.mode);
    stat.played++;
    let exp = 1;
    if (outcome.won) {
      stat.won++;
      if (stat.bestMs === 0 || outcome.ms < stat.bestMs) {
        stat.bestMs = outcome.ms;
        result.isNewBest = true;
      }
      d.streak++;
      d.maxStreak = Math.max(d.maxStreak, d.streak);
      exp = LevelUtil.calcExp(outcome.mode, outcome.rows, outcome.cols, outcome.mines, outcome.ms, outcome.hintsUsed);
    } else {
      d.streak = 0;
    }
    result.bestMs = stat.bestMs;
    if (outcome.mode === ModeKey.DAILY) {
      const today = TimeUtil.todayKey();
      if (d.dailyDate !== today) {
        d.dailyDate = today;
        d.dailyBestMs = 0;
      }
      if (outcome.won && (d.dailyBestMs === 0 || outcome.ms < d.dailyBestMs)) {
        d.dailyBestMs = outcome.ms;
      }
    }
    d.exp += exp;
    result.exp = exp;
    result.score = exp * 10;
    result.levelAfter = LevelUtil.of(d.exp).index;

    const record = new GameRecord();
    record.stamp = Date.now();
    record.mode = outcome.mode;
    record.label = outcome.label;
    record.won = outcome.won;
    record.ms = outcome.ms;
    record.exp = exp;
    d.records.unshift(record);
    if (d.records.length > MAX_RECORDS) {
      d.records = d.records.slice(0, MAX_RECORDS);
    }

    result.newAchievements = StatsStore.checkAchievements(d, outcome);
    this.commit(d);
    return result;
  }

  setNickname(name: string): void {
    const d = this.cloneData();
    d.nickname = name;
    this.commit(d);
  }

  setVibration(on: boolean): void {
    const d = this.cloneData();
    d.vibration = on;
    this.commit(d);
  }

  setNoGuess(on: boolean): void {
    const d = this.cloneData();
    d.noGuess = on;
    this.commit(d);
  }

  /** 清空战绩，保留昵称与设置 */
  resetStats(): void {
    const d = new StatsData();
    d.nickname = this.data.nickname;
    d.vibration = this.data.vibration;
    d.noGuess = this.data.noGuess;
    this.commit(d);
  }

  totalPlayed(d: StatsData): number {
    return d.beginner.played + d.intermediate.played + d.expert.played + d.custom.played + d.daily.played;
  }

  totalWon(d: StatsData): number {
    return d.beginner.won + d.intermediate.won + d.expert.won + d.custom.won + d.daily.won;
  }

  static modeStat(d: StatsData, mode: string): ModeStat {
    switch (mode) {
      case ModeKey.BEGINNER:
        return d.beginner;
      case ModeKey.INTERMEDIATE:
        return d.intermediate;
      case ModeKey.EXPERT:
        return d.expert;
      case ModeKey.DAILY:
        return d.daily;
      default:
        return d.custom;
    }
  }

  private static checkAchievements(d: StatsData, o: GameOutcome): Achievement[] {
    const gained: Achievement[] = [];
    const unlock = (id: string, cond: boolean) => {
      if (cond && !d.achievements.includes(id)) {
        d.achievements.push(id);
        const a = findAchievement(id);
        if (a !== undefined) {
          gained.push(a);
        }
      }
    };
    const total = d.beginner.played + d.intermediate.played + d.expert.played + d.custom.played + d.daily.played;
    unlock('played20', total >= 20);
    if (!o.won) {
      return gained;
    }
    unlock('first_win', true);
    unlock('speed_beginner', o.mode === ModeKey.BEGINNER && o.ms < 30000);
    unlock('speed_mid', o.mode === ModeKey.INTERMEDIATE && o.ms < 150000);
    unlock('expert_win', o.mode === ModeKey.EXPERT);
    unlock('pure_logic', o.mode === ModeKey.EXPERT && o.hintsUsed === 0);
    unlock('streak5', d.streak >= 5);
    unlock('daily', o.mode === ModeKey.DAILY);
    unlock('no_guess', o.noGuess && (o.mode === ModeKey.INTERMEDIATE || o.mode === ModeKey.EXPERT));
    return gained;
  }

  private cloneData(): StatsData {
    return StatsStore.normalize(JSON.parse(JSON.stringify(this.data)) as StatsData);
  }

  /** 补齐旧版本数据缺失的字段 */
  private static normalize(raw: StatsData): StatsData {
    const d = new StatsData();
    d.nickname = raw.nickname ?? d.nickname;
    d.exp = raw.exp ?? 0;
    d.streak = raw.streak ?? 0;
    d.maxStreak = raw.maxStreak ?? 0;
    d.beginner = raw.beginner ?? new ModeStat();
    d.intermediate = raw.intermediate ?? new ModeStat();
    d.expert = raw.expert ?? new ModeStat();
    d.custom = raw.custom ?? new ModeStat();
    d.daily = raw.daily ?? new ModeStat();
    d.dailyDate = raw.dailyDate ?? '';
    d.dailyBestMs = raw.dailyBestMs ?? 0;
    d.records = raw.records ?? [];
    d.achievements = raw.achievements ?? [];
    d.vibration = raw.vibration ?? true;
    d.noGuess = raw.noGuess ?? false;
    return d;
  }

  private commit(d: StatsData): void {
    this.data = d;
    if (this.pref === undefined) {
      return;
    }
    try {
      this.pref.putSync(DATA_KEY, JSON.stringify(d));
      this.pref.flush().catch((e: BusinessError) => {
        hilog.error(0x0000, 'StatsStore', 'flush failed: %{public}s', e.message);
      });
    } catch (e) {
      hilog.error(0x0000, 'StatsStore', 'save failed: %{public}s', JSON.stringify(e));
    }
  }
}
