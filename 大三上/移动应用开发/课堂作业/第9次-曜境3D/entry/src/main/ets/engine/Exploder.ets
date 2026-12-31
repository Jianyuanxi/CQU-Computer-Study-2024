/**
 * 拆解动画：各部件沿设定方向移开或归位。
 */
import { Node, Scene, Vec3 } from '@kit.ArkGraphics3D';
import { PartOffset } from '../model/ModelInfo';
import { SceneUtil } from './SceneUtil';

interface Part {
  node: Node;
  origin: Vec3;
  offset: Vec3;
}

export class Exploder {
  private parts: Part[] = [];
  /** 0 为完整，1 为完全拆开 */
  private amount: number = 0;
  private goal: number = 0;

  attach(scene: Scene, offsets: PartOffset[]): void {
    this.parts = [];
    this.amount = 0;
    this.goal = 0;
    offsets.forEach((item: PartOffset) => {
      const node = SceneUtil.find(scene.root, item.node);
      if (node) {
        const p = node.position;
        this.parts.push({ node: node, origin: { x: p.x, y: p.y, z: p.z }, offset: item.offset });
      }
    });
  }

  detach(): void {
    this.parts = [];
  }

  setExploded(exploded: boolean): void {
    this.goal = exploded ? 1 : 0;
  }

  tick(dt: number): void {
    if (this.amount === this.goal) {
      return;
    }
    this.amount += (this.goal - this.amount) * (1 - Math.exp(-5 * dt));
    if (Math.abs(this.goal - this.amount) < 0.001) {
      this.amount = this.goal;
    }
    this.parts.forEach((part: Part) => {
      part.node.position = {
        x: part.origin.x + part.offset.x * this.amount,
        y: part.origin.y + part.offset.y * this.amount,
        z: part.origin.z + part.offset.z * this.amount
      };
    });
  }
}
