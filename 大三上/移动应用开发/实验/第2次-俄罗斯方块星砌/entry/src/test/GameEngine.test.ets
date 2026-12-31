import { describe, it, expect } from '@ohos/hypium';
import { BOARD_HEIGHT, BOARD_WIDTH, ENERGY_MAX, EventKind, GameEngine, GameEvent, GameSnapshot, GameStatus } from '../main/ets/model/GameEngine';
import { ActivePiece, CELL_CORE, getCells, PieceType } from '../main/ets/model/Piece';
import { findStage, StageConfig } from '../main/ets/model/Stages';

/** 把最底部第 row 行（0 为最底）填满，只留 holeX 一个空 */
function fillRow(e: GameEngine, row: number, holeX: number): void {
  const y: number = BOARD_HEIGHT - 1 - row;
  for (let x = 0; x < BOARD_WIDTH; x++) {
    e.board[y * BOARD_WIDTH + x] = x === holeX ? 0 : 8;
  }
}

export default function gameEngineTest() {
  describe('GameEngine', () => {
    it('sevenBagHasAllPieces', 0, () => {
      const e: GameEngine = new GameEngine(42, null);
      const seen: Set<number> = new Set<number>();
      // 前 7 块（当前 + 队列 + 之后抽取）必然 7 种各一
      seen.add((e.current as ActivePiece).type);
      for (let i = 0; i < 6; i++) {
        e.hardDrop();
        if (e.current !== null) {
          seen.add(e.current.type);
        }
      }
      expect(seen.size).assertEqual(7);
    });

    it('rotationsHaveFourCells', 0, () => {
      for (let t = 1; t <= 7; t++) {
        for (let r = 0; r < 4; r++) {
          expect(getCells(t as PieceType, r).length).assertEqual(4);
        }
      }
    });

    it('hardDropClearsLine', 0, () => {
      const e: GameEngine = new GameEngine(1, null);
      // 底行留出 0..3 四个空，放一根横置 I 正好填满
      const y: number = BOARD_HEIGHT - 1;
      for (let x = 4; x < BOARD_WIDTH; x++) {
        e.board[y * BOARD_WIDTH + x] = 8;
      }
      e.current = new ActivePiece(PieceType.I, 0, 0, 0);
      e.drainEvents();
      e.hardDrop();
      const events: GameEvent[] = e.drainEvents();
      const clear: GameEvent | undefined = events.find((ev: GameEvent) => ev.kind === EventKind.CLEAR);
      expect(clear !== undefined).assertTrue();
      expect(e.lines).assertEqual(1);
      // 消行后底行应为空
      for (let x = 0; x < BOARD_WIDTH; x++) {
        expect(e.getCell(x, y)).assertEqual(0);
      }
      expect(e.score > 100).assertTrue();
    });

    it('wallKickAtLeftEdge', 0, () => {
      const e: GameEngine = new GameEngine(3, null);
      // 竖直 I 贴左墙，旋转回横向时需要踢墙
      e.current = new ActivePiece(PieceType.I, 1, -2, 5);
      expect(e.fits(PieceType.I, 1, -2, 5)).assertTrue();
      expect(e.rotate(1)).assertTrue();
      const cells = (e.current as ActivePiece).absoluteCells();
      cells.forEach((c) => {
        expect(c.x >= 0).assertTrue();
      });
    });

    it('holdOncePerPiece', 0, () => {
      const e: GameEngine = new GameEngine(5, null);
      expect(e.holdPiece()).assertTrue();
      expect(e.holdPiece()).assertFalse();
      e.hardDrop();
      expect(e.holdPiece()).assertTrue();
    });

    it('gameOverWhenTopBlocked', 0, () => {
      const e: GameEngine = new GameEngine(7, null);
      for (let r = 0; r < BOARD_HEIGHT - 2; r++) {
        fillRow(e, r, r % BOARD_WIDTH);
      }
      for (let i = 0; i < 5 && e.status === GameStatus.PLAYING; i++) {
        e.hardDrop();
      }
      expect(e.status).assertEqual(GameStatus.LOST);
    });

    it('coreStageWinsWhenCoresCleared', 0, () => {
      const stage: StageConfig = findStage(2) as StageConfig;
      const e: GameEngine = new GameEngine(9, stage);
      expect(e.coresLeft()).assertEqual(stage.coreCount);
      // 直接清空星核模拟玩家消行，触发技能检查目标
      for (let i = 0; i < e.board.length; i++) {
        if (e.board[i] === CELL_CORE) {
          e.board[i] = 8;
        }
      }
      e.energy = ENERGY_MAX;
      e.useSkill();
      expect(e.status).assertEqual(GameStatus.WON);
    });

    it('snapshotRoundTrip', 0, () => {
      const e: GameEngine = new GameEngine(11, null);
      e.hardDrop();
      e.moveLeft();
      const json: string = JSON.stringify(e.snapshot());
      const e2: GameEngine = new GameEngine(99, null);
      e2.restore(JSON.parse(json) as GameSnapshot);
      expect(e2.score).assertEqual(e.score);
      expect(JSON.stringify(e2.board)).assertEqual(JSON.stringify(e.board));
      expect(e2.status).assertEqual(GameStatus.PAUSED);
      // 恢复后出块序列一致
      e2.resume();
      e.hardDrop();
      e2.hardDrop();
      expect((e2.current as ActivePiece).type).assertEqual((e.current as ActivePiece).type);
    });

    it('gravitySpeedsUpWithLevel', 0, () => {
      const e: GameEngine = new GameEngine(13, null);
      const slow: number = e.gravityInterval();
      e.level = 10;
      expect(e.gravityInterval() < slow).assertTrue();
    });
  });
}
