/**
 * 听歌统计的共用界面组件：
 *  - StatsOverview：「我的」页的精简概览卡，点开统计页；
 *  - RankRow：排行的一行，前三名金/银/铜皇冠，时长大字在前、次数小字在后；
 *  - HourBars：24 小时分布柱；PeriodBars：一段时间里每天的时长柱；
 *  - ContribGrid：GitHub 式打卡格（一列一周，听得越久颜色越深）；
 *  - ReportSheet：听歌报告海报，组件截图后经安全控件 SaveButton 存进相册，也可长按拖到中转站或其他应用。
 * 都做成组件而不是带参数的 @Builder：数据随播放变化，组件读 Stats.ver 自己刷新。
 */
import { promptAction, dragController } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { unifiedDataChannel } from '@kit.ArkData';
import { Stats, Period, PeriodKind, RankItem, fmtListen, hourTitle, dayKey } from '../model/Stats';
import { Library } from '../model/Library';
import { Song, withA } from '../model/Song';
import { C } from '../common/Theme';
import { CoverView } from './CoverView';
import { Haptic, CardCol, pressFx, SheetGlass } from './Controls';

/** 金、银、铜 */
// 前三名颜色，下标 0/1/2 对应第 1/2/3 名
export const MEDAL: string[] = ['#F6C453', '#CFD6DE', '#D9925B'];

// 按 id 查歌；歌被删除后返回 undefined（排行里显示「已删除的歌曲」）
export function songOf(id: string): Song | undefined {
  return Library.get().songs.find((s: Song): boolean => s.d.id === id);
}

/** 柱子顶上的短时长：「12分」「1h5」 */
export function shortMs(ms: number): string {
  // 不足 1 小时显示「N分」，否则显示「N.N时」
  const m: number = Math.floor(ms / 60000);
  return m < 60 ? `${m}分` : `${(m / 60).toFixed(1)}时`;
}

/** 这段时间最常听的歌手 */
function topArtist(items: RankItem[]): string {
  // 按歌手累加收听时长，取最大者
  const m: Map<string, number> = new Map<string, number>();
  for (const it of items) {
    const a: string = songOf(it.id)?.d.artist ?? '';
    if (a) {
      m.set(a, (m.get(a) ?? 0) + it.ms);
    }
  }
  let best: string = '';
  let bv: number = 0;
  m.forEach((v: number, k: string) => {
    if (v > bv) {
      bv = v;
      best = k;
    }
  });
  return best;
}

function mdOf(k: string): string {
  // 'yyyy-MM-dd' -> 'M.D'；Number() 顺便去掉前导 0
  return `${Number(k.split('-')[1])}.${Number(k.split('-')[2])}`;
}

// ---------------------------------------------------------------- 概览卡

@ComponentV2
export struct StatsOverview {
  @Param accent: string = '#E3A35C';
  @Event onOpen: () => void = () => {};

  /** 最近 7 天 */
  private week(): Period[] {
    // 最近 7 天，每天一个 Period
    return Stats.get().ver >= 0 ? Stats.get().periods(PeriodKind.DAY) : [];   // 读 ver：统计变化时刷新
  }

  /** 7 天里最长的一天（柱高按它归一化） */
  private maxMs(): number {
    let m: number = 1;
    for (const p of this.week()) {
      m = Math.max(m, Stats.get().totalMs(p));
    }
    return m;
  }

  /** 本周 */
  private thisWeek(): Period {
    return Stats.get().periodAt(PeriodKind.WEEK, 0);
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 3 }) {
          Text('今天听了').fontSize(12).fontColor(C.TEXT3)
          // week()[6] 是今天（最近 7 天的最后一个）
          Text(fmtListen(Stats.get().totalMs(this.week()[6]))).fontSize(26).fontWeight(FontWeight.Bold)
            .fontColor(this.accent)
          Row({ space: 4 }) {
            Image($r('app.media.ic_fire')).width(14).height(14).fillColor(this.accent)
            Text(`连续打卡 ${Stats.get().streak()} 天 · 本周 ${fmtListen(Stats.get().totalMs(this.thisWeek()))}`)
              .fontSize(12).fontColor(C.TEXT2).maxLines(1)
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Row({ space: 5 }) {
          // 右侧 7 根迷你柱：最高 44，最低留 3（没听也能看到）；今天用主题色，其余半透明白
          ForEach(this.week(), (p: Period, i: number) => {
            Column()
              .width(9)
              .height(Math.max(3, 44 * Stats.get().totalMs(p) / this.maxMs()))
              .borderRadius(3)
              .backgroundColor(i === 6 ? this.accent : 'rgba(255,255,255,0.22)')
          // 键包含时长（10 秒粒度），时长变了柱子才刷新
          }, (p: Period) => `${p.keys[0]}_${Math.floor(Stats.get().totalMs(p) / 10000)}`)
        }.height(48).alignItems(VerticalAlign.Bottom)
      }.width('100%')

      // 底部一行：本周最爱单曲（有记录才显示）
      if (Stats.get().rank(this.thisWeek(), 1).length > 0) {
        Row({ space: 10 }) {
          CoverView({ song: songOf(Stats.get().rank(this.thisWeek(), 1)[0].id), side: 30, radius: 8 })
          Text(`本周最爱 · ${songOf(Stats.get().rank(this.thisWeek(), 1)[0].id)?.d.title ?? ''}`)
            .fontSize(13).fontColor(C.TEXT2).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text('查看统计').fontSize(12).fontColor(C.TEXT3)
          Image($r('app.media.ic_right')).width(14).height(14).fillColor(C.TEXT3)
        }.width('100%').padding({ top: 10 }).border({ width: { top: 1 }, color: C.LINE })
      }
    }
    .width('100%').padding({ left: 18, right: 16, top: 16, bottom: 14 })
    .attributeModifier(new CardCol(28))
    .clickEffect(pressFx())
    .onClick(() => {
      Haptic.tap();
      this.onOpen();
    })
  }
}

// ---------------------------------------------------------------- 排行的一行

@ComponentV2
export struct RankRow {
  @Param no: number = 1;
  @Param song: Song | undefined = undefined;
  @Param plays: number = 0;
  @Param ms: number = 0;
  @Param accent: string = '#E3A35C';

  build() {
    Row({ space: 12 }) {
      // 名次：前三名是带颜色的皇冠，皇冠里写名次
      Stack() {
        // 前三名画皇冠，皇冠里写名次数字（margin top 5 让数字落在皇冠主体处）
        if (this.no <= 3) {
          Image($r('app.media.ic_crown')).width(28).height(28).fillColor(MEDAL[this.no - 1])
          Text(`${this.no}`).fontSize(10).fontWeight(FontWeight.Bold).fontColor(C.INK).margin({ top: 5 })
        } else {
          // 第 4 名及以后只显示斜体数字
          Text(`${this.no}`).fontSize(14).fontColor(C.TEXT3).fontStyle(FontStyle.Italic)
        }
      }.width(30).height(30)
      Stack() {
        CoverView({ song: this.song, side: 44, radius: 10 })
      }
      .borderRadius(10)
      // 前三名的封面带对应奖牌色的描边
      .border({ width: this.no <= 3 ? 1.5 : 0, color: this.no <= 3 ? MEDAL[this.no - 1] : Color.Transparent })
      Column({ space: 2 }) {
        Text(this.song?.d.title ?? '已删除的歌曲').fontSize(14).fontColor(C.TEXT).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.song?.d.artist ?? '').fontSize(12).fontColor(C.TEXT3).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      // 时长在前、大字；次数在后、小字
      Column({ space: 2 }) {
        Text(fmtListen(this.ms)).fontSize(15).fontWeight(FontWeight.Bold)
          .fontColor(this.no <= 3 ? MEDAL[this.no - 1] : C.TEXT)
        Text(`${this.plays} 次`).fontSize(11).fontColor(C.TEXT3)
      }.alignItems(HorizontalAlign.End)
    }
    .width('100%').padding({ left: 4, right: 4, top: 8, bottom: 8 })
  }
}

// ---------------------------------------------------------------- 图表

/** 24 根细柱，下面标 0/6/12/18/24 点 */
@ComponentV2
export struct HourBars {
  @Param hours: number[] = [];
  @Param accent: string = '#E3A35C';
  @Param barH: number = 52;

  /** 最大值（柱高按它归一化） */
  private maxV(): number {
    let m: number = 1;
    for (const v of this.hours) {
      m = Math.max(m, v);
    }
    return m;
  }

  build() {
    Column({ space: 4 }) {
      Row() {
        ForEach(this.hours, (v: number, i: number) => {
          // 24 根柱等分宽度，间距 2；高度按最大值归一化，最低 2（没听的也有一条细线）
          Column().layoutWeight(1).margin({ left: 1, right: 1 })
            .height(Math.max(2, this.barH * v / this.maxV())).borderRadius(2)
            .backgroundColor(v > 0 ? this.accent : 'rgba(255,255,255,0.12)')
            // 时长越长越不透明（0.35~1），让深浅也传递信息
            .opacity(v > 0 ? 0.35 + 0.65 * v / this.maxV() : 1)
            .animation({ duration: 400 })
        // 键含时长：数据变了柱子才重建，配合 .animation 做高度过渡
        }, (v: number, i: number) => `${i}_${v}`)
      }.width('100%').height(this.barH).alignItems(VerticalAlign.Bottom)
      Row() {
        // 下方 5 个刻度，两端对齐
        ForEach(['0点', '6点', '12点', '18点', '24点'], (t: string) => {
          Text(t).fontSize(10).fontColor(C.TEXT3)
        }, (t: string) => t)
      }.width('100%').justifyContent(FlexAlign.SpaceBetween)
    }
  }
}

/** 一段时间里每天的时长柱：values 与 labels 一一对应，hi 是要高亮的那根（今天），showVal 时在柱顶标时长 */
@ComponentV2
export struct PeriodBars {
  @Param values: number[] = [];
  @Param labels: string[] = [];
  @Param hi: number = -1;
  @Param showVal: boolean = true;
  @Param accent: string = '#E3A35C';
  @Param barH: number = 120;

  /** 最大值（柱高按它归一化） */
  private maxV(): number {
    let m: number = 1;
    for (const v of this.values) {
      m = Math.max(m, v);
    }
    return m;
  }

  build() {
    Row() {
      ForEach(this.values, (v: number, i: number) => {
        Column({ space: 6 }) {
          Column() {
            if (this.showVal && v > 0) {
              // 柱顶标注时长（showVal 时），今天用主题色
              Text(shortMs(v)).fontSize(10).fontColor(i === this.hi ? this.accent : C.TEXT2).maxLines(1)
                .margin({ bottom: 4 })
            }
            Column()
              // 柱数多（月视图）时更宽的占比、更小的圆角，否则一根柱太细
              .width(this.values.length > 10 ? '70%' : '56%')
              // 没听歌的只留一条很淡的底线，不画成短横（会和下面的刻度标签混在一起）
              .height(v > 0 ? Math.max(4, this.barH * v / this.maxV()) : 2)
              .borderRadius(this.values.length > 10 ? 2 : 6)
              // 三种颜色：没听 = 淡白；高亮（今天）= 主题色到 0.4 透明度渐变；其余 = 更淡的主题色渐变
              .linearGradient(v <= 0 ?
                { angle: 180, colors: [['rgba(255,255,255,0.08)', 0], ['rgba(255,255,255,0.08)', 1]] } :
                (i === this.hi || this.hi < 0 ?
                { angle: 180, colors: [[this.accent, 0], [withA(this.accent, 0.4), 1]] } :
                { angle: 180, colors: [[withA(this.accent, 0.5), 0], [withA(this.accent, 0.16), 1]] }))
              .animation({ duration: 450, curve: Curve.EaseOut })
          // 柱区高度多留 18 给柱顶数字，柱从底部向上长
          }.height(this.barH + 18).justifyContent(FlexAlign.End)
          // 月视图一根柱只有约 10vp 宽，标签给固定宽度、允许超出柱宽，否则「10」会被截成「1」
          // 高度固定：空标签的 Text 高度是 0，会让没标签的列整体下沉、柱底和刻度错位
          Text(this.labels[i] ?? '').fontSize(10).maxLines(1).width(24).height(14).textAlign(TextAlign.Center)
            .fontColor(i === this.hi ? C.TEXT : C.TEXT3)
        }.layoutWeight(1)
      }, (v: number, i: number) => `${i}_${v}_${this.labels[i]}_${this.hi}_${this.values.length}`)
    }.width('100%').alignItems(VerticalAlign.Bottom)
  }
}

/** GitHub 式打卡格：最近 weeks 周，一列一周（周一在上），按当天时长分 5 档颜色 */
@ComponentV2
export struct ContribGrid {
  @Param accent: string = '#E3A35C';
  @Param weeks: number = 20;
  @Param ver: number = 0;   // 统计变化时刷新

  /** 每列 7 天的日期键；未来的日子是空串 */
  private cols(): string[][] {
    const now: Date = new Date();
    // 今天是本周第几天（周一为 0），用来推算本周末尾有几格是「未来」
    const back: number = (now.getDay() + 6) % 7;
    const out: string[][] = [];
    for (let w = this.weeks - 1; w >= 0; w--) {
      const col: string[] = [];
      for (let d = 0; d < 7; d++) {
        // 第 w 周前、周内第 d 天（周一在上）距今天几天；< 0 说明是未来，留空
        const off: number = back + w * 7 - d;   // 距今天几天
        col.push(off < 0 ? '' : dayKey(new Date(now.getFullYear(), now.getMonth(), now.getDate() - off)));
      }
      out.push(col);
    }
    return out;
  }

  /** 0 没听；1~4 按时长分档（15 分钟、30 分钟、1 小时为界） */
  private level(k: string): number {
    const ms: number = k === '' ? 0 : Stats.get().dayMs(k);
    if (ms < 60000) {
      return 0;
    }
    // 档位阈值：15 分钟 = 900000ms，30 分钟 = 1800000ms，60 分钟 = 3600000ms
    return ms < 900000 ? 1 : (ms < 1800000 ? 2 : (ms < 3600000 ? 3 : 4));
  }

  /** 打卡格颜色：0～4 档，档越高主题色越浓 */
  private color(lv: number): string {
    // 各档主题色透明度，档越高越浓
    return lv === 0 ? 'rgba(255,255,255,0.07)' : withA(this.accent, [0, 0.28, 0.5, 0.75, 1][lv]);
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 3 }) {
        ForEach(this.cols(), (col: string[], ci: number) => {
          // 每列是一周：7 个小方块，宽度随列宽等分，aspectRatio(1) 保持正方形
          Column({ space: 3 }) {
            ForEach(col, (k: string, di: number) => {
              Column()
                .width('100%').aspectRatio(1).borderRadius(3)
                .backgroundColor(k === '' ? Color.Transparent : this.color(this.level(k)))
                // 今天的格子加一圈白色细边
                .border({ width: k !== '' && k === dayKey(new Date()) ? 1 : 0, color: C.TEXT })
            }, (k: string, di: number) => `${ci}_${di}_${k}_${this.level(k)}`)
          }.layoutWeight(1)
        // 键含 ver：统计变化时整格刷新
        }, (col: string[], ci: number) => `${ci}_${col[0]}_${this.ver}`)
      }.width('100%')
      Row({ space: 4 }) {
        Text('少').fontSize(10).fontColor(C.TEXT3)
        // 图例：少 □□□□□ 多
        ForEach([0, 1, 2, 3, 4], (lv: number) => {
          Column().width(10).height(10).borderRadius(2).backgroundColor(this.color(lv))
        }, (lv: number) => `${lv}`)
        Text('多').fontSize(10).fontColor(C.TEXT3)
      }.width('100%').justifyContent(FlexAlign.End)
    }
  }
}

// ---------------------------------------------------------------- 报告海报

// 海报组件的 id，截图时按它取组件
const POSTER_ID: string = 'slqj_report_poster';

@ComponentV2
export struct ReportSheet {
  @Param kind: number = PeriodKind.WEEK;
  @Param off: number = 0;
  @Param accent: string = '#E3A35C';

  /** 报告覆盖的时间段 */
  private period(): Period {
    return Stats.get().periodAt(this.kind, this.off);
  }

  /** 时间段文字，如「12.7 - 12.13」 */
  private range(): string {
    const ks: string[] = this.period().keys;
    return ks.length === 1 ? mdOf(ks[0]) : `${mdOf(ks[0])} - ${mdOf(ks[ks.length - 1])}`;
  }

  /** 时间段内排行前几名 */
  private top(): RankItem[] {
    return Stats.get().rank(this.period(), 999);
  }

  /** 时间段内总播放次数 */
  private plays(): number {
    let n: number = 0;
    for (const it of this.top()) {
      n += it.plays;
    }
    return n;
  }

  // 拖拽用：统一数据（图片 uri）和拖拽时跟手的缩略图，在长按检测阶段异步准备好
  private dragData: unifiedDataChannel.UnifiedData | undefined = undefined;
  private dragPm: image.PixelMap | undefined = undefined;

  /**
   * 长按海报准备拖拽（统一拖拽）：截图存成应用缓存里的 PNG，拖拽数据给图片 uri。
   * 可以拖进超级中转站、备忘录、聊天等支持拖入图片的应用，系统会临时授权对方读取这个文件。
   */
  private async prepareDrag(): Promise<void> {
    try {
      const pm: image.PixelMap = await this.getUIContext().getComponentSnapshot().get(POSTER_ID);
      const buf: ArrayBuffer = await image.createImagePacker().packToData(pm, { format: 'image/png', quality: 100 });
      // 上面已截图并编码成 PNG；这里写进应用缓存目录，再把文件 uri 交给拖拽数据。截图 -> 编码成 PNG -> 写进应用缓存目录，再把文件 uri 交给拖拽数据
      const path: string = `${this.getUIContext().getHostContext()!.cacheDir}/听歌报告.png`;
      const f: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, buf);
      fs.closeSync(f);
      const rec: unifiedDataChannel.Image = new unifiedDataChannel.Image();
      rec.imageUri = fileUri.getUriFromPath(path);
      this.dragData = new unifiedDataChannel.UnifiedData(rec);
      // 释放上一次的缩略图，避免位图内存累积
      this.dragPm?.release();
      this.dragPm = pm;
      // 通知系统数据已就绪，可以开始拖拽
      this.getUIContext().getDragController().notifyDragStartRequest(dragController.DragStartRequestStatus.READY);
    } catch (e) {
      promptAction.showToast({ message: `准备拖拽失败：${JSON.stringify(e)}` });
    }
  }

  aboutToDisappear(): void {
    this.dragPm?.release();
  }

  /** 截下海报组件 → PNG → 写进 SaveButton 授权创建的相册文件 */
  private async save(): Promise<void> {
    try {
      const pm: image.PixelMap = await this.getUIContext().getComponentSnapshot().get(POSTER_ID);
      const buf: ArrayBuffer = await image.createImagePacker().packToData(pm, { format: 'image/png', quality: 100 });
      const helper: photoAccessHelper.PhotoAccessHelper =
        photoAccessHelper.getPhotoAccessHelper(this.getUIContext().getHostContext()!);
      // 在相册里新建一个 png 资源并拿到可写 uri（SaveButton 点击后系统临时授权，无需相册权限）
      const uri: string = await helper.createAsset(photoAccessHelper.PhotoType.IMAGE, 'png');
      // 写入图片数据后关闭文件
      const f: fs.File = fs.openSync(uri, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE);
      fs.writeSync(f.fd, buf);
      fs.closeSync(f);
      pm.release();
      promptAction.showToast({ message: '已保存到相册' });
    } catch (e) {
      promptAction.showToast({ message: `保存失败：${JSON.stringify(e)}` });
    }
  }

  build() {
    Column({ space: 14 }) {
      Text('听歌报告').fontSize(18).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
      Scroll() {
        Column({ space: 8 }) {
          Column() {
            this.poster()
          }
          // 长按海报可拖出：数据（截图）在长按检测阶段准备，没准备好前先让拖拽等待
          // 长按海报可拖出：数据在 PREPARING 阶段异步准备，没准备好时 onDragStart 先让拖拽等待
          .draggable(true)
          .onPreDrag((st: PreDragStatus) => {
            if (st === PreDragStatus.PREPARING_FOR_DRAG_DETECTION) {
              this.dragData = undefined;
              this.prepareDrag();
            }
          })
          .onDragStart((e: DragEvent): DragItemInfo => {
            if (this.dragData === undefined) {
              this.getUIContext().getDragController().notifyDragStartRequest(dragController.DragStartRequestStatus.WAITING);
            } else {
              e.setData(this.dragData);
              Haptic.tap();
            }
            const info: DragItemInfo = { pixelMap: this.dragPm };
            return info;
          })
          Text('长按海报可拖到中转站或其他应用').fontSize(11).fontColor(C.TEXT3)
        }.width('100%').alignItems(HorizontalAlign.Center).padding({ bottom: 8 })
      }.layoutWeight(1).scrollBar(BarState.Off)
      // 安全控件：用户点了才授权写入相册，不用申请相册权限。SaveButton 不支持 margin，外面套容器
      Row() {
        SaveButton({ icon: SaveIconStyle.FULL_FILLED, text: SaveDescription.SAVE_IMAGE, buttonType: ButtonType.Capsule })
          .backgroundColor(this.accent).fontColor(C.INK).iconColor(C.INK).fontSize(15)
          .width(220).height(46)
          .onClick((_e: ClickEvent, res: SaveButtonOnClickResult) => {
            // 用户点保存且系统授权成功，才真正写相册
            if (res === SaveButtonOnClickResult.SUCCESS) {
              this.save();
            }
          })
      }.width('100%').justifyContent(FlexAlign.Center).padding({ bottom: 26 })
    }
    .width('100%').height('100%').padding({ top: 14 })
    .attributeModifier(new SheetGlass())
  }

  /** 海报本体：最爱歌曲封面做模糊底 + 主题色渐变 */
  /** 海报本体（截图保存的就是这一块） */
  @Builder
  poster() {
    Stack() {
      // 海报背景：最爱歌曲封面放大 + 模糊 60 + 70% 透明度；再叠一层自上而下变深的主题色渐变
      CoverView({ song: songOf(this.top().length > 0 ? this.top()[0].id : ''), side: 540, radius: 0 })
        .blur(60).opacity(0.7)
      Column()
        .width('100%').height('100%')
        .linearGradient({ angle: 180, colors: [[withA(this.accent, 0.33), 0], ['#CC0B0A0F', 0.55], ['#FF0B0A0F', 1]] })
      Column({ space: 14 }) {
        Row() {
          Column({ space: 2 }) {
            Text(`${this.period().title}听歌报告`).fontSize(20).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
            Text(this.range()).fontSize(12).fontColor(C.TEXT2)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Text('声临其境').fontSize(12).fontColor(this.accent).fontWeight(FontWeight.Medium)
        }.width('100%')

        Column({ space: 2 }) {
          Text('一共听了').fontSize(12).fontColor(C.TEXT2)
          Text(fmtListen(Stats.get().totalMs(this.period()))).fontSize(36).fontWeight(FontWeight.Bold)
            .fontColor(this.accent)
        }.width('100%').alignItems(HorizontalAlign.Start)

        Row() {
          StatCell({ v: `${Stats.get().activeDays(this.period())}`, label: '听歌天数' }).layoutWeight(1)
          StatCell({ v: `${this.plays()}`, label: '播放次数' }).layoutWeight(1)
          StatCell({ v: hourTitle(Stats.get().hours(this.period())) || '—', label: '听歌人格' }).layoutWeight(1)
        }.width('100%')

        if (this.top().length > 0) {
          Row({ space: 12 }) {
            CoverView({ song: songOf(this.top()[0].id), side: 72, radius: 14 })
            Column({ space: 3 }) {
              Row({ space: 4 }) {
                Image($r('app.media.ic_crown')).width(14).height(14).fillColor(MEDAL[0])
                Text('最爱单曲').fontSize(11).fontColor(MEDAL[0])
              }
              Text(songOf(this.top()[0].id)?.d.title ?? '').fontSize(17)
                .fontWeight(FontWeight.Bold).fontColor(C.TEXT).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(`听了 ${fmtListen(this.top()[0].ms)} · ${this.top()[0].plays} 次`).fontSize(12).fontColor(C.TEXT2)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          }.width('100%')
          Column({ space: 6 }) {
            // 第 2~5 名用简略的行列出（最爱单曲已单独大图展示）
            ForEach(this.top().slice(1, 5), (it: RankItem, i: number) => {
              Row({ space: 8 }) {
                Text(`${i + 2}`).fontSize(12).fontColor(i < 2 ? MEDAL[i + 1] : C.TEXT3).width(14)
                Text(songOf(it.id)?.d.title ?? '').fontSize(13).fontColor(C.TEXT).maxLines(1).layoutWeight(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(fmtListen(it.ms)).fontSize(12).fontColor(C.TEXT3)
              }.width('100%')
            }, (it: RankItem) => it.id)
          }.width('100%')
          if (topArtist(this.top()) !== '') {
            Text(`最常听的歌手：${topArtist(this.top())}`).fontSize(13).fontColor(C.TEXT2).width('100%')
          }
        } else {
          Text('这段时间还没有听歌，去听几首再来吧').fontSize(13).fontColor(C.TEXT3).width('100%')
        }
        Blank()
        HourBars({ hours: Stats.get().hours(this.period()), accent: this.accent, barH: 30 })
      }.width('100%').height('100%').padding(20)
    }
    .id(POSTER_ID)
    // 海报固定 320×540（竖版 9:15），截图输出尺寸就是它
    .width(320).height(540).borderRadius(24).clip(true).backgroundColor(C.INK)
  }
}

/** 海报上的一格数字（会随播放变，做成组件） */
@ComponentV2
struct StatCell {
  @Param v: string = '';
  @Param label: string = '';

  build() {
    Column({ space: 2 }) {
      Text(this.v).fontSize(17).fontWeight(FontWeight.Bold).fontColor(C.TEXT).maxLines(1)
      Text(this.label).fontSize(11).fontColor(C.TEXT3)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
