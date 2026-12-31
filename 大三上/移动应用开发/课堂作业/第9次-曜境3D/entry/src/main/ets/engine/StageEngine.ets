/**
 * 3D 舞台引擎：加载场景、创建相机，并统一驱动相机、动画、换肤、走时、拆解和灯光。
 */
import {
  Animation, Camera, EnvironmentBackgroundType, Scene, SceneResourceFactory, ToneMappingType
} from '@kit.ArkGraphics3D';
import { displaySync } from '@kit.ArkGraphics2D';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ModelInfo } from '../model/ModelInfo';
import { SKINS } from '../model/WatchSkin';
import { Exploder } from './Exploder';
import { LightRig } from './LightRig';
import { OrbitController } from './OrbitController';
import { SceneUtil } from './SceneUtil';
import { SkinPainter } from './SkinPainter';
import { WatchClock } from './WatchClock';

const DOMAIN = 0x3D01;
const TAG = 'StageEngine';
/** 场景为空时的最多尝试次数 */
const MAX_TRY = 4;

export class StageEngine {
  private scene: Scene | null = null;
  private camera: Camera | null = null;
  private animations: Animation[] = [];
  private playing: boolean = true;
  private sync: displaySync.DisplaySync | null = null;
  private lastStamp: number = 0;
  readonly orbit: OrbitController = new OrbitController();
  readonly painter: SkinPainter = new SkinPainter();
  readonly clock: WatchClock = new WatchClock();
  readonly exploder: Exploder = new Exploder();
  readonly lights: LightRig = new LightRig();
  /** 每帧回调，界面用来刷新放大倍数等读数 */
  onFrame?: () => void;

  /** 加载一个展品，返回 Component3D 需要的场景参数 */
  async load(info: ModelInfo): Promise<SceneOptions> {
    const scene = await this.loadScene(info);
    this.scene = scene;
    const factory = scene.getResourceFactory();
    scene.environment.backgroundType = EnvironmentBackgroundType.BACKGROUND_NONE;
    this.hideGlass(scene);
    await this.setupCamera(factory, info);
    await this.lights.attach(scene, factory);
    this.setupAnimations(scene);
    this.painter.attach(scene, SKINS[0]);
    this.clock.attach(scene);
    this.exploder.attach(scene, info.parts);
    return { scene: scene, modelType: ModelType.TEXTURE };
  }

  /** 释放当前场景 */
  release(): void {
    this.camera = null;
    this.animations = [];
    this.lights.detach();
    this.painter.detach();
    this.clock.detach();
    this.exploder.detach();
    this.scene?.destroy();
    this.scene = null;
  }

  /** 渲染环境未就绪时会得到只有根节点的空场景，这里检查节点数并重试 */
  private async loadScene(info: ModelInfo): Promise<Scene> {
    for (let i = 1; i <= MAX_TRY; i++) {
      const scene = await Scene.load(info.file);
      const count = SceneUtil.count(scene.root);
      hilog.info(DOMAIN, TAG, 'load %{public}s try=%{public}d nodes=%{public}d', info.id, i, count);
      if (count > 2) {
        return scene;
      }
      scene.destroy();
      await new Promise<void>((resolve: () => void) => setTimeout(resolve, 250));
    }
    throw new Error('模型内容为空');
  }

  /**
   * 表镜的透射效果会把表盘糊掉，需要藏起来。
   * 不能改它的 visible 或混合状态：首帧着色器编译期间改动，会随机让不透明部件也被按半透明绘制，
   * 所以只把它缩到看不见。
   */
  private hideGlass(scene: Scene): void {
    const glass = SceneUtil.find(scene.root, 'Glass Face');
    if (glass) {
      glass.scale = { x: 0.0001, y: 0.0001, z: 0.0001 };
    }
  }

  private async setupCamera(factory: SceneResourceFactory, info: ModelInfo): Promise<void> {
    const camera = await factory.createCamera({ name: 'stage_camera' });
    camera.enabled = true;
    camera.fov = 40 * Math.PI / 180;
    camera.nearPlane = 0.02;
    camera.farPlane = 200;
    camera.clearColor = { r: 0, g: 0, b: 0, a: 0 };
    camera.postProcess = {
      toneMapping: { type: ToneMappingType.ACES, exposure: 1 },
      vignette: { roundness: 0, intensity: 0 }
    };
    this.orbit.setHome(info.homeYaw, info.homePitch, info.distance, info.target);
    this.orbit.apply(camera);
    this.camera = camera;
  }

  /** 用 DisplaySync 按屏幕刷新率驱动每帧更新 */
  startLoop(): void {
    if (this.sync) {
      return;
    }
    this.sync = displaySync.create();
    this.sync.setExpectedFrameRateRange({ expected: 60, min: 30, max: 120 });
    this.sync.on('frame', (frame: displaySync.IntervalInfo) => {
      const dt = this.lastStamp > 0 ? Math.min((frame.timestamp - this.lastStamp) / 1e9, 0.1) : 0;
      this.lastStamp = frame.timestamp;
      this.tick(dt);
    });
    this.sync.start();
  }

  stopLoop(): void {
    this.sync?.stop();
    this.sync = null;
    this.lastStamp = 0;
  }

  private tick(dt: number): void {
    this.orbit.tick(dt);
    if (this.camera) {
      this.orbit.apply(this.camera);
      this.painter.tick(dt);
      this.clock.tick();
      this.exploder.tick(dt);
    }
    this.onFrame?.();
  }

  /** 启动模型自带动画，播完自动从头循环 */
  private setupAnimations(scene: Scene): void {
    this.animations = scene.animations;
    this.playing = true;
    this.animations.forEach((item: Animation) => {
      item.enabled = true;
      item.speed = 1;
      item.onFinished(() => {
        if (this.playing) {
          item.restart();
        }
      });
      item.start();
    });
  }

  setPlaying(playing: boolean): void {
    this.playing = playing;
    this.animations.forEach((item: Animation) => {
      if (playing) {
        item.start();
      } else {
        item.pause();
      }
    });
  }

  setSpeed(speed: number): void {
    this.animations.forEach((item: Animation) => {
      item.speed = speed;
    });
  }

  /** 跳到指定进度，value 取 0～1 */
  seek(value: number): void {
    this.animations.forEach((item: Animation) => item.seek(value));
  }

  /** 开关真实走时。自带动画也会转秒针，走时期间要停用 */
  setClock(running: boolean): void {
    this.setPlaying(false);
    this.animations.forEach((item: Animation) => {
      item.enabled = !running;
    });
    if (running) {
      this.clock.running = true;
    } else {
      this.clock.stop();
      this.setPlaying(true);
    }
  }

  progress(): number {
    return this.animations.length > 0 ? this.animations[0].progress : 0;
  }

  duration(): number {
    return this.animations.length > 0 ? this.animations[0].duration : 0;
  }
}
