import { Cell, CellState, HintType } from '../model/Cell';

const NUMBER_COLORS: Resource[] = [
  $r('app.color.text_primary'), $r('app.color.num_1'), $r('app.color.num_2'), $r('app.color.num_3'),
  $r('app.color.num_4'), $r('app.color.num_5'), $r('app.color.num_6'), $r('app.color.num_7'), $r('app.color.num_8')
];

/**
 * 单个格子组件。单击翻开，长按插旗（二者互斥识别）。
 */
@ComponentV2
export struct CellView {
  @Require @Param cell: Cell;
  @Param cellSize: number = 32;
  @Event onTapCell: (index: number) => void = (index: number) => {};
  @Event onLongPressCell: (index: number) => void = (index: number) => {};

  private bgColor(): ResourceColor {
    if (this.cell.exploded) {
      return $r('app.color.cell_exploded');
    }
    return this.cell.state === CellState.REVEALED ? $r('app.color.cell_revealed') : $r('app.color.cell_hidden');
  }

  private label(): string {
    if (this.cell.state === CellState.FLAGGED) {
      return this.cell.wrongFlag ? '❌' : '🚩';
    }
    if (this.cell.state === CellState.REVEALED) {
      if (this.cell.isMine) {
        return '💣';
      }
      return this.cell.adjacent > 0 ? this.cell.adjacent.toString() : '';
    }
    return '';
  }

  private cellBorder(): BorderOptions {
    if (this.cell.hint === HintType.SAFE) {
      return { width: 2.5, color: $r('app.color.success') };
    }
    if (this.cell.hint === HintType.MINE) {
      return { width: 2.5, color: $r('app.color.danger') };
    }
    if (this.cell.state === CellState.REVEALED) {
      return { width: 0 };
    }
    // 未翻开格：底部加深，做出凸起的立体感
    return { width: { bottom: Math.max(2, this.cellSize * 0.08) }, color: { bottom: $r('app.color.cell_hidden_edge') } };
  }

  build() {
    Stack() {
      Text(this.label())
        .fontSize(this.cell.state === CellState.REVEALED && !this.cell.isMine ? this.cellSize * 0.58 : this.cellSize * 0.5)
        .fontWeight(FontWeight.Bolder)
        .fontColor(NUMBER_COLORS[Math.min(8, this.cell.adjacent)])
        .textAlign(TextAlign.Center)
    }
    .border(this.cellBorder())
    .backgroundColor(this.bgColor())
    .animation({ duration: 160, curve: Curve.EaseOut })
    .scale({ x: this.cell.state === CellState.FLAGGED ? 0.96 : 1, y: this.cell.state === CellState.FLAGGED ? 0.96 : 1 })
    .animation({ duration: 200, curve: Curve.Sharp })
    // 尺寸放在动画之后，缩放/自适应时立即生效，不参与隐式动画
    .width(this.cellSize)
    .height(this.cellSize)
    .borderRadius(Math.max(3, this.cellSize * 0.16))
    .gesture(
      GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ duration: 300 })
          .onAction(() => this.onLongPressCell(this.cell.index)),
        TapGesture()
          .onAction(() => this.onTapCell(this.cell.index))
      )
    )
  }
}
