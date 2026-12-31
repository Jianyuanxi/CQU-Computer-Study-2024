/**
 * 触感反馈（振动）：落地轻震、消行中震、四行/通关重震。
 * 需要 ohos.permission.VIBRATE（已在 module.json5 声明）。
 */
import { vibrator } from '@kit.SensorServiceKit';
import { SaveService } from './SaveService';

export class Haptics {
  private static vibrate(ms: number): void {
    if (!SaveService.settings.vibrate) {
      return;
    }
    const effect: vibrator.VibrateTime = { type: 'time', duration: ms };
    const attr: vibrator.VibrateAttribute = { id: 0, usage: 'touch' };
    try {
      vibrator.startVibration(effect, attr).catch(() => {
        // 设备无马达或模拟器不支持时静默忽略
      });
    } catch (e) {
      // 同上
    }
  }

  static light(): void {
    Haptics.vibrate(12);
  }

  static medium(): void {
    Haptics.vibrate(30);
  }

  static heavy(): void {
    Haptics.vibrate(60);
  }
}
