/**
 * 真实走时：每帧按系统时间转动时针、分针、秒针。
 */
import { Node, Scene } from '@kit.ArkGraphics3D';
import { SceneUtil } from './SceneUtil';

/** 模型里三根指针的初始角度（从 12 点起顺时针，度） */
const BASE_HOUR = 302.4;
const BASE_MINUTE = 50.1;
const BASE_SECOND = 0.7;

export class WatchClock {
  running: boolean = false;
  private hour: Node | null = null;
  private minute: Node | null = null;
  private second: Node | null = null;

  attach(scene: Scene): void {
    this.running = false;
    this.hour = SceneUtil.find(scene.root, 'Hand Hours');
    this.minute = SceneUtil.find(scene.root, 'Hand Minutes');
    this.second = SceneUtil.find(scene.root, 'Hand Seconds');
  }

  detach(): void {
    this.running = false;
    this.hour = null;
    this.minute = null;
    this.second = null;
  }

  /** 关闭走时，指针回到模型默认位置 */
  stop(): void {
    this.running = false;
    this.turn(this.hour, 0);
    this.turn(this.minute, 0);
    this.turn(this.second, 0);
  }

  tick(): void {
    if (!this.running) {
      return;
    }
    const now = new Date();
    const seconds = now.getSeconds() + now.getMilliseconds() / 1000;
    const minutes = now.getMinutes() + seconds / 60;
    const hours = now.getHours() % 12 + minutes / 60;
    this.turn(this.hour, hours * 30 - BASE_HOUR);
    this.turn(this.minute, minutes * 6 - BASE_MINUTE);
    this.turn(this.second, seconds * 6 - BASE_SECOND);
  }

  /** 绕指针自身 Y 轴转 degree 度 */
  private turn(hand: Node | null, degree: number): void {
    if (hand) {
      const half = degree * Math.PI / 360;
      hand.rotation = { x: 0, y: Math.sin(half), z: 0, w: Math.cos(half) };
    }
  }
}
