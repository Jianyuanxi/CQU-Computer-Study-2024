/**
 * 子页面标题栏：返回按钮 + 标题。
 * 窗口为全屏布局，系统标题栏不会让开状态栏，所以自绘；由页面放在状态栏高度之下。
 */
import { TEXT_MAIN } from '../common/Theme';
import { GlassIconButton } from './GlassCard';

@ComponentV2
export struct PageHeader {
  @Param title: string = '';
  @Event onBack: () => void = () => {
  };

  build() {
    Row({ space: 12 }) {
      GlassIconButton({ icon: $r('app.media.ic_back'), onTap: () => this.onBack() })
      Text(this.title).fontSize(22).fontWeight(FontWeight.Medium).fontColor(TEXT_MAIN)
    }
    .width('100%')
    .height(56)
  }
}
