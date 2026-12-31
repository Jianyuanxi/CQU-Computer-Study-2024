/**
 * 单个洞口：土堆 + 洞口 + 弹出的地鼠 + 锤子与得分飘字
 */
import { curves } from '@kit.ArkUI';
import { Hole, HoleStatus, MoleKind } from '../model/GameEngine';

@ComponentV2
export struct HoleView {
  @Require @Param hole: Hole;
  @Param holeSize: number = 80;
  @Event onWhack: (id: number) => void = (id: number) => {};
  @Local pressed: boolean = false;

  private face(): string {
    if (this.hole.status === HoleStatus.HIT) {
      return this.hole.kind === MoleKind.BOMB ? '💥' : '😵';
    }
    switch (this.hole.kind) {
      case MoleKind.GOLDEN:
        return '🌟';
      case MoleKind.HELMET:
        return this.hole.hp > 1 ? '⛑️' : '🐹';
      case MoleKind.BOMB:
        return '💣';
      default:
        return '🐹';
    }
  }

  private glowColor(): string {
    if (this.hole.kind === MoleKind.GOLDEN) {
      return '#FFE082';
    }
    return this.hole.kind === MoleKind.BOMB ? '#FF8A80' : '#00000000';
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 土堆（外圈）
      Ellipse()
        .width(this.holeSize * 0.98)
        .height(this.holeSize * 0.42)
        .fill('#A1662F')
      // 洞口
      Ellipse()
        .width(this.holeSize * 0.78)
        .height(this.holeSize * 0.28)
        .fill('#2B1608')
        .margin({ bottom: this.holeSize * 0.08 })

      // 地鼠：弹簧曲线弹出，缩回时下沉淡出
      Text(this.face())
        .fontSize(this.holeSize * 0.56)
        .margin({ bottom: this.holeSize * 0.12 })
        .textShadow({ radius: 16, color: this.glowColor(), offsetX: 0, offsetY: 0 })
        .translate({ y: this.hole.status === HoleStatus.EMPTY ? this.holeSize * 0.3 : 0 })
        .opacity(this.hole.status === HoleStatus.EMPTY ? 0 : 1)
        .scale({
          x: this.hole.status === HoleStatus.HIT ? 1.15 : (this.hole.status === HoleStatus.EMPTY ? 0.6 : 1),
          y: this.hole.status === HoleStatus.HIT ? 0.8 : (this.hole.status === HoleStatus.EMPTY ? 0.6 : 1)
        })
        .animation({ curve: curves.springMotion(0.32, 0.55) })

      // 洞沿：挡住地鼠下半身，形成“钻出”效果
      Ellipse()
        .width(this.holeSize * 0.84)
        .height(this.holeSize * 0.13)
        .fill('#7B4A1E')
        .margin({ bottom: this.holeSize * 0.02 })

      // 锤子：击中瞬间出现并挥下
      if (this.hole.status === HoleStatus.HIT) {
        Text('🔨')
          .fontSize(this.holeSize * 0.42)
          .position({ x: this.holeSize * 0.5, y: this.holeSize * 0.02 })
          .rotate({ angle: -35 })
          .hitTestBehavior(HitTestMode.None)
          .transition(TransitionEffect.rotate({ angle: 40 }).combine(TransitionEffect.OPACITY)
            .animation({ duration: 120 }))
      }

      if (this.hole.popText !== '') {
        Text(this.hole.popText)
          .fontSize(this.holeSize * 0.24)
          .fontWeight(FontWeight.Bolder)
          .fontColor(this.hole.popText.startsWith('-') ? '#FF5252' : '#FFEB3B')
          .textShadow({ radius: 3, color: '#B0000000', offsetX: 1, offsetY: 2 })
          .position({ x: 0, y: -this.holeSize * 0.05 })
          .width(this.holeSize)
          .textAlign(TextAlign.Center)
          .hitTestBehavior(HitTestMode.None)
          .transition(TransitionEffect.translate({ y: this.holeSize * 0.2 }).combine(TransitionEffect.OPACITY)
            .animation({ duration: 200 }))
      }
    }
    .width(this.holeSize)
    .height(this.holeSize)
    .scale({ x: this.pressed ? 0.94 : 1, y: this.pressed ? 0.94 : 1 })
    .animation({ duration: 80 })
    .onTouch((e: TouchEvent) => {
      if (e.type === TouchType.Down) {
        this.pressed = true;
        this.onWhack(this.hole.id);   // 按下即判定，比 onClick 更跟手
      } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
  }
}
