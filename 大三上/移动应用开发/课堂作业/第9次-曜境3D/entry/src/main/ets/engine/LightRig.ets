/**
 * 灯光：主光、辅光、轮廓光三盏平行光，加上模型自带的萤火点光源。
 */
import { Color, Light, LightType, Scene, SceneResourceFactory } from '@kit.ArkGraphics3D';
import { SceneUtil } from './SceneUtil';

/** 一盏灯：俯仰角、偏航角、强度、红、绿、蓝 */
type LightSpec = number[];

export interface LightPreset {
  name: string;
  symbol: Resource;
  /** 主光、辅光、轮廓光 */
  specs: LightSpec[];
  /** 萤火点光源的强度倍数 */
  glow: number;
  /** 环境光强度，0 为没有环境光 */
  ambient: number;
}

export const LIGHT_PRESETS: LightPreset[] = [
  {
    name: '影棚', symbol: $r('sys.symbol.lightbulb_max'), glow: 1, ambient: 0.6,
    specs: [[-35, 35, 5, 1, 1, 1], [-10, -50, 2, 1, 1, 1], [-30, 170, 3, 1, 1, 1]]
  },
  {
    name: '暮光', symbol: $r('sys.symbol.sun_max'), glow: 2, ambient: 0.15,
    specs: [[-14, 62, 5.5, 1, 0.55, 0.25], [-20, -55, 1.2, 0.45, 0.6, 1], [-20, 175, 4, 1, 0.42, 0.2]]
  },
  {
    name: '暗夜', symbol: $r('sys.symbol.moon'), glow: 6, ambient: 0.08,
    specs: [[-50, 25, 1.6, 0.55, 0.7, 1], [-5, -70, 0.8, 0.4, 0.6, 1], [-25, 165, 4, 0.5, 0.7, 1]]
  }
];

export class LightRig {
  private scene: Scene | null = null;
  private lights: Light[] = [];
  private fireflies: Light[] = [];
  private fireflyBase: number[] = [];
  private preset: LightPreset = LIGHT_PRESETS[0];
  private brightness: number = 1;

  async attach(scene: Scene, factory: SceneResourceFactory): Promise<void> {
    this.scene = scene;
    this.lights = [];
    for (const name of ['key', 'fill', 'rim']) {
      const light = await factory.createLight({ name: name }, LightType.DIRECTIONAL);
      light.enabled = true;
      this.lights.push(light);
    }
    this.fireflies = [];
    for (const name of ['pointlight_firefly1', 'pointlight_firefly2']) {
      const node = SceneUtil.find(scene.root, name);
      if (node) {
        this.fireflies.push(node as Light);
      }
    }
    this.fireflyBase = this.fireflies.map((light: Light) => light.intensity);
    this.apply();
  }

  detach(): void {
    this.scene = null;
    this.lights = [];
    this.fireflies = [];
  }

  setPreset(preset: LightPreset): void {
    this.preset = preset;
    this.apply();
  }

  setBrightness(value: number): void {
    this.brightness = value;
    this.apply();
  }

  private apply(): void {
    const env = this.scene?.environment;
    if (env) {
      const a = this.preset.ambient * this.brightness;
      env.indirectDiffuseFactor = { x: a, y: a, z: a, w: 1 };
      env.indirectSpecularFactor = { x: a, y: a, z: a, w: 1 };
    }
    this.lights.forEach((light: Light, i: number) => {
      const spec = this.preset.specs[i];
      const color: Color = { r: spec[3], g: spec[4], b: spec[5], a: 1 };
      light.rotation = SceneUtil.euler(spec[0], spec[1]);
      light.intensity = spec[2] * this.brightness;
      light.color = color;
    });
    this.fireflies.forEach((light: Light, i: number) => {
      light.intensity = this.fireflyBase[i] * this.preset.glow * this.brightness;
    });
  }
}
