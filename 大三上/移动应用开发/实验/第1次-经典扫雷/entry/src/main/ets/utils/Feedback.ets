import { vibrator } from '@kit.SensorServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { StatsStore } from './StatsStore';

/** 触感反馈：翻开/插旗轻震，踩雷长震，胜利两段震动 */
export class Feedback {
  static tap(): void {
    Feedback.vibrate(15);
  }

  static flag(): void {
    Feedback.vibrate(35);
  }

  static explode(): void {
    Feedback.vibrate(400);
  }

  static win(): void {
    Feedback.vibrate(80);
    setTimeout(() => Feedback.vibrate(80), 180);
  }

  private static vibrate(duration: number): void {
    if (!StatsStore.instance.data.vibration) {
      return;
    }
    try {
      vibrator.startVibration({ type: 'time', duration: duration }, { id: 0, usage: 'touch' })
        .catch((e: BusinessError) => {
          console.warn(`vibrate failed: ${e.code}`);
        });
    } catch (e) {
      console.warn('vibrate not supported');
    }
  }
}
