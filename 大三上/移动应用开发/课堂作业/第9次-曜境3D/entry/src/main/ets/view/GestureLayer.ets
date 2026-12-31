import { OrbitController } from '../engine/OrbitController';

/**
 * 透明手势层：单指旋转、双指缩放、双击复位。
 */
@ComponentV2
export struct GestureLayer {
  @Require @Param orbit: OrbitController;
  private lastX: number = 0;
  private lastY: number = 0;
  private pinching: boolean = false;

  build() {
    Column()
      .width('100%')
      .height('100%')
      .gesture(GestureGroup(GestureMode.Parallel,
        PanGesture({ fingers: 1, distance: 3 })
          .onActionStart((e: GestureEvent) => {
            this.lastX = e.offsetX;
            this.lastY = e.offsetY;
            this.orbit.beginDrag();
          })
          .onActionUpdate((e: GestureEvent) => {
            if (!this.pinching) {
              this.orbit.drag(e.offsetX - this.lastX, e.offsetY - this.lastY);
            }
            this.lastX = e.offsetX;
            this.lastY = e.offsetY;
          })
          .onActionEnd((e: GestureEvent) => {
            this.orbit.endDrag(this.pinching ? 0 : e.velocityX, this.pinching ? 0 : e.velocityY);
          })
          .onActionCancel(() => this.orbit.endDrag(0, 0)),
        PinchGesture({ fingers: 2, distance: 3 })
          .onActionStart(() => {
            this.pinching = true;
            this.orbit.beginPinch();
          })
          .onActionUpdate((e: GestureEvent) => this.orbit.pinch(e.scale))
          .onActionEnd(() => {
            this.pinching = false;
          })
          .onActionCancel(() => {
            this.pinching = false;
          }),
        TapGesture({ count: 2 }).onAction(() => this.orbit.reset())
      ))
  }
}
