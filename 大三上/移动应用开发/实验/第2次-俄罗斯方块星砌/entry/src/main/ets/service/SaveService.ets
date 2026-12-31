/**
 * 存档服务（用户首选项 Preferences）：
 * - 设置：皮肤、振动、落点虚影
 * - 断点续玩：游戏中途退出时保存的引擎快照
 * - 关卡进度：每关最高星级、最高分
 * - 无尽模式最高分
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GameSnapshot } from '../model/GameEngine';
import { Skin } from '../common/Theme';

const STORE_NAME: string = 'xingqi_store';
const KEY_SKIN: string = 'skin';
const KEY_VIBRATE: string = 'vibrate';
const KEY_GHOST: string = 'ghost';
const KEY_SAVE: string = 'savedGame';
const KEY_STARS: string = 'stageStars';
const KEY_BEST: string = 'stageBest';
const KEY_ENDLESS_BEST: string = 'endlessBest';

/** 全局设置，@ObservedV2 + @Trace 让界面随设置自动刷新 */
@ObservedV2
export class GameSettings {
  @Trace skin: Skin = Skin.NEON;
  @Trace vibrate: boolean = true;
  @Trace ghost: boolean = true;
}

/** 首页需要实时显示的状态 */
@ObservedV2
export class AppState {
  @Trace hasSave: boolean = false;
  @Trace totalStars: number = 0;
  @Trace endlessBest: number = 0;
}

export class SaveService {
  static settings: GameSettings = new GameSettings();
  static state: AppState = new AppState();
  private static store: preferences.Preferences | null = null;
  /** 关卡星级（下标 = 关卡 id） */
  private static stars: number[] = [];
  private static best: number[] = [];

  /** 在 Ability 启动时调用 */
  static init(context: common.Context): void {
    try {
      SaveService.store = preferences.getPreferencesSync(context, { name: STORE_NAME } as preferences.Options);
      const s: preferences.Preferences = SaveService.store;
      SaveService.settings.skin = s.getSync(KEY_SKIN, Skin.NEON) as number;
      SaveService.settings.vibrate = s.getSync(KEY_VIBRATE, true) as boolean;
      SaveService.settings.ghost = s.getSync(KEY_GHOST, true) as boolean;
      SaveService.stars = JSON.parse(s.getSync(KEY_STARS, '[]') as string) as number[];
      SaveService.best = JSON.parse(s.getSync(KEY_BEST, '[]') as string) as number[];
      SaveService.refreshState();
    } catch (e) {
      hilog.error(0x0000, 'Save', 'init failed: %{public}s', JSON.stringify(e));
    }
  }

  private static put(key: string, value: preferences.ValueType): void {
    if (SaveService.store === null) {
      return;
    }
    SaveService.store.putSync(key, value);
    if (key !== KEY_SKIN && key !== KEY_VIBRATE && key !== KEY_GHOST) {
      SaveService.refreshState();
    }
    // 异步落盘，不阻塞界面
    SaveService.store.flush().catch((e: Error) => {
      hilog.error(0x0000, 'Save', 'flush failed: %{public}s', e.message);
    });
  }

  /** 同步首页状态 */
  static refreshState(): void {
    SaveService.state.hasSave = SaveService.hasSavedGame();
    SaveService.state.totalStars = SaveService.totalStars();
    SaveService.state.endlessBest = SaveService.endlessBest();
  }

  static saveSettings(): void {
    SaveService.put(KEY_SKIN, SaveService.settings.skin);
    SaveService.put(KEY_VIBRATE, SaveService.settings.vibrate);
    SaveService.put(KEY_GHOST, SaveService.settings.ghost);
  }

  // ---------- 断点续玩 ----------

  static saveGame(s: GameSnapshot): void {
    SaveService.put(KEY_SAVE, JSON.stringify(s));
  }

  static loadGame(): GameSnapshot | null {
    if (SaveService.store === null) {
      return null;
    }
    const raw: string = SaveService.store.getSync(KEY_SAVE, '') as string;
    if (raw.length === 0) {
      return null;
    }
    try {
      return JSON.parse(raw) as GameSnapshot;
    } catch (e) {
      return null;
    }
  }

  static hasSavedGame(): boolean {
    return SaveService.loadGame() !== null;
  }

  static clearGame(): void {
    SaveService.put(KEY_SAVE, '');
  }

  // ---------- 关卡进度 ----------

  static starsOf(stageId: number): number {
    return SaveService.stars[stageId] ?? 0;
  }

  static bestOf(stageId: number): number {
    return SaveService.best[stageId] ?? 0;
  }

  /** 第 1 关总是解锁；其余关需前一关至少 1 星 */
  static isUnlocked(stageId: number): boolean {
    return stageId <= 1 || SaveService.starsOf(stageId - 1) > 0;
  }

  static totalStars(): number {
    let n: number = 0;
    SaveService.stars.forEach((v: number) => {
      n += v ?? 0;
    });
    return n;
  }

  /** 记录通关结果，只保留更好的成绩 */
  static recordStage(stageId: number, stars: number, score: number): void {
    while (SaveService.stars.length <= stageId) {
      SaveService.stars.push(0);
      SaveService.best.push(0);
    }
    SaveService.stars[stageId] = Math.max(SaveService.stars[stageId], stars);
    SaveService.best[stageId] = Math.max(SaveService.best[stageId], score);
    SaveService.put(KEY_STARS, JSON.stringify(SaveService.stars));
    SaveService.put(KEY_BEST, JSON.stringify(SaveService.best));
  }

  static resetProgress(): void {
    SaveService.stars = [];
    SaveService.best = [];
    SaveService.put(KEY_STARS, '[]');
    SaveService.put(KEY_BEST, '[]');
    SaveService.put(KEY_ENDLESS_BEST, 0);
    SaveService.clearGame();
  }

  // ---------- 无尽模式 ----------

  static endlessBest(): number {
    if (SaveService.store === null) {
      return 0;
    }
    return SaveService.store.getSync(KEY_ENDLESS_BEST, 0) as number;
  }

  static recordEndless(score: number): boolean {
    if (score > SaveService.endlessBest()) {
      SaveService.put(KEY_ENDLESS_BEST, score);
      return true;
    }
    return false;
  }
}
