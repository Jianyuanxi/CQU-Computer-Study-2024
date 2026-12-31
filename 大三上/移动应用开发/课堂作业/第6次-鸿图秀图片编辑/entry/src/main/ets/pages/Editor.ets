import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { Theme } from '../common/Theme';
import { ImageUtil, Matrices } from '../common/ImageUtil';

interface EditorParams {
  uri: string;
  tool: string;
}

interface FilterItem {
  name: string;
  matrix: number[];
}

interface ToolItem {
  key: string;
  name: string;
  icon: Resource;
}

interface RatioItem {
  name: string;
  ratio: number;
}

/** 一笔涂鸦：点坐标按显示区域归一化到 0~1，落到原图时再乘像素尺寸 */
class Stroke {
  color: string = '#E8402E';
  width: number = 6;
  pts: number[] = [];
}

const MAX_HISTORY: number = 15;

@Entry
@Component
struct Editor {
  @StorageProp('topPx') topPx: number = 0;
  @State current: image.PixelMap | undefined = undefined;
  @State original: image.PixelMap | undefined = undefined;
  @State showOriginal: boolean = false;
  @State mode: string = '';
  @State histLen: number = 0;
  @State canUndo: boolean = false;
  @State busy: boolean = false;
  @State imgW: number = 1;
  @State imgH: number = 1;
  @State boxW: number = 0;
  @State boxH: number = 0;
  // 滤镜
  @State thumbs: image.PixelMap[] = [];
  @State filterIdx: number = 0;
  // 调节
  @State bright: number = 0;
  @State contrastV: number = 0;
  @State satur: number = 0;
  // 涂鸦
  @State penColor: string = '#E8402E';
  @State penWidth: number = 6;
  @State strokeCount: number = 0;
  // 文字
  @State textValue: string = '';
  @State textColor: string = '#FFFFFF';
  @State textPos: number = 2;

  private base: image.PixelMap | undefined = undefined;
  private history: image.PixelMap[] = [];
  private strokes: Stroke[] = [];
  private drawing: Stroke | undefined = undefined;
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  private filters: FilterItem[] = [
    { name: '原图', matrix: Matrices.ORIGINAL },
    { name: '鲜艳', matrix: Matrices.adjust(0.02, 1.08, 1.45) },
    { name: '胶片', matrix: Matrices.FILM },
    { name: '怀旧', matrix: Matrices.VINTAGE },
    { name: '黑白', matrix: Matrices.GRAY },
    { name: '暖阳', matrix: Matrices.WARM },
    { name: '清冷', matrix: Matrices.COOL },
    { name: '反转', matrix: Matrices.INVERT }
  ];
  private tools: ToolItem[] = [
    { key: 'crop', name: '裁剪', icon: $r('sys.symbol.crop_rotate') },
    { key: 'filter', name: '滤镜', icon: $r('sys.symbol.circle_lefthalf_inset_filled') },
    { key: 'adjust', name: '调节', icon: $r('sys.symbol.slider_horizontal_2') },
    { key: 'doodle', name: '涂鸦', icon: $r('sys.symbol.paintbrush_pointed') },
    { key: 'text', name: '文字', icon: $r('sys.symbol.textformat') }
  ];
  private ratios: RatioItem[] = [
    { name: '原比例', ratio: 0 }, { name: '1:1', ratio: 1 }, { name: '4:3', ratio: 4 / 3 },
    { name: '3:4', ratio: 3 / 4 }, { name: '16:9', ratio: 16 / 9 }
  ];
  private colors: string[] = ['#FFFFFF', '#1C1C1E', '#E8402E', '#FFB020', '#34C759', '#0A84FF', '#BF5AF2'];

  private ctx(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  async aboutToAppear(): Promise<void> {
    const params = this.getUIContext().getRouter().getParams() as EditorParams;
    this.busy = true;
    try {
      const pm = await ImageUtil.loadPixelMap(params.uri);
      this.original = pm;
      await this.setCurrent(await pm.clone());
      this.base = this.current;
    this.refreshUndo();
    } catch (e) {
      promptAction.showToast({ message: '这张图片打不开' });
      this.getUIContext().getRouter().back();
      return;
    } finally {
      this.busy = false;
    }
    if (params.tool === 'beauty') {
      this.beautify();
    } else if (params.tool === 'stamp') {
      this.stamp();
    } else if (params.tool === 'crop' || params.tool === 'filter') {
      this.enterMode(params.tool);
    } else if (params.tool.startsWith('filter:')) {
      // 首页「滤镜灵感」：直接套用指定滤镜
      await this.enterMode('filter');
      const idx = this.filters.findIndex((f: FilterItem) => f.name === params.tool.substring(7));
      if (idx > 0) {
        this.pickFilter(idx);
      }
    }
  }

  async setCurrent(pm: image.PixelMap): Promise<void> {
    const info = await pm.getImageInfo();
    this.imgW = info.size.width;
    this.imgH = info.size.height;
    this.current = pm;
    this.refreshUndo();
  }

  private refreshUndo(): void {
    this.canUndo = this.history.length > 0 || (this.base !== undefined && this.current !== this.base);
  }

  // ---------- 历史与撤销 ----------
  private pushHistory(pm: image.PixelMap): void {
    this.history.push(pm);
    if (this.history.length > MAX_HISTORY) {
      this.history.shift();
    }
    this.histLen = this.history.length;
  }

  /** 把当前工具里的预览效果落定，成为新的一步 */
  async commit(): Promise<void> {
    if (this.mode === 'doodle' && this.strokes.length > 0) {
      await this.applyDoodle();
    }
    if (this.current && this.base && this.current !== this.base) {
      this.pushHistory(this.base);
    }
    this.base = this.current;
    this.refreshUndo();
  }

  /** 立即生效的操作（裁剪、旋转、美化、水印） */
  async applyStep(task: (pm: image.PixelMap) => Promise<image.PixelMap>): Promise<void> {
    if (!this.current || this.busy) {
      return;
    }
    this.busy = true;
    try {
      await this.commit();
      const next = await task(this.current);
      this.pushHistory(this.current);
      await this.setCurrent(next);
      this.base = next;
      this.refreshUndo();
    } finally {
      this.busy = false;
    }
  }

  async undo(): Promise<void> {
    if (this.current !== this.base && this.base) {
      await this.setCurrent(this.base);
    } else if (this.history.length > 0) {
      const prev = this.history.pop() as image.PixelMap;
      this.histLen = this.history.length;
      await this.setCurrent(prev);
      this.base = prev;
    }
    this.refreshUndo();
    this.filterIdx = 0;
    this.bright = 0;
    this.contrastV = 0;
    this.satur = 0;
    this.clearStrokes();
  }

  async enterMode(m: string): Promise<void> {
    await this.commit();
    this.mode = this.mode === m ? '' : m;
    this.filterIdx = 0;
    this.bright = 0;
    this.contrastV = 0;
    this.satur = 0;
    this.clearStrokes();
    if (this.mode === 'filter') {
      this.buildThumbs();
    }
  }

  // ---------- 滤镜 ----------
  async buildThumbs(): Promise<void> {
    if (!this.current) {
      return;
    }
    const small = await this.current.clone();
    const f = 160 / Math.max(this.imgW, this.imgH);
    await small.scale(f, f);
    const list: image.PixelMap[] = [];
    for (const item of this.filters) {
      list.push(await ImageUtil.colorMatrix(small, item.matrix));
    }
    this.thumbs = list;
  }

  async pickFilter(i: number): Promise<void> {
    if (!this.base) {
      return;
    }
    this.filterIdx = i;
    await this.setCurrent(i === 0 ? this.base : await ImageUtil.colorMatrix(this.base, this.filters[i].matrix));
  }

  // ---------- 调节 ----------
  async applyAdjust(): Promise<void> {
    if (!this.base) {
      return;
    }
    const m = Matrices.adjust(this.bright / 200, 1 + this.contrastV / 100, 1 + this.satur / 100);
    await this.setCurrent(await ImageUtil.colorMatrix(this.base, m));
  }

  // ---------- 特色：一键美化 / 时间水印 ----------
  beautify(): void {
    this.applyStep(async (pm: image.PixelMap) => {
      const m = Matrices.adjust(0.03, 1.1, 1.28);
      return await ImageUtil.colorMatrix(pm, m);
    }).then(() => {
      promptAction.showToast({ message: '已一键美化，按住图片可对比原图' });
    });
  }

  stamp(): void {
    const d = new Date();
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    const label = `'${pad(d.getFullYear() % 100)} ${pad(d.getMonth() + 1)} ${pad(d.getDate())}  ${pad(d.getHours())}:${pad(d.getMinutes())}`;
    this.applyStep(async (pm: image.PixelMap) => {
      return await ImageUtil.drawOver(pm, (c: OffscreenCanvasRenderingContext2D, w: number, h: number) => {
        const size = Math.round(Math.min(w, h) * 0.05);
        c.font = `${size}px monospace`;
        c.textAlign = 'right';
        c.textBaseline = 'bottom';
        c.shadowColor = 'rgba(255,120,40,0.8)';
        c.shadowBlur = size * 0.4;
        c.fillStyle = '#FFB36B';
        c.fillText(label, w - size, h - size);
      });
    });
  }

  // ---------- 文字 ----------
  addText(): void {
    const txt = this.textValue.trim();
    if (txt.length === 0) {
      promptAction.showToast({ message: '先输入要加的文字' });
      return;
    }
    const color = this.textColor;
    const pos = this.textPos;
    this.applyStep(async (pm: image.PixelMap) => {
      return await ImageUtil.drawOver(pm, (c: OffscreenCanvasRenderingContext2D, w: number, h: number) => {
        const size = Math.round(w * 0.08);
        c.font = `bold ${size}px sans-serif`;
        c.textAlign = 'center';
        c.textBaseline = 'middle';
        c.shadowColor = 'rgba(0,0,0,0.45)';
        c.shadowBlur = size * 0.25;
        c.fillStyle = color;
        const y = pos === 0 ? h * 0.14 : (pos === 1 ? h * 0.5 : h * 0.86);
        c.fillText(txt, w / 2, y, w * 0.9);
      });
    });
    this.textValue = '';
  }

  // ---------- 涂鸦 ----------
  private dispSize(): number[] {
    if (this.boxW <= 0 || this.boxH <= 0) {
      return [0, 0];
    }
    const s = Math.min(this.boxW / this.imgW, this.boxH / this.imgH);
    return [this.imgW * s, this.imgH * s];
  }

  clearStrokes(): void {
    this.strokes = [];
    this.strokeCount = 0;
    const d = this.dispSize();
    this.canvasCtx.clearRect(0, 0, d[0], d[1]);
  }

  onDraw(e: TouchEvent): void {
    const d = this.dispSize();
    const t = e.touches[0];
    const x = t.x / d[0];
    const y = t.y / d[1];
    if (e.type === TouchType.Down) {
      const s = new Stroke();
      s.color = this.penColor;
      s.width = this.penWidth;
      s.pts = [x, y];
      this.drawing = s;
    } else if (e.type === TouchType.Move && this.drawing) {
      const p = this.drawing.pts;
      const c = this.canvasCtx;
      c.strokeStyle = this.drawing.color;
      c.lineWidth = this.drawing.width;
      c.lineCap = 'round';
      c.lineJoin = 'round';
      c.beginPath();
      c.moveTo(p[p.length - 2] * d[0], p[p.length - 1] * d[1]);
      c.lineTo(t.x, t.y);
      c.stroke();
      p.push(x, y);
    } else if ((e.type === TouchType.Up || e.type === TouchType.Cancel) && this.drawing) {
      this.strokes.push(this.drawing);
      this.strokeCount = this.strokes.length;
      this.drawing = undefined;
    }
  }

  async applyDoodle(): Promise<void> {
    if (!this.current || this.strokes.length === 0) {
      return;
    }
    const strokes = this.strokes;
    const scale = this.imgW / this.dispSize()[0];
    const next = await ImageUtil.drawOver(this.current, (c: OffscreenCanvasRenderingContext2D, w: number, h: number) => {
      c.lineCap = 'round';
      c.lineJoin = 'round';
      for (const s of strokes) {
        c.strokeStyle = s.color;
        c.lineWidth = s.width * scale;
        c.beginPath();
        c.moveTo(s.pts[0] * w, s.pts[1] * h);
        for (let i = 2; i < s.pts.length; i += 2) {
          c.lineTo(s.pts[i] * w, s.pts[i + 1] * h);
        }
        c.stroke();
      }
    });
    this.clearStrokes();
    await this.setCurrent(next);
  }

  // ---------- 输出 ----------
  async share(): Promise<void> {
    await this.commit();
    if (!this.current) {
      return;
    }
    const path = await ImageUtil.saveToCache(this.ctx(), this.current, `hongtuxiu_${Date.now()}`);
    await ImageUtil.share(this.ctx(), [path]);
  }

  // ---------- 界面 ----------
  @Builder
  IconBtn(icon: Resource, enabled: boolean, action: () => void) {
    Stack() {
      SymbolGlyph(icon).fontSize(22).fontColor([enabled ? Theme.INK : '#C7C7CC'])
    }
    .width(40).height(40).borderRadius(20)
    .onClick(() => {
      if (enabled) {
        action();
      }
    })
  }

  @Builder
  ColorDots(getSel: () => string, onPick: (c: string) => void) {
    Row({ space: 10 }) {
      ForEach(this.colors, (c: string) => {
        Circle().width(26).height(26).fill(c)
          .stroke(getSel() === c ? Theme.ACCENT : '#D1D1D6').strokeWidth(getSel() === c ? 3 : 1)
          .onClick(() => {
            onPick(c);
          })
      }, (c: string) => c)
    }
  }

  @Builder
  Chip(label: string, on: () => boolean, action: () => void) {
    Text(label).fontSize(13).fontColor(on() ? Color.White : Theme.INK)
      .padding({ left: 14, right: 14, top: 7, bottom: 7 }).borderRadius(16)
      .backgroundColor(on() ? Theme.ACCENT : Color.White)
      .onClick(action)
  }

  @Builder
  SliderRow(label: string, getV: () => number, onEnd: (v: number) => void) {
    Row({ space: 10 }) {
      Text(label).fontSize(13).fontColor(Theme.INK).width(48)
      Slider({ value: getV(), min: -100, max: 100, step: 1 })
        .selectedColor(Theme.ACCENT).trackColor('#D1D1D6').blockColor(Color.White).layoutWeight(1)
        .onChange((v: number, m: SliderChangeMode) => {
          if (m === SliderChangeMode.End || m === SliderChangeMode.Click) {
            onEnd(Math.round(v));
          }
        })
      Text(`${getV() > 0 ? '+' : ''}${getV()}`).fontSize(13).fontColor(Theme.ACCENT).width(36).textAlign(TextAlign.End)
    }
    .width('100%')
  }

  @Builder
  Panel() {
    Column() {
      if (this.mode === 'crop') {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.ratios, (r: RatioItem) => {
              this.Chip(r.name, () => false, () => {
                this.applyStep((pm: image.PixelMap) => ImageUtil.cropRatio(pm, r.ratio));
              })
            }, (r: RatioItem) => r.name)
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')

        Row() {
          this.IconBtn($r('sys.symbol.rotate_left'), true, () => {
            this.applyStep((pm: image.PixelMap) => ImageUtil.rotate(pm, -90));
          })
          this.IconBtn($r('sys.symbol.arrow_clockwise'), true, () => {
            this.applyStep((pm: image.PixelMap) => ImageUtil.rotate(pm, 90));
          })
          this.IconBtn($r('sys.symbol.horizontal_flip'), true, () => {
            this.applyStep((pm: image.PixelMap) => ImageUtil.flip(pm, true));
          })
          this.IconBtn($r('sys.symbol.vertical_flip'), true, () => {
            this.applyStep((pm: image.PixelMap) => ImageUtil.flip(pm, false));
          })
        }
        .width('100%').justifyContent(FlexAlign.SpaceAround).margin({ top: 8 })
      } else if (this.mode === 'filter') {
        Scroll() {
          Row({ space: 10 }) {
            ForEach(this.filters, (f: FilterItem, i: number) => {
              Column({ space: 4 }) {
                if (this.thumbs.length === this.filters.length) {
                  Image(this.thumbs[i]).width(60).height(60).borderRadius(14).objectFit(ImageFit.Cover)
                    .border({ width: this.filterIdx === i ? 3 : 0, color: Theme.ACCENT })
                } else {
                  Column().width(60).height(60).borderRadius(14).backgroundColor('#E5E5EA')
                }
                Text(f.name).fontSize(12).fontColor(this.filterIdx === i ? Theme.ACCENT : Theme.INK)
              }
              .onClick(() => {
                this.pickFilter(i);
              })
            }, (f: FilterItem) => f.name)
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      } else if (this.mode === 'adjust') {
        this.SliderRow('亮度', () => this.bright, (v: number) => {
          this.bright = v;
          this.applyAdjust();
        })
        this.SliderRow('对比度', () => this.contrastV, (v: number) => {
          this.contrastV = v;
          this.applyAdjust();
        })
        this.SliderRow('饱和度', () => this.satur, (v: number) => {
          this.satur = v;
          this.applyAdjust();
        })
      } else if (this.mode === 'doodle') {
        this.ColorDots(() => this.penColor, (c: string) => {
          this.penColor = c;
        })
        Row({ space: 10 }) {
          Text('粗细').fontSize(13).fontColor(Theme.INK)
          Slider({ value: this.penWidth, min: 2, max: 24, step: 1 })
            .selectedColor(Theme.ACCENT).blockColor(Color.White).layoutWeight(1)
            .onChange((v: number) => {
              this.penWidth = Math.round(v);
            })
          this.Chip('清空', () => false, () => {
            this.clearStrokes();
          })
          this.Chip('完成', () => this.strokeCount > 0, () => {
            this.commit();
          })
        }
        .width('100%').margin({ top: 8 })
      } else if (this.mode === 'text') {
        Row({ space: 8 }) {
          TextInput({ text: this.textValue, placeholder: '写点什么' })
            .layoutWeight(1).height(40).backgroundColor(Color.White)
            .onChange((v: string) => {
              this.textValue = v;
            })
          this.Chip('添加', () => true, () => {
            this.addText();
          })
        }
        .width('100%')

        this.ColorDots(() => this.textColor, (c: string) => {
          this.textColor = c;
        })
        Row({ space: 8 }) {
          this.Chip('顶部', () => this.textPos === 0, () => {
            this.textPos = 0;
          })
          this.Chip('居中', () => this.textPos === 1, () => {
            this.textPos = 1;
          })
          this.Chip('底部', () => this.textPos === 2, () => {
            this.textPos = 2;
          })
          Blank()
          this.Chip('时间水印', () => false, () => {
            this.stamp();
          })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      // 顶栏
      Row() {
        this.IconBtn($r('sys.symbol.xmark'), true, () => {
          this.getUIContext().getRouter().back();
        })
        // 撤销按钮直接写在这里：@Builder 的按值参数不会随状态刷新
        Stack() {
          SymbolGlyph($r('sys.symbol.arrow_counterclockwise')).fontSize(22)
            .fontColor([this.canUndo ? Theme.INK : '#C7C7CC'])
        }
        .width(40).height(40)
        .onClick(() => {
          if (this.canUndo) {
            this.undo();
          }
        })
        Blank()
        this.IconBtn($r('sys.symbol.share'), true, () => {
          this.share();
        })
        SaveButton({ text: SaveDescription.SAVE, buttonType: ButtonType.Capsule })
          .fontColor(Color.White)
          .backgroundColor(Theme.ACCENT)
          .fontSize(14)
          .height(36)
          .padding({ left: 16, right: 16 })
          .onClick(async (event: ClickEvent, result: SaveButtonOnClickResult) => {
            if (result !== SaveButtonOnClickResult.SUCCESS) {
              return;
            }
            await this.commit();
            if (this.current) {
              await ImageUtil.saveToAlbum(this.ctx(), this.current);
              await ImageUtil.saveWork(this.ctx(), this.current);
              promptAction.showToast({ message: '已存入相册和「作品」' });
            }
          })
      }
      .width('100%')
      .padding({ left: 8, right: 12, top: this.getUIContext().px2vp(this.topPx) + 4, bottom: 4 })

      // 画布区
      Stack() {
        if (this.current) {
          Stack() {
            Image(this.showOriginal ? this.original : this.current)
              .width(this.dispSize()[0]).height(this.dispSize()[1])
              .objectFit(ImageFit.Fill)
              .borderRadius(10)
            if (this.mode === 'doodle') {
              Canvas(this.canvasCtx)
                .width(this.dispSize()[0]).height(this.dispSize()[1])
                .onTouch((e: TouchEvent) => {
                  this.onDraw(e);
                })
            }
          }
          // 按住对比原图（涂鸦时手势留给画笔）
          .onTouch((e: TouchEvent) => {
            if (this.mode === 'doodle') {
              return;
            }
            if (e.type === TouchType.Down) {
              this.showOriginal = true;
            } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
              this.showOriginal = false;
            }
          })
        }
        if (this.showOriginal) {
          Text('原图').fontSize(12).fontColor(Color.White).backgroundColor('#99000000')
            .borderRadius(10).padding({ left: 10, right: 10, top: 3, bottom: 3 })
            .position({ x: 12, y: 12 })
        }
        if (this.busy) {
          LoadingProgress().width(48).height(48).color(Theme.ACCENT)
        }
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 12, right: 12 })
      .onAreaChange((o: Area, n: Area) => {
        this.boxW = (n.width as number) - 24;
        this.boxH = n.height as number;
      })

      if (this.mode !== '') {
        this.Panel()
      } else {
        Text('按住图片可以对比原图').fontSize(12).fontColor(Theme.INK2).padding(12)
      }

      // 悬浮玻璃工具条
      Row() {
        ForEach(this.tools, (t: ToolItem) => {
          Column({ space: 3 }) {
            SymbolGlyph(t.icon).fontSize(22).fontColor([this.mode === t.key ? Theme.ACCENT : Theme.INK])
            Text(t.name).fontSize(11).fontColor(this.mode === t.key ? Theme.ACCENT : Theme.INK)
          }
          .layoutWeight(1)
          .onClick(() => {
            this.enterMode(t.key);
          })
        }, (t: ToolItem) => t.key)

        Column({ space: 3 }) {
          Stack() {
            SymbolGlyph($r('sys.symbol.wand_and_stars')).fontSize(20).fontColor([Color.White])
          }
          .width(40).height(40).borderRadius(20).backgroundColor(Theme.ACCENT)
        }
        .layoutWeight(1)
        .onClick(() => {
          this.beautify();
        })
      }
      .height(64)
      .margin({ left: 12, right: 12, bottom: 24 })
      .padding({ left: 4, right: 4 })
      .borderRadius(32)
      .backgroundColor('#CCFFFFFF')
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: 1, color: '#FFFFFF' })
      .shadow({ radius: 20, color: '#1F000000', offsetY: 6 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.FILL)
  }
}
