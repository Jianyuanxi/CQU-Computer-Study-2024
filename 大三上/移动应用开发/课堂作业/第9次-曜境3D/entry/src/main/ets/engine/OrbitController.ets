/**
 * 轨道相机控制器：相机沿球面环绕展品，负责旋转、缩放、惯性、自转和平滑复位。
 * 只做数学计算，不依赖界面；每帧调用一次 tick，再把结果写给相机。
 */
import { Camera, Vec3 } from '@kit.ArkGraphics3D';
import { SceneUtil } from './SceneUtil';

/** 手指滑动 1vp 对应的角度 */
const DEG_PER_VP = 0.38;
/** 俯仰角上限，避免翻过头顶 */
const MAX_PITCH = 85;
/** 自转速度，度/秒 */
const SPIN_SPEED = 24;
/** 惯性每秒衰减系数，越大停得越快 */
const DAMPING = 4;
/** 画面上移量（相对距离），给底部面板让位 */
const LIFT = 0.1;

export class OrbitController {
  /** 偏航角、俯仰角（度）与距离 */
  yaw: number = 0;
  pitch: number = 0;
  distance: number = 10;
  /** 自转开关 */
  spinning: boolean = true;
  private target: Vec3 = { x: 0, y: 0, z: 0 };
  private homeYaw: number = 0;
  private homePitch: number = 0;
  private homeDistance: number = 10;
  private velocityYaw: number = 0;
  private velocityPitch: number = 0;
  private dragging: boolean = false;
  private pinchBase: number = 10;
  /** 非空时正在平滑飞向目标角度 */
  private flight: number[] | null = null;

  /** 设定展品的初始视角 */
  setHome(yaw: number, pitch: number, distance: number, target: Vec3): void {
    this.homeYaw = yaw;
    this.homePitch = pitch;
    this.homeDistance = distance;
    this.target = target;
    this.yaw = yaw;
    this.pitch = pitch;
    this.distance = distance * 1.6; // 入场时由远及近
    this.velocityYaw = 0;
    this.velocityPitch = 0;
    this.flyTo(yaw, pitch, distance);
  }

  /** 当前放大倍数 */
  zoom(): number {
    return this.homeDistance / this.distance;
  }

  beginDrag(): void {
    this.dragging = true;
    this.flight = null;
    this.velocityYaw = 0;
    this.velocityPitch = 0;
  }

  /** 单指拖动：dx、dy 为这一次事件的增量（vp） */
  drag(dx: number, dy: number): void {
    this.yaw -= dx * DEG_PER_VP;
    this.pitch = this.clampPitch(this.pitch - dy * DEG_PER_VP);
  }

  /** 松手：用手指速度（vp/秒）作为惯性初速度 */
  endDrag(vx: number, vy: number): void {
    this.dragging = false;
    this.velocityYaw = Math.max(-720, Math.min(720, -vx * DEG_PER_VP));
    this.velocityPitch = Math.max(-720, Math.min(720, -vy * DEG_PER_VP));
  }

  beginPinch(): void {
    this.flight = null;
    this.pinchBase = this.distance;
  }

  /** 双指捏合：scale 是相对捏合开始时的比例 */
  pinch(scale: number): void {
    const next = this.pinchBase / Math.max(scale, 0.05);
    this.distance = Math.max(this.homeDistance * 0.4, Math.min(this.homeDistance * 2.5, next));
  }

  /** 双击复位 */
  reset(): void {
    this.velocityYaw = 0;
    this.velocityPitch = 0;
    this.flyTo(this.homeYaw, this.homePitch, this.homeDistance);
  }

  /** 平滑飞到指定视角，偏航角走最近的一圈 */
  flyTo(yaw: number, pitch: number, distance: number): void {
    const turns = Math.round((this.yaw - yaw) / 360);
    this.flight = [yaw + turns * 360, pitch, distance];
  }

  /** 每帧推进 dt 秒 */
  tick(dt: number): void {
    if (this.flight) {
      const k = 1 - Math.exp(-5 * dt);
      this.yaw += (this.flight[0] - this.yaw) * k;
      this.pitch += (this.flight[1] - this.pitch) * k;
      this.distance += (this.flight[2] - this.distance) * k;
      if (Math.abs(this.flight[0] - this.yaw) < 0.1 && Math.abs(this.flight[1] - this.pitch) < 0.1 &&
        Math.abs(this.flight[2] - this.distance) < this.homeDistance * 0.002) {
        this.flight = null;
      }
      return;
    }
    if (this.dragging) {
      return;
    }
    this.yaw += this.velocityYaw * dt;
    this.pitch = this.clampPitch(this.pitch + this.velocityPitch * dt);
    const decay = Math.exp(-DAMPING * dt);
    this.velocityYaw *= decay;
    this.velocityPitch *= decay;
    if (this.spinning) {
      this.yaw += SPIN_SPEED * dt;
    }
  }

  /** 球坐标换算成相机的位置和朝向 */
  apply(camera: Camera): void {
    const yaw = this.yaw * Math.PI / 180;
    const pitch = this.pitch * Math.PI / 180;
    const lift = this.distance * LIFT;
    // 相机沿自身“上”方向下移 lift，展品在画面里就上移
    camera.position = {
      x: this.target.x + this.distance * Math.sin(yaw) * Math.cos(pitch) - lift * Math.sin(yaw) * Math.sin(pitch),
      y: this.target.y - this.distance * Math.sin(pitch) - lift * Math.cos(pitch),
      z: this.target.z + this.distance * Math.cos(yaw) * Math.cos(pitch) - lift * Math.cos(yaw) * Math.sin(pitch)
    };
    camera.rotation = SceneUtil.euler(this.pitch, this.yaw);
  }

  private clampPitch(value: number): number {
    return Math.max(-MAX_PITCH, Math.min(MAX_PITCH, value));
  }
}
