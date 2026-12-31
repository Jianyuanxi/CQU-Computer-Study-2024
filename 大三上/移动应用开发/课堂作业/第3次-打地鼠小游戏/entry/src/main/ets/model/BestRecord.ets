/**
 * 最高分记录：通过 PersistenceV2 自动持久化到磁盘，重启 App 后仍然保留
 */
import { PersistenceV2 } from '@kit.ArkUI';
import { Difficulty } from './GameConfig';

@ObservedV2
export class BestRecord {
  @Trace easy: number = 0;
  @Trace normal: number = 0;
  @Trace hard: number = 0;
  @Trace games: number = 0;

  get(d: Difficulty): number {
    if (d === Difficulty.EASY) {
      return this.easy;
    }
    return d === Difficulty.HARD ? this.hard : this.normal;
  }

  /** 记录一局成绩，返回是否刷新纪录 */
  submit(d: Difficulty, score: number): boolean {
    this.games++;
    if (score <= this.get(d)) {
      return false;
    }
    if (d === Difficulty.EASY) {
      this.easy = score;
    } else if (d === Difficulty.HARD) {
      this.hard = score;
    } else {
      this.normal = score;
    }
    return true;
  }
}

export function loadBestRecord(): BestRecord {
  return PersistenceV2.connect(BestRecord, () => new BestRecord())!;
}
