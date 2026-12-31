/**
 * 小方块预览（用于“暂存”和“下一个”）。
 */
import { Cell, getCells, PieceType } from '../model/Piece';
import { drawBlock } from '../view/BlockPainter';
import { Skin } from '../common/Theme';

@ComponentV2
export struct PiecePreview {
  /** 0 表示空 */
  @Param pieceType: number = 0;
  @Param skin: Skin = Skin.NEON;
  @Param sizeValue: number = 56;
  @Param dim: boolean = false;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;

  @Monitor('pieceType', 'skin', 'dim', 'sizeValue')
  onChange(): void {
    this.paint();
  }

  private paint(): void {
    if (!this.ready) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    const w: number = ctx.width;
    const h: number = ctx.height;
    ctx.clearRect(0, 0, w, h);
    if (this.pieceType === 0) {
      return;
    }
    const cells: Cell[] = getCells(this.pieceType as PieceType, 0);
    let minX: number = 9;
    let maxX: number = -1;
    let minY: number = 9;
    let maxY: number = -1;
    cells.forEach((c: Cell) => {
      minX = Math.min(minX, c.x);
      maxX = Math.max(maxX, c.x);
      minY = Math.min(minY, c.y);
      maxY = Math.max(maxY, c.y);
    });
    const cols: number = maxX - minX + 1;
    const rows: number = maxY - minY + 1;
    const s: number = Math.min(w / 4.4, h / 2.8);
    const ox: number = (w - cols * s) / 2;
    const oy: number = (h - rows * s) / 2;
    cells.forEach((c: Cell) => {
      drawBlock(ctx, ox + (c.x - minX) * s, oy + (c.y - minY) * s, s, this.pieceType, this.skin,
        this.dim ? 0.35 : 1, 0);
    });
  }

  build() {
    Canvas(this.ctx)
      .width(this.sizeValue)
      .height(this.sizeValue * 0.62)
      .onReady(() => {
        this.ready = true;
        this.paint();
      })
  }
}
