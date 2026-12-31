@Component
export struct MarqueeText {
  @Prop @Watch('restartAnimation') text: string = '';
  @Prop @Watch('restartAnimation') fontSize: number = 48;
  @Prop @Watch('restartAnimation') speed: number = 120;
  @Prop @Watch('restartAnimation') textColor: string = '#FFFFFF';
  @Prop @Watch('restartAnimation') bgColor: string = '#000000';
  @Prop @Watch('restartAnimation') rightToLeft: boolean = true;
  @Prop @Watch('restartAnimation') bold: boolean = false;

  @State @Watch('restartAnimation') private containerW: number = 0;
  @State @Watch('restartAnimation') private textW: number = 0;
  @State private offsetX: number = 0;

  private restartTimer: number = -1;
  private launchTimer: number = -1;

  aboutToDisappear(): void {
    this.clearTimers();
  }

  private clearTimers(): void {
    if (this.restartTimer !== -1) {
      clearTimeout(this.restartTimer);
      this.restartTimer = -1;
    }
    if (this.launchTimer !== -1) {
      clearTimeout(this.launchTimer);
      this.launchTimer = -1;
    }
  }

  // 一次设置改动会连带触发多个 @Watch（属性变了 → 文本重新测量 → 宽度也变），
  // 这里做 50ms 防抖，避免动画被反复打断后停在屏幕外。
  private restartAnimation(): void {
    this.clearTimers();
    this.restartTimer = setTimeout((): void => {
      this.restartTimer = -1;
      this.startAnim();
    }, 50);
  }

  private startAnim(): void {
    if (this.text.length === 0 || this.containerW <= 0 || this.textW <= 0) {
      this.offsetX = 0;
      return;
    }

    const dist: number = this.containerW + this.textW;
    const duration: number = Math.max(300, dist / this.speed * 1000);
    const from: number = this.rightToLeft ? this.containerW : -this.textW;
    const to: number = this.rightToLeft ? -this.textW : this.containerW;

    // 复位与启动必须分属两帧：同一帧内提交起止值，ArkUI 会认为无需过渡而直接跳到终点。
    animateTo({ duration: 0 }, (): void => {
      this.offsetX = from;
    });
    this.launchTimer = setTimeout((): void => {
      this.launchTimer = -1;
      animateTo({
        duration: duration,
        curve: Curve.Linear,
        iterations: -1,
        playMode: PlayMode.Normal
      }, (): void => {
        this.offsetX = to;
      });
    }, 32);
  }

  build(): void {
    Stack() {
      Text(this.text.length > 0 ? this.text : '请输入内容')
        .fontSize(this.fontSize)
        .fontColor(this.textColor)
        .fontWeight(this.bold ? FontWeight.Bold : FontWeight.Normal)
        .maxLines(1)
        .translate({ x: this.offsetX })
        .onAreaChange((_oldValue: Area, newValue: Area): void => {
          this.textW = Number(newValue.width);
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bgColor)
    .clip(true)
    .onAreaChange((_oldValue: Area, newValue: Area): void => {
      this.containerW = Number(newValue.width);
    })
  }
}
