import { image } from '@kit.ImageKit';
import { effectKit } from '@kit.ArkGraphics2D';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { LengthMetricsUnit } from '@kit.ArkUI';

// 解码时把长边限制在 2048 像素，避免大图编辑卡顿、占内存
const MAX_SIDE: number = 2048;

export class ImageUtil {
  /** 从 uri（相册、相机、其他应用分享）读取 PixelMap */
  static async loadPixelMap(uri: string): Promise<image.PixelMap> {
    const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const source = image.createImageSource(file.fd);
      const info = await source.getImageInfo();
      let w = info.size.width;
      let h = info.size.height;
      const scale = Math.min(1, MAX_SIDE / Math.max(w, h));
      w = Math.round(w * scale);
      h = Math.round(h * scale);
      const pm = await source.createPixelMap({
        desiredSize: { width: w, height: h },
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
        editable: true
      });
      await source.release();
      return pm;
    } finally {
      fileIo.closeSync(file);
    }
  }

  /** 复制一份，编辑操作都在副本上进行，原图留给撤销 */
  static async copy(pm: image.PixelMap): Promise<image.PixelMap> {
    return await pm.clone();
  }

  /** 4x5 颜色矩阵滤镜（effectKit 原生实现，速度快） */
  static async colorMatrix(pm: image.PixelMap, matrix: number[]): Promise<image.PixelMap> {
    const src = await pm.clone();
    const filter = effectKit.createEffect(src);
    const out = await filter.setColorMatrix(matrix).getEffectPixelMap();
    return out;
  }

  static async blur(pm: image.PixelMap, radius: number): Promise<image.PixelMap> {
    const src = await pm.clone();
    return await effectKit.createEffect(src).blur(radius).getEffectPixelMap();
  }

  /** 按宽高比居中裁剪，ratio<=0 表示不裁 */
  static async cropRatio(pm: image.PixelMap, ratio: number): Promise<image.PixelMap> {
    const out = await pm.clone();
    if (ratio <= 0) {
      return out;
    }
    const info = await out.getImageInfo();
    const w = info.size.width;
    const h = info.size.height;
    let cw = w;
    let ch = Math.round(w / ratio);
    if (ch > h) {
      ch = h;
      cw = Math.round(h * ratio);
    }
    const x = Math.floor((w - cw) / 2);
    const y = Math.floor((h - ch) / 2);
    await out.crop({ x: x, y: y, size: { width: cw, height: ch } });
    return out;
  }

  static async rotate(pm: image.PixelMap, angle: number): Promise<image.PixelMap> {
    const out = await pm.clone();
    await out.rotate(angle);
    return out;
  }

  static async flip(pm: image.PixelMap, horizontal: boolean): Promise<image.PixelMap> {
    const out = await pm.clone();
    await out.flip(horizontal, !horizontal);
    return out;
  }

  /**
   * 在图片上叠加绘制（涂鸦、文字、水印）。OffscreenCanvas 用 PX 单位，保证和原图像素 1:1。
   */
  static async drawOver(pm: image.PixelMap,
    painter: (ctx: OffscreenCanvasRenderingContext2D, w: number, h: number) => void): Promise<image.PixelMap> {
    const info = await pm.getImageInfo();
    const w = info.size.width;
    const h = info.size.height;
    const off = new OffscreenCanvas(w, h, LengthMetricsUnit.PX);
    const ctx = off.getContext('2d');
    ctx.drawImage(pm, 0, 0, w, h);
    painter(ctx, w, h);
    return ctx.getPixelMap(0, 0, w, h);
  }

  /** 保存一份到应用私有目录，作为「作品」 */
  static async saveWork(ctx: common.Context, pm: image.PixelMap): Promise<string> {
    const dir = `${ctx.filesDir}/works`;
    if (!fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir);
    }
    const path = `${dir}/${Date.now()}.jpg`;
    const data = await ImageUtil.encode(pm);
    const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
    fileIo.writeSync(file.fd, data);
    fileIo.closeSync(file);
    return path;
  }

  static listWorks(ctx: common.Context): string[] {
    const dir = `${ctx.filesDir}/works`;
    if (!fileIo.accessSync(dir)) {
      return [];
    }
    const names = fileIo.listFileSync(dir).filter((n: string) => n.endsWith('.jpg'));
    names.sort((a: string, b: string) => b.localeCompare(a));
    return names.map((n: string) => `${dir}/${n}`);
  }

  /** 九宫格切图：先居中裁成正方形，再切 3x3 */
  static async splitNine(pm: image.PixelMap): Promise<image.PixelMap[]> {
    const square = await ImageUtil.cropRatio(pm, 1);
    const info = await square.getImageInfo();
    const cell = Math.floor(info.size.width / 3);
    const result: image.PixelMap[] = [];
    for (let r = 0; r < 3; r++) {
      for (let c = 0; c < 3; c++) {
        const piece = await square.clone();
        await piece.crop({ x: c * cell, y: r * cell, size: { width: cell, height: cell } });
        result.push(piece);
      }
    }
    square.release();
    return result;
  }

  /** 编码成 jpg 字节 */
  static async encode(pm: image.PixelMap): Promise<ArrayBuffer> {
    // JPEG 没有透明通道：带透明的 PNG 直接编码会变黑底，先铺白底
    const info = await pm.getImageInfo();
    const w = info.size.width;
    const h = info.size.height;
    const off = new OffscreenCanvas(w, h, LengthMetricsUnit.PX);
    const ctx = off.getContext('2d');
    ctx.fillStyle = '#FFFFFF';
    ctx.fillRect(0, 0, w, h);
    ctx.drawImage(pm, 0, 0, w, h);
    const flat = ctx.getPixelMap(0, 0, w, h);
    const packer = image.createImagePacker();
    const data = await packer.packToData(flat, { format: 'image/jpeg', quality: 95 });
    flat.release();
    await packer.release();
    return data;
  }

  /** 写到应用缓存目录，返回沙箱路径（分享用） */
  static async saveToCache(ctx: common.Context, pm: image.PixelMap, name: string): Promise<string> {
    const path = `${ctx.cacheDir}/${name}.jpg`;
    const data = await ImageUtil.encode(pm);
    const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    fileIo.writeSync(file.fd, data);
    fileIo.closeSync(file);
    return path;
  }

  /** 保存到系统相册：需在 SaveButton 点击授权后调用 */
  static async saveToAlbum(ctx: common.Context, pm: image.PixelMap): Promise<void> {
    const helper = photoAccessHelper.getPhotoAccessHelper(ctx);
    const uri = await helper.createAsset(photoAccessHelper.PhotoType.IMAGE, 'jpg');
    const data = await ImageUtil.encode(pm);
    const file = fileIo.openSync(uri, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
    fileIo.writeSync(file.fd, data);
    fileIo.closeSync(file);
  }

  /** 拉起系统分享面板，支持一次分享多张 */
  static async share(ctx: common.UIAbilityContext, paths: string[]): Promise<void> {
    if (paths.length === 0) {
      return;
    }
    const first: systemShare.SharedRecord = {
      utd: uniformTypeDescriptor.UniformDataType.JPEG,
      uri: fileUri.getUriFromPath(paths[0])
    };
    const data = new systemShare.SharedData(first);
    for (let i = 1; i < paths.length; i++) {
      data.addRecord({
        utd: uniformTypeDescriptor.UniformDataType.JPEG,
        uri: fileUri.getUriFromPath(paths[i])
      });
    }
    const controller = new systemShare.ShareController(data);
    await controller.show(ctx, {
      previewMode: systemShare.SharePreviewMode.DETAIL,
      selectionMode: systemShare.SelectionMode.BATCH
    });
  }
}

/** 常用颜色矩阵 */
export class Matrices {
  static readonly ORIGINAL: number[] = [
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 1, 0
  ];
  static readonly GRAY: number[] = [
    0.299, 0.587, 0.114, 0, 0,
    0.299, 0.587, 0.114, 0, 0,
    0.299, 0.587, 0.114, 0, 0,
    0, 0, 0, 1, 0
  ];
  static readonly VINTAGE: number[] = [
    0.393, 0.769, 0.189, 0, 0,
    0.349, 0.686, 0.168, 0, 0,
    0.272, 0.534, 0.131, 0, 0,
    0, 0, 0, 1, 0
  ];
  static readonly COOL: number[] = [
    0.9, 0, 0, 0, 0,
    0, 1.0, 0, 0, 0.02,
    0, 0, 1.2, 0, 0.06,
    0, 0, 0, 1, 0
  ];
  static readonly WARM: number[] = [
    1.2, 0, 0, 0, 0.06,
    0, 1.05, 0, 0, 0.02,
    0, 0, 0.85, 0, 0,
    0, 0, 0, 1, 0
  ];
  static readonly INVERT: number[] = [
    -1, 0, 0, 0, 1,
    0, -1, 0, 0, 1,
    0, 0, -1, 0, 1,
    0, 0, 0, 1, 0
  ];
  static readonly FILM: number[] = [
    1.1, 0.05, 0, 0, -0.03,
    0, 1.0, 0.05, 0, -0.02,
    0, 0.05, 0.9, 0, 0.04,
    0, 0, 0, 1, 0
  ];

  /**
   * 由亮度(-1~1)、对比度(0~2)、饱和度(0~2) 合成一个矩阵。
   * effectKit 矩阵的偏移量按 0~1 归一化。
   */
  static adjust(brightness: number, contrast: number, saturation: number): number[] {
    const lr = 0.2126;
    const lg = 0.7152;
    const lb = 0.0722;
    const s = saturation;
    const sr = (1 - s) * lr;
    const sg = (1 - s) * lg;
    const sb = (1 - s) * lb;
    const c = contrast;
    const off = (1 - c) / 2 + brightness;
    return [
      c * (sr + s), c * sg, c * sb, 0, off,
      c * sr, c * (sg + s), c * sb, 0, off,
      c * sr, c * sg, c * (sb + s), 0, off,
      0, 0, 0, 1, 0
    ];
  }
}
