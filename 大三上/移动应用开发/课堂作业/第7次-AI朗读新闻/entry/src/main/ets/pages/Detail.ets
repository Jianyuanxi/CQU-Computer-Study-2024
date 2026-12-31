import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { NewsItem } from '../common/DeepSeek';
import { Speaker } from '../common/Speaker';
import { Store } from '../common/Store';
import { Theme } from '../common/Theme';

/** 跳转详情页带的参数：这条新闻 + 它所在的列表（读完可接着读下一条） */
export interface DetailArg {
  item: NewsItem;
  queue: NewsItem[];
}

const SPEEDS: number[] = [0.75, 1.0, 1.25, 1.5, 2.0];

@ComponentV2
export struct DetailPage {
  @Param @Require arg: DetailArg;
  @Local sp: Speaker = Speaker.get();
  @Local store: Store = Store.get();
  @Local fav: boolean = false;
  @Local localSentences: string[] = [];
  private stack?: NavPathStack;

  aboutToAppear(): void {
    this.fav = this.store.isFav(this.arg.item.id);
    this.localSentences = [this.arg.item.title + '。'].concat(Speaker.split(this.arg.item.content));
  }

  /** 正在读的是不是这一条 */
  private isMine(): boolean {
    const c = this.sp.current;
    return c !== undefined && c.id === this.arg.item.id;
  }

  private startHere(fromSentence: number): void {
    const q = this.arg.queue;
    let idx = q.findIndex((n: NewsItem) => n.id === this.arg.item.id);
    const queue = idx < 0 ? [this.arg.item] : q;
    idx = Math.max(idx, 0);
    this.sp.play(queue, idx).then(() => {
      if (fromSentence > 0) {
        this.sp.jump(fromSentence);
      }
    }).catch((e: Error) => this.toast(e.message));
  }

  private onBigButton(): void {
    if (this.isMine()) {
      this.sp.toggle();
    } else {
      this.startHere(0);
    }
  }

  private cycleSpeed(): void {
    const i = SPEEDS.indexOf(this.store.speed);
    this.store.speed = SPEEDS[(i + 1) % SPEEDS.length];
    this.store.saveSettings();
    // 新语速从下一句开始生效；正在读就从当前句重读，立刻听到变化
    if (this.isMine() && this.sp.playing) {
      this.sp.jump(this.sp.sIndex);
    }
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private async share(): Promise<void> {
    const it = this.arg.item;
    const data = new systemShare.SharedData({
      utd: uniformTypeDescriptor.UniformDataType.PLAIN_TEXT,
      content: `【${it.title}】${it.summary} ${it.url}`
    });
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    await new systemShare.ShareController(data).show(ctx, {
      previewMode: systemShare.SharePreviewMode.DEFAULT,
      selectionMode: systemShare.SelectionMode.SINGLE
    });
  }

  private openSource(): void {
    if (!this.arg.item.url) {
      return;
    }
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    ctx.openLink(this.arg.item.url).catch(() => this.toast('无法打开原文链接'));
  }

  @Builder
  RoundIcon(res: Resource, color: ResourceColor, action: () => void, key: string = '') {
    Button({ type: ButtonType.Circle }) {
      SymbolGlyph(res).fontSize(20).fontColor([color])
    }
    .width(40).height(40)
    .backgroundColor(Theme.FILL)
    .onClick(action)
    .id(key)
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        Scroll() {
          Column() {
            // 顶栏
            Row() {
              this.RoundIcon($r('sys.symbol.chevron_left'), Theme.INK, () => {
                this.stack?.pop();
              }, 'backBtn')
              Blank()
              this.RoundIcon(this.fav ? $r('sys.symbol.bookmark_fill') : $r('sys.symbol.bookmark'),
                this.fav ? Theme.SEAL : Theme.INK, () => {
                  this.fav = this.store.toggleFav(this.arg.item);
                  this.toast(this.fav ? '已收藏' : '已取消收藏');
                }, 'favBtn')
              Blank().width(10).layoutWeight(0)
              this.RoundIcon($r('sys.symbol.share'), Theme.INK, () => {
                this.share().catch(() => this.toast('分享失败'));
              })
            }
            .width('100%')
            .id('detailTop')

            Text(this.arg.item.category)
              .fontSize(12).fontColor(Theme.SEAL)
              .backgroundColor(Theme.SEAL_SOFT)
              .padding({ left: 10, right: 10, top: 3, bottom: 3 })
              .borderRadius(6)
              .margin({ top: 14 })
              .alignSelf(ItemAlign.Start)

            Text(this.arg.item.title)
              .fontSize(25).fontWeight(FontWeight.Bolder).fontColor(Theme.INK)
              .lineHeight(34)
              .margin({ top: 10, bottom: 8 })
              .width('100%')

            Text(`${this.arg.item.source || 'AI 整理'} · ${this.arg.item.time} · 约 ${this.arg.item.content.length} 字`)
              .fontSize(12).fontColor(Theme.INK3)
              .width('100%')
              .padding({ bottom: 14 })
              .border({ width: { bottom: 1 }, color: Theme.RULE })

            // 正文：逐句 Span，正在读的句子高亮、已读的变浅，点任意一句从那里开始读
            Text() {
              ForEach(this.localSentences, (s: string, i: number) => {
                if (i > 0) {
                  Span(s)
                    .fontColor(this.isMine() && i < this.sp.sIndex ? Theme.INK3 :
                      (this.isMine() && i === this.sp.sIndex ? Theme.INK : Theme.INK2))
                    .fontWeight(this.isMine() && i === this.sp.sIndex ? FontWeight.Medium : FontWeight.Normal)
                    .textBackgroundStyle({
                      color: this.isMine() && i === this.sp.sIndex ? Theme.HIGHLIGHT : Color.Transparent,
                      radius: 4
                    })
                    .onClick(() => {
                      if (this.isMine()) {
                        this.sp.jump(i);
                      } else {
                        this.startHere(i);
                      }
                    })
                }
              }, (s: string, i: number) => `${i}_${s.length}`)
            }
            .fontSize(17.5)
            .lineHeight(34)
            .margin({ top: 14 })
            .width('100%')

            if (this.arg.item.url) {
              Row() {
                SymbolGlyph($r('sys.symbol.link')).fontSize(16).fontColor([Theme.INK2])
                Text(`查看原文 · ${this.arg.item.source || '来源'}`)
                  .fontSize(14).fontColor(Theme.INK2).margin({ left: 6 }).layoutWeight(1)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([Theme.INK3])
              }
              .width('100%')
              .padding(14)
              .margin({ top: 20 })
              .borderRadius(14)
              .backgroundColor(Theme.FILL)
              .onClick(() => this.openSource())
            }

            Text('本文由 DeepSeek 联网检索后整理，以原文报道为准')
              .fontSize(11).fontColor(Theme.INK3).margin({ top: 12 })
          }
          .padding({
            left: 20, right: 20,
            top: this.getUIContext().px2vp(this.store.topPx) + 8,
            bottom: this.getUIContext().px2vp(this.store.bottomPx) + 190
          })
        }
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
        .width('100%').height('100%')

        this.PlayerBar()
      }
      .width('100%').height('100%')
      .backgroundColor(Theme.PAPER)
    }
    .hideTitleBar(true)
    .backgroundColor(Theme.PAPER)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onReady((ctx: NavDestinationContext) => {
      this.stack = ctx.pathStack;
    })
  }

  @Builder
  PlayerBar() {
    Column() {
      Progress({ value: this.isMine() ? this.sp.progress * 100 : 0, total: 100, type: ProgressType.Linear })
        .color(Theme.SEAL).backgroundColor(Theme.RULE)
        .style({ strokeWidth: 4 })
        .width('100%')
      Row() {
        Text(this.isMine() ? `第 ${this.sp.sIndex + 1} / ${this.sp.sentences.length} 句` :
          `共 ${this.localSentences.length} 句`)
          .fontSize(11).fontColor(Theme.INK3)
        Blank()
        Text(this.sp.error).fontSize(11).fontColor(Theme.SEAL)
      }
      .width('100%').margin({ top: 6 })

      Row() {
        Button(`${this.store.speed}x`)
          .fontSize(13).fontWeight(FontWeight.Bold).fontColor(Theme.INK)
          .backgroundColor(Color.White)
          .border({ width: 1, color: Theme.RULE })
          .height(34).padding({ left: 10, right: 10 })
          .onClick(() => this.cycleSpeed())
          .id('speedBtn')
        this.RoundIcon($r('sys.symbol.backward_end_fill'), Theme.INK, () => {
          if (this.isMine()) {
            this.sp.prevSentence();
          }
        })
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph(this.isMine() && this.sp.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
            .fontSize(28).fontColor([Color.White])
        }
        .width(66).height(66)
        .backgroundColor(Theme.SEAL)
        .shadow({ radius: 18, color: '#66C8371F', offsetY: 8 })
        .onClick(() => this.onBigButton())
        .id('bigPlay')
        this.RoundIcon($r('sys.symbol.forward_end_fill'), Theme.INK, () => {
          if (this.isMine()) {
            this.sp.nextSentence();
          }
        })
        this.RoundIcon($r('sys.symbol.arrow_counterclockwise'), Theme.INK, () => {
          if (this.isMine()) {
            this.sp.replay();
          } else {
            this.startHere(0);
          }
        })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .margin({ top: 8 })
    }
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .margin({ left: 12, right: 12, bottom: this.getUIContext().px2vp(this.store.bottomPx) + 12 })
    .borderRadius(30)
    .backgroundColor('#E6FFFFFF')
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
    .border({ width: 1, color: '#E0D9CD' })
    .shadow({ radius: 30, color: '#33281E14', offsetY: 12 })
  }
}
