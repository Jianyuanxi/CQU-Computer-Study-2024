// 导入课表：选图 → 两个模型并行识别 → 交叉验证 → 用户确认冲突项 → 写入数据库
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { Course, WEEKDAY_NAMES, Palette } from '../model/Course';
import { store } from '../common/CourseStore';
import {
  CompareItem, crossValidate, endpointA, endpointB, finalize, recognize, ModelEndpoint,
  ST_SAME, ST_CONFLICT, ST_ONLY_A, ST_ONLY_B
} from '../service/LlmService';
import { Marker } from '../components/Marker';

class ModelRun {
  label: string = '';
  state: string = 'idle'; // idle / running / done / error
  msg: string = '';
  count: number = 0;
  seconds: number = 0;
}

@Entry
@Component
struct ImportPage {
  @State imgUri: string = '';
  @State useSample: boolean = false;
  @State runA: ModelRun = new ModelRun();
  @State runB: ModelRun = new ModelRun();
  @State items: CompareItem[] = [];
  @State choices: number[] = [];
  @State replaceOld: boolean = true;
  @State saving: boolean = false;
  @State hasImg: boolean = false;
  private b64: string = '';
  private mime: string = 'image/png';

  aboutToAppear(): void {
    this.runA.label = endpointA(store.settings).label;
    this.runB.label = endpointB(store.settings).label;
  }

  toast(msg: string): void {
    promptAction.showToast({ message: msg, duration: 2000 });
  }

  setImage(bytes: Uint8Array): void {
    this.b64 = new util.Base64Helper().encodeToStringSync(bytes);
    this.hasImg = true;
    this.mime = bytes.length > 1 && bytes[0] === 0x89 && bytes[1] === 0x50 ? 'image/png' : 'image/jpeg';
    this.items = [];
    this.choices = [];
    const a = new ModelRun();
    a.label = this.runA.label;
    const b = new ModelRun();
    b.label = this.runB.label;
    this.runA = a;
    this.runB = b;
  }

  useSampleImage(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const bytes = ctx.resourceManager.getRawFileContentSync('sample_timetable.png');
    this.useSample = true;
    this.imgUri = '';
    this.setImage(bytes);
  }

  async pickImage(): Promise<void> {
    try {
      const opt = new photoAccessHelper.PhotoSelectOptions();
      opt.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      opt.maxSelectNumber = 1;
      const res = await new photoAccessHelper.PhotoViewPicker().select(opt);
      if (res.photoUris.length === 0) {
        return;
      }
      const uri = res.photoUris[0];
      const f = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      const st = fileIo.statSync(f.fd);
      const buf = new ArrayBuffer(st.size);
      fileIo.readSync(f.fd, buf);
      fileIo.closeSync(f);
      this.useSample = false;
      this.imgUri = uri;
      this.setImage(new Uint8Array(buf));
    } catch (e) {
      this.toast('读取图片失败：' + (e as Error).message);
    }
  }

  async runOne(ep: ModelEndpoint, isA: boolean): Promise<Course[]> {
    const r = new ModelRun();
    r.label = ep.label;
    r.state = 'running';
    if (isA) {
      this.runA = r;
    } else {
      this.runB = r;
    }
    const t0 = Date.now();
    const done = new ModelRun();
    done.label = ep.label;
    try {
      const list = await recognize(ep, this.b64, this.mime);
      done.state = 'done';
      done.count = list.length;
      done.seconds = Math.round((Date.now() - t0) / 100) / 10;
      return list;
    } catch (e) {
      done.state = 'error';
      done.msg = (e as Error).message;
      done.seconds = Math.round((Date.now() - t0) / 100) / 10;
      return [];
    } finally {
      if (isA) {
        this.runA = done;
      } else {
        this.runB = done;
      }
    }
  }

  async startRecognize(): Promise<void> {
    if (!this.b64) {
      this.toast('先选一张课表图片');
      return;
    }
    this.items = [];
    const results = await Promise.all([
      this.runOne(endpointA(store.settings), true),
      this.runOne(endpointB(store.settings), false)
    ]);
    if (results[0].length === 0 && results[1].length === 0) {
      this.toast('两个模型都没有识别出课程');
      return;
    }
    const items = crossValidate(results[0], results[1]);
    this.choices = items.map((it: CompareItem) => it.choice);
    this.items = items;
  }

  setChoice(i: number, v: number): void {
    const arr = this.choices.slice();
    arr[i] = v;
    this.choices = arr;
  }

  countOf(status: string): number {
    return this.items.filter((it: CompareItem) => it.status === status).length;
  }

  keptCount(): number {
    return this.choices.filter((v: number) => v !== 2).length;
  }

  async confirm(): Promise<void> {
    this.saving = true;
    for (let i = 0; i < this.items.length; i++) {
      this.items[i].choice = this.choices[i];
    }
    const list = finalize(this.items);
    if (this.replaceOld) {
      await store.clear();
    }
    await store.insertMany(list);
    this.saving = false;
    this.toast(`已导入 ${list.length} 条上课记录`);
    this.getUIContext().getRouter().back();
  }

  courseLine(c: Course): string {
    return `周${WEEKDAY_NAMES[c.weekday - 1]} ${c.startSection}-${c.endSection}节 · ${c.location} · ${c.teacher} · ${c.startWeek}-${c.endWeek}周`;
  }

  @Builder
  RunCard(isA: boolean, tag: string) {
    Column() {
      Row() {
        Text(tag).fontSize(12).fontWeight(FontWeight.Bold).fontColor(Palette.PAPER).backgroundColor(Palette.INK)
          .borderRadius(4).padding({ left: 6, right: 6, top: 1, bottom: 1 })
        Text((isA ? this.runA : this.runB).label).fontSize(12).fontColor(Palette.INK2).margin({ left: 6 }).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')

      if ((isA ? this.runA : this.runB).state === 'running') {
        Row() {
          LoadingProgress().width(20).height(20).color(Palette.INK)
          Text('识别中…').fontSize(13).fontColor(Palette.INK2).margin({ left: 6 })
        }
        .margin({ top: 8 })
      } else if ((isA ? this.runA : this.runB).state === 'done') {
        Text(`${(isA ? this.runA : this.runB).count} 条 · ${(isA ? this.runA : this.runB).seconds}s`).fontSize(16).fontWeight(FontWeight.Bold).fontColor(Palette.INK)
          .margin({ top: 8 })
      } else if ((isA ? this.runA : this.runB).state === 'error') {
        Text('失败：' + (isA ? this.runA : this.runB).msg).fontSize(12).fontColor(Palette.BAD).margin({ top: 8 }).maxLines(3)
      } else {
        Text('待识别').fontSize(13).fontColor(Palette.MUTE).margin({ top: 8 })
      }
    }
    .layoutWeight(1).padding(10).alignItems(HorizontalAlign.Start)
    .border({ width: 1.5, color: Palette.INK }).borderRadius(8)
  }

  @Builder
  Pick(i: number, v: number, label: string) {
    Row() {
      Radio({ value: label, group: 'g' + i }).checked(this.choices[i] === v).width(18).height(18)
        .radioStyle({ checkedBackgroundColor: Palette.INK })
        .onChange((on: boolean) => {
          if (on) {
            this.setChoice(i, v);
          }
        })
      Text(label).fontSize(12).fontColor(Palette.INK).margin({ left: 2 })
    }
    .margin({ right: 12 })
    .onClick(() => this.setChoice(i, v))
  }

  @Builder
  ItemRow(it: CompareItem, i: number) {
    Column() {
      Row() {
        Marker({
          label: (it.a ?? it.b as Course).name, colorIdx: 1, fontPx: 16,
          doubleBand: it.status === ST_CONFLICT,
          dashed: it.status === ST_ONLY_A || it.status === ST_ONLY_B
        })
        Blank()
        Text(it.status === ST_SAME ? '一致' : it.status === ST_CONFLICT ? '冲突：' + it.diffs.join('、') :
          (it.status === ST_ONLY_A ? '只有 A' : '只有 B'))
          .fontSize(11).fontWeight(FontWeight.Bold)
          .fontColor(it.status === ST_CONFLICT ? Palette.BAD : Palette.INK2)
      }
      .width('100%')

      if (it.status === ST_SAME) {
        Text(this.courseLine(it.a as Course)).fontSize(12).fontColor(Palette.INK2).margin({ top: 4 })
      } else if (it.status === ST_CONFLICT) {
        Text('A：' + this.courseLine(it.a as Course)).fontSize(12).fontColor(Palette.INK2).margin({ top: 4 })
        Text('B：' + this.courseLine(it.b as Course)).fontSize(12).fontColor(Palette.INK2).margin({ top: 2 })
        Row() {
          this.Pick(i, 0, '用 A')
          this.Pick(i, 1, '用 B')
          this.Pick(i, 2, '都不要')
        }
        .margin({ top: 6 })
      } else {
        Text(this.courseLine((it.a ?? it.b) as Course)).fontSize(12).fontColor(Palette.INK2).margin({ top: 4 })
        Row() {
          this.Pick(i, it.status === ST_ONLY_A ? 0 : 1, '保留')
          this.Pick(i, 2, '丢弃')
        }
        .margin({ top: 6 })
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding({ top: 12, bottom: 12 })
    .border({ width: { bottom: 1 }, color: Palette.SOFT })
  }

  build() {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(22).fontColor([Palette.INK]).padding(6)
          .onClick(() => this.getUIContext().getRouter().back())
        Text('导入课表').fontSize(20).fontWeight(FontWeight.Bolder).fontColor(Palette.INK)
      }
      .width('100%').padding({ left: 10, right: 20, top: 8, bottom: 4 })

      Scroll() {
        Column() {
          Stack() {
            if (this.useSample) {
              Image($rawfile('sample_timetable.png')).objectFit(ImageFit.Contain).width('100%')
            } else if (this.imgUri) {
              Image(this.imgUri).objectFit(ImageFit.Contain).width('100%')
            } else {
              Column() {
                SymbolGlyph($r('sys.symbol.picture')).fontSize(34).fontColor([Palette.MUTE])
                Text('选一张教务网课表截图').fontSize(13).fontColor(Palette.MUTE).margin({ top: 8 })
              }
              .padding(36)
            }
          }
          .width('100%').borderRadius(8).clip(true)
          .border({ width: 1.5, color: Palette.INK, style: this.hasImg ? BorderStyle.Solid : BorderStyle.Dashed })

          Row({ space: 10 }) {
            Button('从相册选择').layoutWeight(1).height(40).fontColor(Palette.INK).fontWeight(FontWeight.Bold)
              .backgroundColor(Palette.PAPER).border({ width: 1.5, color: Palette.INK }).borderRadius(8)
              .onClick(() => {
                this.pickImage();
              })
            Button('使用示例课表').layoutWeight(1).height(40).fontColor(Palette.INK).fontWeight(FontWeight.Bold)
              .backgroundColor(Palette.PAPER).border({ width: 1.5, color: Palette.INK }).borderRadius(8)
              .onClick(() => this.useSampleImage())
          }
          .width('100%').margin({ top: 10 })

          Button(this.runA.state === 'running' || this.runB.state === 'running' ? '两个模型识别中…' : '开始识别（两个模型同时跑）')
            .width('100%').height(44).margin({ top: 10 })
            .fontColor(Palette.INK).fontWeight(FontWeight.Bold).backgroundColor(Palette.YELLOW).borderRadius(8)
            .enabled(this.runA.state !== 'running' && this.runB.state !== 'running')
            .onClick(() => {
              this.startRecognize();
            })

          Row({ space: 10 }) {
            this.RunCard(true, 'A')
            this.RunCard(false, 'B')
          }
          .width('100%').margin({ top: 14 })

          if (this.items.length > 0) {
            Row() {
              Text(`一致 ${this.countOf(ST_SAME)}`).fontSize(14).fontWeight(FontWeight.Bold).fontColor(Palette.INK)
              Text(`冲突 ${this.countOf(ST_CONFLICT)}`).fontSize(14).fontWeight(FontWeight.Bold).fontColor(Palette.BAD)
                .margin({ left: 14 })
              Text(`只有一方 ${this.countOf(ST_ONLY_A) + this.countOf(ST_ONLY_B)}`).fontSize(14)
                .fontWeight(FontWeight.Bold).fontColor(Palette.INK2).margin({ left: 14 })
            }
            .width('100%').margin({ top: 18 }).padding({ bottom: 8 })
            .border({ width: { bottom: 1.5 }, color: Palette.INK })

            Text('实色：两个模型一致　双色：有分歧，请选一个　虚线：只有一个模型识别到')
              .fontSize(11).fontColor(Palette.MUTE).margin({ top: 6 })

            ForEach(this.items, (it: CompareItem, i: number) => {
              this.ItemRow(it, i)
            }, (it: CompareItem, i: number) => `${i}-${it.status}-${this.choices[i]}`)

            Row() {
              Checkbox().select(this.replaceOld).selectedColor(Palette.INK).width(18).height(18)
                .onChange((v: boolean) => {
                  this.replaceOld = v;
                })
              Text('替换现有课程').fontSize(13).fontColor(Palette.INK).margin({ left: 4 })
            }
            .margin({ top: 14 })

            Button(this.saving ? '导入中…' : `确认导入 ${this.keptCount()} 条`)
              .width('100%').height(46).margin({ top: 10, bottom: 30 })
              .fontColor(Palette.PAPER).fontWeight(FontWeight.Bold).backgroundColor(Palette.INK).borderRadius(8)
              .enabled(!this.saving)
              .onClick(() => {
                this.confirm();
              })
          }
        }
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
    }
    .width('100%').height('100%').backgroundColor(Palette.PAPER)
  }
}
