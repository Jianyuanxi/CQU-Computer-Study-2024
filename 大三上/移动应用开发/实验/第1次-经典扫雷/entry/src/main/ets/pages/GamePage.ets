import { SafeArea } from '../common/SafeArea';
import { GameConfig } from '../common/GameConfig';
import { AppRouter } from '../common/AppRouter';
import { TimeUtil } from '../common/TimeUtil';
import { Cell } from '../model/Cell';
import { GameViewModel } from '../viewmodel/GameViewModel';
import { CellView } from '../components/CellView';
import { PageBackground, TopBar } from '../components/PageBackground';
import { ResultPanel } from '../components/ResultPanel';

const CELL_GAP = 2;
const BOARD_PADDING = 8;
const MIN_ZOOM = 0.6;
const MAX_ZOOM = 2.2;

/** 顶部信息块：剩余雷数 / 计时 */
@ComponentV2
struct InfoBox {
  @Param icon: string = '';
  @Param value: string = '';
  @Param color: ResourceColor = Color.Black;

  build() {
    Row({ space: 6 }) {
      Text(this.icon).fontSize(18)
      Text(this.value)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontFamily('monospace')
        .fontColor(this.color)
    }
    .height(44)
    .padding({ left: 12, right: 12 })
    .borderRadius(14)
    .backgroundColor($r('app.color.card_soft'))
  }
}

/** 游戏页：状态栏 + 雷盘 + 操作栏 + 结算面板 */
@ComponentV2
export struct GamePage {
  @Require @Param config: GameConfig;
  @Local vm: GameViewModel = new GameViewModel(new GameConfig());
  @Local availWidth: number = 0;
  @Local availHeight: number = 0;
  @Local zoom: number = 1;
  private pinchStartZoom: number = 1;

  aboutToAppear(): void {
    this.vm = new GameViewModel(this.config);
  }

  aboutToDisappear(): void {
    this.vm.dispose();
  }

  /** 按可用区域自适应格子大小，再乘以缩放倍数 */
  get cellSize(): number {
    if (this.availWidth <= 0) {
      return 30;
    }
    const cols = this.config.cols;
    const rows = this.config.rows;
    const byW = (this.availWidth - BOARD_PADDING * 2 - CELL_GAP * (cols - 1)) / cols;
    const byH = (this.availHeight - BOARD_PADDING * 2 - CELL_GAP * (rows - 1)) / rows;
    const fit = Math.max(12, Math.min(44, Math.floor(Math.min(byW, byH))));
    return Math.floor(fit * this.zoom);
  }

  get boardWidth(): number {
    return this.config.cols * this.cellSize + (this.config.cols - 1) * CELL_GAP;
  }

  get boardHeight(): number {
    return this.config.rows * this.cellSize + (this.config.rows - 1) * CELL_GAP;
  }

  private toast(msg: string): void {
    if (msg.length > 0) {
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
    }
  }

  private setZoom(value: number): void {
    this.zoom = Math.min(MAX_ZOOM, Math.max(MIN_ZOOM, value));
  }

  @Builder
  StatusBar() {
    Row() {
      InfoBox({ icon: '💣', value: this.vm.engine.remainingMines.toString().padStart(3, '0'), color: $r('app.color.danger') })
      Blank()
      Button({ type: ButtonType.Circle }) {
        Text(this.vm.face).fontSize(30)
      }
      .width(54)
      .height(54)
      .backgroundColor($r('app.color.primary_soft'))
      .onClick(() => this.vm.newGame())
      Blank()
      InfoBox({ icon: '⏱', value: TimeUtil.formatClock(this.vm.elapsedMs), color: $r('app.color.primary') })
    }
    .width('100%')
    .padding(12)
    .borderRadius(20)
    .backgroundColor($r('app.color.card_bg'))
  }

  @Builder
  Board() {
    Scroll() {
      Scroll() {
        Column() {
          Grid() {
            ForEach(this.vm.engine.cells, (cell: Cell) => {
              GridItem() {
                CellView({
                  cell: cell,
                  cellSize: this.cellSize,
                  onTapCell: (index: number) => this.vm.onCellTap(index),
                  onLongPressCell: (index: number) => this.vm.onCellLongPress(index)
                })
              }
            }, (cell: Cell) => `${this.vm.gameId}_${cell.index}`)
          }
          .columnsTemplate('1fr '.repeat(this.config.cols).trim())
          .columnsGap(CELL_GAP)
          .rowsGap(CELL_GAP)
          .width(this.boardWidth)
          .height(this.boardHeight)
          .edgeEffect(EdgeEffect.None)
          .scrollBar(BarState.Off)
          .padding(0)
        }
        .padding(BOARD_PADDING)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .constraintSize({
          minWidth: this.availWidth,
          minHeight: this.availHeight
        })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
    }
    .scrollable(ScrollDirection.Vertical)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
    .width('100%')
    .height('100%')
  }

  @Builder
  ActionBar() {
    Row({ space: 6 }) {
      // 翻开 / 插旗 模式切换
      Row() {
        Text('⛏ 翻开')
          .fontSize(14)
          .fontColor(this.vm.flagMode ? $r('app.color.text_secondary') : Color.White)
          .backgroundColor(this.vm.flagMode ? Color.Transparent : $r('app.color.primary'))
          .borderRadius(18)
          .height(36)
          .padding({ left: 10, right: 10 })
          .onClick(() => {
            if (this.vm.flagMode) {
              this.vm.toggleFlagMode();
            }
          })
        Text('🚩 插旗')
          .fontSize(14)
          .fontColor(this.vm.flagMode ? Color.White : $r('app.color.text_secondary'))
          .backgroundColor(this.vm.flagMode ? $r('app.color.danger') : Color.Transparent)
          .borderRadius(18)
          .height(36)
          .padding({ left: 10, right: 10 })
          .onClick(() => {
            if (!this.vm.flagMode) {
              this.vm.toggleFlagMode();
            }
          })
      }
      .padding(4)
      .borderRadius(22)
      .backgroundColor($r('app.color.card_soft'))
      .animation({ duration: 200 })

      Blank()

      Button({ type: ButtonType.Circle }) {
        Text('－').fontSize(18).fontColor($r('app.color.text_primary'))
      }
      .width(34).height(34)
      .backgroundColor($r('app.color.card_soft'))
      .onClick(() => this.setZoom(this.zoom - 0.2))

      Button({ type: ButtonType.Circle }) {
        Text('＋').fontSize(18).fontColor($r('app.color.text_primary'))
      }
      .width(34).height(34)
      .backgroundColor($r('app.color.card_soft'))
      .onClick(() => this.setZoom(this.zoom + 0.2))

      Button() {
        Text(`💡 ${this.vm.hintsLeft}`).fontSize(15).fontColor(Color.White)
      }
      .height(40)
      .padding({ left: 10, right: 10 })
      .backgroundColor(this.vm.hintsLeft > 0 ? $r('app.color.warning') : $r('app.color.text_secondary'))
      .onClick(() => this.toast(this.vm.useHint()))
    }
    .width('100%')
    .padding(10)
    .borderRadius(20)
    .backgroundColor($r('app.color.card_bg'))
  }

  build() {
    NavDestination() {
      Stack() {
        PageBackground()

        Column({ space: 10 }) {
          TopBar({ title: `${this.config.label} · ${this.config.rows}×${this.config.cols}`, onBack: () => AppRouter.back() })

          Column({ space: 10 }) {
            this.StatusBar()

            Text(this.vm.tip)
              .fontSize(13)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: 4, right: 4 })
              .constraintSize({ minHeight: 36 })

            // 雷盘区域：支持双指缩放与滚动
            Stack() {
              // 拿到区域尺寸后再渲染雷盘，避免先按默认尺寸布局再跳变
              if (this.availWidth > 0) {
                this.Board()
              }
            }
            .layoutWeight(1)
            .width('100%')
            .borderRadius(20)
            .backgroundColor($r('app.color.board_bg'))
            .clip(true)
            .onAreaChange((_old: Area, area: Area) => {
              this.availWidth = Number(area.width);
              this.availHeight = Number(area.height);
            })
            .parallelGesture(
              PinchGesture()
                .onActionStart(() => {
                  this.pinchStartZoom = this.zoom;
                })
                .onActionUpdate((event: GestureEvent) => {
                  this.setZoom(this.pinchStartZoom * event.scale);
                })
            )

            this.ActionBar()

            if (this.vm.isOver && !this.vm.showResult && this.vm.result !== undefined) {
              Button(this.vm.result.won ? '查看结算' : '查看结算 / 再来一局')
                .width('100%')
                .height(44)
                .backgroundColor($r('app.color.primary'))
                .onClick(() => this.vm.openResult())
            }
          }
          .layoutWeight(1)
          .padding({ left: 16, right: 16, bottom: 12 + SafeArea.instance.bottom })
        }
        .width('100%')
        .height('100%')

        if (this.vm.showResult && this.vm.result !== undefined) {
          ResultPanel({
            result: this.vm.result,
            modeLabel: this.config.label,
            onReplay: () => this.vm.newGame(),
            onHome: () => AppRouter.back(),
            onViewBoard: () => this.vm.closeResult()
          })
            .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 200 }))
              .animation({ duration: 300, curve: Curve.EaseOut }))
        }
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .onShown(() => this.vm.resume())
    .onHidden(() => this.vm.pause())
  }
}
