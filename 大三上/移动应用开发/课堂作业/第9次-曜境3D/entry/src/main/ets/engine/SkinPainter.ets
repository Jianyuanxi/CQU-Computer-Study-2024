/**
 * 换肤：直接改写 PBR 材质的基础色、金属度和粗糙度，并在约半秒内平滑过渡。
 */
import { Geometry, MetallicRoughnessMaterial, Scene } from '@kit.ArkGraphics3D';
import { Paint, SKIN_TARGETS, SkinTarget, WatchSkin } from '../model/WatchSkin';
import { SceneUtil } from './SceneUtil';

export class SkinPainter {
  private materials: (MetallicRoughnessMaterial | null)[] = [];
  private current: Paint[] = [];
  private goal: Paint[] | null = null;

  /** 绑定场景；skin 为模型默认配色 */
  attach(scene: Scene, skin: WatchSkin): void {
    this.goal = null;
    this.current = skin.paints.map((paint: Paint) => paint.slice());
    this.materials = SKIN_TARGETS.map((item: SkinTarget) => {
      const node = SceneUtil.find(scene.root, item.node);
      return node ? (node as Geometry).mesh.subMeshes[item.subMesh].material as MetallicRoughnessMaterial : null;
    });
  }

  detach(): void {
    this.materials = [];
    this.goal = null;
  }

  paint(skin: WatchSkin): void {
    this.goal = skin.paints;
  }

  tick(dt: number): void {
    if (!this.goal) {
      return;
    }
    const k = 1 - Math.exp(-8 * dt);
    let rest = 0;
    for (let i = 0; i < this.current.length; i++) {
      for (let c = 0; c < this.current[i].length; c++) {
        const gap = this.goal[i][c] - this.current[i][c];
        this.current[i][c] += gap * k;
        rest = Math.max(rest, Math.abs(gap));
      }
      this.write(this.materials[i], this.current[i]);
    }
    if (rest < 0.004) {
      this.goal = null;
    }
  }

  /** baseColor 存颜色；material 的 y 通道是粗糙度、z 通道是金属度 */
  private write(material: MetallicRoughnessMaterial | null, paint: Paint): void {
    if (!material) {
      return;
    }
    material.baseColor.factor = { x: paint[0], y: paint[1], z: paint[2], w: 1 };
    material.material.factor = { x: 0, y: paint[4], z: paint[3], w: 0.04 };
  }
}
