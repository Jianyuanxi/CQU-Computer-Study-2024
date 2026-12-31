import { Node, Quaternion } from '@kit.ArkGraphics3D';

/**
 * 场景工具：按名字找节点、统计节点数、欧拉角转四元数。
 */
export class SceneUtil {
  /** 按名字递归查找节点 */
  static find(node: Node | null, name: string): Node | null {
    if (!node || node.name === name) {
      return node;
    }
    for (let i = 0; i < node.children.count(); i++) {
      const hit = SceneUtil.find(node.children.get(i), name);
      if (hit) {
        return hit;
      }
    }
    return null;
  }

  static count(node: Node | null): number {
    if (!node) {
      return 0;
    }
    let total = 1;
    for (let i = 0; i < node.children.count(); i++) {
      total += SceneUtil.count(node.children.get(i));
    }
    return total;
  }

  /** 由俯仰角、偏航角（度）得到四元数：先绕 X 俯仰，再绕 Y 偏航 */
  static euler(pitchDeg: number, yawDeg: number): Quaternion {
    const p = pitchDeg * Math.PI / 360;
    const y = yawDeg * Math.PI / 360;
    return {
      x: Math.cos(y) * Math.sin(p),
      y: Math.sin(y) * Math.cos(p),
      z: -Math.sin(y) * Math.sin(p),
      w: Math.cos(y) * Math.cos(p)
    };
  }
}
