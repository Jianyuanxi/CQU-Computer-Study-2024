import { describe, it, expect } from '@ohos/hypium';
import { Difficulty, levelForScore } from '../main/ets/model/GameConfig';
import { GameEngine, HoleStatus, MoleKind } from '../main/ets/model/GameEngine';

/** 固定随机数，让出洞位置和类型可预测 */
function fixedRand(): number {
  return 0.99;
}

export default function localUnitTest() {
  describe('gameEngine', () => {
    it('levelByScore', 0, () => {
      expect(levelForScore(0).level).assertEqual(1);
      expect(levelForScore(250).grid).assertEqual(4);
      expect(levelForScore(5000).level).assertEqual(6);
    });

    it('spawnAndWhack', 0, () => {
      const e = new GameEngine(fixedRand);
      e.start(Difficulty.NORMAL);
      e.tick(700);
      const idx = e.holes.findIndex(h => h.status === HoleStatus.UP);
      expect(idx >= 0).assertTrue();
      expect(e.holes[idx].kind).assertEqual(MoleKind.NORMAL);
      const r = e.whack(idx);
      expect(r.gained).assertEqual(10);
      expect(e.score).assertEqual(10);
      expect(e.combo).assertEqual(1);
    });

    it('missResetsCombo', 0, () => {
      const e = new GameEngine(fixedRand);
      e.start(Difficulty.NORMAL);
      e.whack(0);
      expect(e.misses).assertEqual(1);
      expect(e.combo).assertEqual(0);
    });

    it('timeUpEndsGame', 0, () => {
      const e = new GameEngine(fixedRand);
      e.start(Difficulty.EASY);
      for (let i = 0; i < 70; i++) {
        e.tick(1000);
      }
      expect(e.over).assertTrue();
    });
  });
}
