import { DeepSeek, NewsItem } from '../common/DeepSeek';
import { Speaker } from '../common/Speaker';
import { Store } from '../common/Store';
import { ALL_CATEGORIES, Theme } from '../common/Theme';
import { DetailArg, DetailPage } from './Detail';

const WEEK: string[] = ['日', '一', '二', '三', '四', '五', '六'];

@Builder
function PageMap(name: string, param: Object) {
  if (name === 'detail') {
    DetailPage({ arg: param as DetailArg })
  }
}

/** 列表里的一条新闻：序号、标题、摘要、分类与时长、右侧朗读按钮 */
@ComponentV2
struct NewsRow {
  @Param @Require item: NewsItem;
  @Param @Require no: number;
  @Event onOpen: () => void = () => {
  };
  @Event onPlay: () => void = () => {
  };
  @Local sp: Speaker = Speaker.get();

  build() {
    Row({ space: 12 }) {
      Text(`${this.no}`)
        .fontSize(22).fontWeight(FontWeight.Bolder)
        .fontColor(this.sp.isPlaying(this.item.id) ? Theme.SEAL : '#D9D3C8')
        .width(24)
        .alignSelf(ItemAlign.Start)
      Column({ space: 4 }) {
        Text(this.item.title)
          .fontSize(16.5).fontWeight(FontWeight.Bold).fontColor(Theme.INK).lineHeight(23)
        Text(this.item.summary)
          .fontSize(13).fontColor(Theme.INK2).lineHeight(19)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text() {
          Span(`${this.item.category} · `)
          if (this.sp.isPlaying(this.item.id)) {
            Span('正在朗读').fontColor(Theme.SEAL)
          } else {
            Span(`${this.item.source || 'AI 整理'}`)
          }
        }
        .fontSize(11.5).fontColor(Theme.INK3).margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button({ type: ButtonType.Circle }) {
        SymbolGlyph(this.sp.isPlaying(this.item.id) ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
          .fontSize(18)
          .fontColor([this.sp.isPlaying(this.item.id) ? Theme.SEAL : Theme.INK])
      }
      .width(44).height(44)
      .backgroundColor(this.sp.isPlaying(this.item.id) ? Theme.SEAL_SOFT : Theme.FILL)
      .onClick(() => this.onPlay())
    }
    .width('100%')
    .padding({ top: 16, bottom: 16 })
    .border({ width: { bottom: 1 }, color: Theme.RULE })
    .onClick(() => this.onOpen())
  }
}

@Entry
@ComponentV2
struct Index {
  @Local store: Store = Store.get();
  @Local sp: Speaker = Speaker.get();
  @Local curTab: number = 0;
  @Local filter: string = '全部';
  @Local showLink: boolean = false;
  @Local linkText: string = '';
  @Local keyDraft: string = '';
  @Local keyState: string = '';
  private stack: NavPathStack = new NavPathStack();
  private tabs: TabsController = new TabsController();

  aboutToAppear(): void {
    this.keyDraft = this.store.apiKey;
  }

  private vp(px: number): number {
    return this.getUIContext().px2vp(px);
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2500 });
  }

  private shown(): NewsItem[] {
    if (this.filter === '全部') {
      return this.store.news;
    }
    return this.store.news.filter((n: NewsItem) => n.category === this.filter);
  }

  private openDetail(item: NewsItem, queue: NewsItem[]): void {
    const arg: DetailArg = { item: item, queue: queue };
    this.stack.pushPathByName('detail', arg);
  }

  private playItem(item: NewsItem, queue: NewsItem[]): void {
    if (this.sp.isPlaying(item.id)) {
      this.sp.pause();
      return;
    }
    const c = this.sp.current;
    if (c && c.id === item.id) {
      this.sp.toggle();
      return;
    }
    this.sp.play(queue, queue.findIndex((n: NewsItem) => n.id === item.id))
      .catch((e: Error) => this.toast(e.message));
  }

  private playAll(): void {
    const list = this.shown();
    if (list.length > 0) {
      this.sp.play(list, 0).catch((e: Error) => this.toast(e.message));
    }
  }

  private async generate(): Promise<void> {
    if (!this.store.apiKey) {
      this.switchTab(2);
      this.toast('先填写 DeepSeek API Key');
      return;
    }
    if (this.store.loading) {
      return;
    }
    this.store.loading = true;
    this.store.loadingText = 'DeepSeek 正在联网搜索今日热点…';
    try {
      const items = await DeepSeek.fetchHotNews(this.store.apiKey, this.store.count, this.store.cats);
      if (items.length === 0) {
        throw new Error('没有拿到新闻，请重试');
      }
      this.sp.pause();
      this.store.saveNews(items, DeepSeek.today());
      this.filter = '全部';
      this.toast(`已生成 ${items.length} 条今日热点`);
    } catch (e) {
      this.toast((e as Error).message);
    } finally {
      this.store.loading = false;
    }
  }

  private async readLink(): Promise<void> {
    const link = this.linkText.trim();
    if (!/^https?:\/\/\S+$/.test(link)) {
      this.toast('请粘贴以 http 开头的新闻链接');
      return;
    }
    if (!this.store.apiKey) {
      this.showLink = false;
      this.switchTab(2);
      this.toast('先填写 DeepSeek API Key');
      return;
    }
    this.showLink = false;
    this.store.loading = true;
    this.store.loadingText = 'DeepSeek 正在读取这篇报道…';
    try {
      const item = await DeepSeek.readLink(this.store.apiKey, link, ALL_CATEGORIES);
      this.store.addNews(item);
      this.linkText = '';
      this.filter = '全部';
      this.sp.play(this.store.news, 0).catch((e: Error) => this.toast(e.message));
    } catch (e) {
      this.toast((e as Error).message);
    } finally {
      this.store.loading = false;
    }
  }

  private async checkKey(): Promise<void> {
    this.store.apiKey = this.keyDraft.trim();
    this.store.saveSettings();
    if (!this.store.apiKey) {
      this.keyState = '';
      return;
    }
    this.keyState = '检测中…';
    try {
      await DeepSeek.ping(this.store.apiKey);
      this.keyState = 'ok';
    } catch (e) {
      this.keyState = (e as Error).message;
    }
  }

  // ───────────────────────── 热点页 ─────────────────────────

  @Builder
  Hero() {
    Stack({ alignContent: Alignment.TopEnd }) {
      // 右上角声波装饰，朗读时跳动
      Row({ space: 4 }) {
        ForEach([14, 30, 46, 26, 38, 18, 10], (h: number, i: number) => {
          Column()
            .width(4)
            .height(this.sp.playing ? h * (0.6 + ((i + this.sp.sIndex) % 3) * 0.25) : h)
            .borderRadius(2)
            .backgroundColor(Theme.SEAL)
            .animation({ duration: 400, curve: Curve.EaseOut })
        }, (h: number, i: number) => `${i}`)
      }
      .height(50)
      .opacity(0.3)
      .margin({ top: 14, right: 8 })

      Column() {
        if (this.store.news.length > 0) {
          Text(`今日热点\n${this.store.news.length} 条 · 约 ${Store.minutes(this.store.news, this.store.speed)} 分钟`)
            .fontSize(26).fontWeight(FontWeight.Bolder).fontColor(Theme.INK).lineHeight(34)
          Text(this.store.loading ? this.store.loadingText :
            `DeepSeek 联网整理 · ${this.store.news[0].time}`)
            .fontSize(13).fontColor('#8A5A4C').margin({ top: 6 })
        } else {
          Text(this.store.apiKey ? '一键获取\n今天的真实热点' : '先连上 DeepSeek\n再一键生成')
            .fontSize(26).fontWeight(FontWeight.Bolder).fontColor(Theme.INK).lineHeight(34)
          Text(this.store.loading ? this.store.loadingText :
            (this.store.apiKey ? 'AI 联网搜索当天新闻，整理成可朗读的稿件' : '在设置里填写 DeepSeek API Key'))
            .fontSize(13).fontColor('#8A5A4C').margin({ top: 6 })
        }

        Row({ space: 10 }) {
          if (this.store.news.length > 0) {
            Button() {
              Row({ space: 6 }) {
                SymbolGlyph(this.sp.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
                  .fontSize(18).fontColor([Color.White])
                Text(this.sp.playing ? '暂停' : '全部收听').fontSize(16).fontWeight(FontWeight.Bold).fontColor(Color.White)
              }
            }
            .height(48).padding({ left: 20, right: 22 })
            .backgroundColor(Theme.SEAL)
            .shadow({ radius: 16, color: '#88C8371F', offsetY: 6 })
            .onClick(() => this.sp.playing ? this.sp.pause() : this.playAll())
            .id('playAll')
          }
          Button() {
            Row({ space: 6 }) {
              if (this.store.loading) {
                LoadingProgress().width(20).height(20).color(this.store.news.length > 0 ? Theme.SEAL : Color.White)
              } else {
                SymbolGlyph(this.store.apiKey ? $r('sys.symbol.wand_and_stars') : $r('sys.symbol.key'))
                  .fontSize(18).fontColor([this.store.news.length > 0 ? Theme.INK : Color.White])
              }
              Text(this.store.loading ? '生成中' :
                (this.store.news.length > 0 ? '重新生成' : (this.store.apiKey ? '联网生成' : '去设置')))
                .fontSize(16).fontWeight(FontWeight.Bold)
                .fontColor(this.store.news.length > 0 ? Theme.INK : Color.White)
            }
          }
          .height(48).padding({ left: 18, right: 20 })
          .backgroundColor(this.store.news.length > 0 ? Color.White : Theme.SEAL)
          .border({ width: this.store.news.length > 0 ? 1 : 0, color: '#F0D4CA' })
          .onClick(() => {
            this.generate();
          })
          .id('generate')
        }
        .margin({ top: 18 })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
    }
    .width('100%')
    .padding(20)
    .borderRadius(24)
    .linearGradient({ angle: 135, colors: [['#FFF6EF', 0], ['#FBE3DA', 1]] })
    .border({ width: 1, color: '#F3D9CF' })
  }

  @Builder
  HomeTab() {
    Scroll() {
      Column() {
        Row() {
          Text('耳').fontSize(12).fontWeight(FontWeight.Bold).fontColor(Color.White)
            .width(22).height(22).textAlign(TextAlign.Center).borderRadius(6).backgroundColor(Theme.SEAL)
          Text('耳闻目睹').fontSize(17).fontWeight(FontWeight.Bolder).fontColor(Theme.INK).margin({ left: 7 })
          Blank()
          Text(this.todayText()).fontSize(12).fontColor(Theme.INK3)
        }
        .width('100%')
        .padding({ top: 8, bottom: 14 })

        this.Hero()

        // 链接朗读入口
        Row() {
          SymbolGlyph($r('sys.symbol.link')).fontSize(18).fontColor([Theme.INK2])
          Text('粘贴新闻链接，AI 读给你听').fontSize(14).fontColor(Theme.INK2).margin({ left: 8 }).layoutWeight(1)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([Theme.INK3])
        }
        .width('100%')
        .height(48)
        .padding({ left: 16, right: 14 })
        .margin({ top: 12 })
        .borderRadius(16)
        .backgroundColor(Color.White)
        .border({ width: 1, color: Theme.RULE })
        .onClick(() => this.showLink = true)
        .id('linkEntry')

        if (this.store.news.length > 0) {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(['全部'].concat(this.newsCats()), (c: string) => {
                Text(c)
                  .fontSize(14)
                  .fontColor(this.filter === c ? Color.White : Theme.INK2)
                  .fontWeight(this.filter === c ? FontWeight.Bold : FontWeight.Normal)
                  .padding({ left: 15, right: 15, top: 8, bottom: 8 })
                  .borderRadius(18)
                  .backgroundColor(this.filter === c ? Theme.INK : Theme.FILL)
                  .onClick(() => this.filter = c)
              }, (c: string) => c)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .margin({ top: 18, bottom: 2 })

          ForEach(this.shown(), (n: NewsItem, i: number) => {
            NewsRow({
              item: n, no: i + 1,
              onOpen: () => this.openDetail(n, this.shown()),
              onPlay: () => this.playItem(n, this.shown())
            })
          }, (n: NewsItem) => n.id)
        } else {
          this.Empty($r('sys.symbol.doc_text'), '还没有今天的新闻', '点上方按钮，DeepSeek 会联网搜索并整理成稿')
        }
      }
      .padding({
        left: 20, right: 20,
        top: this.vp(this.store.topPx) + 6,
        bottom: this.vp(this.store.bottomPx) + 180
      })
    }
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .width('100%').height('100%')
    .backgroundColor(Theme.PAPER)
    .bindSheet($$this.showLink, this.LinkSheet(), {
      height: 300,
      title: { title: '链接朗读' },
      // 弹出键盘时整个面板上移，输入框和按钮不被挡住
      keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_SCROLL,
      backgroundColor: Theme.PAPER
    })
  }

  @Builder
  LinkSheet() {
    Column({ space: 14 }) {
      Text('把新闻网页的链接粘贴进来，DeepSeek 读取全文后整理成稿并开始朗读。')
        .fontSize(13).fontColor(Theme.INK2).lineHeight(20)
      TextInput({ text: $$this.linkText, placeholder: 'https://' })
        .height(48).fontSize(15)
        .backgroundColor(Color.White)
        .border({ width: 1, color: Theme.RULE })
        .borderRadius(14)
        .type(InputType.URL)
        .enterKeyType(EnterKeyType.Go)
        .onSubmit(() => {
          this.readLink();
        })
        .id('linkInput')
      Button('读取并朗读')
        .width('100%').height(48)
        .fontSize(16).fontWeight(FontWeight.Bold)
        .backgroundColor(Theme.SEAL)
        .onClick(() => {
          this.readLink();
        })
        .id('linkGo')
    }
    .padding({ left: 20, right: 20, top: 4 })
  }

  @Builder
  Empty(icon: Resource, title: string, sub: string) {
    Column({ space: 8 }) {
      SymbolGlyph(icon).fontSize(44).fontColor([Theme.RULE])
      Text(title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(Theme.INK2).margin({ top: 6 })
      Text(sub).fontSize(13).fontColor(Theme.INK3).textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 56, bottom: 40 })
  }

  // ───────────────────────── 收藏页 ─────────────────────────

  @Builder
  FavTab() {
    Scroll() {
      Column() {
        Text('收藏').fontSize(26).fontWeight(FontWeight.Bolder).fontColor(Theme.INK)
          .width('100%').padding({ top: 10, bottom: 6 })
        if (this.store.favorites.length > 0) {
          Text(`${this.store.favorites.length} 条 · 约 ${Store.minutes(this.store.favorites, this.store.speed)} 分钟`)
            .fontSize(13).fontColor(Theme.INK3).width('100%').margin({ bottom: 4 })
          ForEach(this.store.favorites, (n: NewsItem, i: number) => {
            NewsRow({
              item: n, no: i + 1,
              onOpen: () => this.openDetail(n, this.store.favorites),
              onPlay: () => this.playItem(n, this.store.favorites)
            })
          }, (n: NewsItem) => n.id)
        } else {
          this.Empty($r('sys.symbol.bookmark'), '还没有收藏', '在新闻详情页点右上角书签即可收藏')
        }
      }
      .padding({ left: 20, right: 20, top: this.vp(this.store.topPx) + 6, bottom: this.vp(this.store.bottomPx) + 180 })
    }
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .width('100%').height('100%')
    .backgroundColor(Theme.PAPER)
  }

  // ───────────────────────── 设置页 ─────────────────────────

  @Builder
  GroupTitle(t: string) {
    Text(t).fontSize(12).fontColor(Theme.INK3).width('100%').padding({ left: 4, top: 18, bottom: 8 })
  }

  @Builder
  Cell(label: string) {
    Text(label).fontSize(15).fontColor(Theme.INK)
  }

  @Builder
  SettingsTab() {
    Scroll() {
      Column() {
        Text('设置').fontSize(26).fontWeight(FontWeight.Bolder).fontColor(Theme.INK)
          .width('100%').padding({ top: 10, bottom: 2 })

        this.GroupTitle('DeepSeek 接口')
        Column() {
          Row() {
            this.Cell('API Key')
            Blank()
            if (this.keyState === 'ok') {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.checkmark')).fontSize(14).fontColor([Theme.OK])
                Text('已连接').fontSize(12).fontColor(Theme.OK)
              }
            } else if (this.keyState) {
              Text(this.keyState).fontSize(12).fontColor(Theme.SEAL).maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 200 })
            }
          }
          .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 10 })

          Row({ space: 8 }) {
            TextInput({ text: $$this.keyDraft, placeholder: 'sk-…' })
              .type(InputType.Password)
              .fontSize(14)
              .height(44)
              .layoutWeight(1)
              .backgroundColor('#F6F4EF')
              .borderRadius(12)
              .onSubmit(() => {
                this.checkKey();
              })
              .id('keyInput')
            Button('保存')
              .height(44).fontSize(14).fontWeight(FontWeight.Bold)
              .backgroundColor(Theme.INK)
              .onClick(() => {
                this.checkKey();
              })
              .id('keySave')
          }
          .padding({ left: 16, right: 16, bottom: 14 })

          Row() {
            this.Cell('模型')
            Blank()
            Text('deepseek-flash · 联网搜索').fontSize(13).fontColor(Theme.INK3)
          }
          .width('100%').padding(16)
          .border({ width: { top: 1 }, color: Theme.RULE })
        }
        .backgroundColor(Color.White).borderRadius(18).border({ width: 1, color: Theme.RULE })

        this.GroupTitle('生成内容')
        Column() {
          Row() {
            this.Cell('每次生成条数')
            Blank()
            Row() {
              ForEach([5, 8, 10], (n: number) => {
                Text(`${n}`)
                  .fontSize(14)
                  .fontColor(this.store.count === n ? Theme.INK : Theme.INK2)
                  .fontWeight(this.store.count === n ? FontWeight.Bold : FontWeight.Normal)
                  .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                  .borderRadius(8)
                  .backgroundColor(this.store.count === n ? Color.White : Color.Transparent)
                  .shadow(this.store.count === n ? { radius: 3, color: '#1A000000', offsetY: 1 } :
                    { radius: 0, color: Color.Transparent })
                  .onClick(() => {
                    this.store.count = n;
                    this.store.saveSettings();
                  })
              }, (n: number) => `${n}`)
            }
            .padding(2).borderRadius(10).backgroundColor(Theme.FILL)
          }
          .width('100%').padding(16)
          .border({ width: { bottom: 1 }, color: Theme.RULE })

          Text('关注分类').fontSize(15).fontColor(Theme.INK).width('100%').padding({ left: 16, top: 14 })
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(ALL_CATEGORIES, (c: string) => {
              Text(c)
                .fontSize(14)
                .fontColor(this.store.cats.indexOf(c) >= 0 ? Color.White : Theme.INK2)
                .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                .borderRadius(16)
                .backgroundColor(this.store.cats.indexOf(c) >= 0 ? Theme.INK : Color.White)
                .border({ width: this.store.cats.indexOf(c) >= 0 ? 0 : 1, color: Theme.RULE })
                .margin({ right: 8, bottom: 8 })
                .onClick(() => this.store.toggleCat(c))
            }, (c: string) => c)
          }
          .padding({ left: 16, right: 8, top: 12, bottom: 8 })
        }
        .backgroundColor(Color.White).borderRadius(18).border({ width: 1, color: Theme.RULE })

        this.GroupTitle('朗读')
        Column() {
          this.SliderRow('语速', this.store.speed, `${this.store.speed.toFixed(1)}x`, (v: number) => {
            this.store.speed = Math.round(v * 10) / 10;
          })
          this.SliderRow('音调', this.store.pitch, this.store.pitch === 1 ? '标准' : this.store.pitch.toFixed(1),
            (v: number) => {
              this.store.pitch = Math.round(v * 10) / 10;
            })
          Row() {
            this.Cell('读完自动下一条')
            Blank()
            Toggle({ type: ToggleType.Switch, isOn: this.store.autoNext })
              .selectedColor('#34C759')
              .onChange((on: boolean) => {
                this.store.autoNext = on;
                this.store.saveSettings();
              })
          }
          .width('100%').padding({ left: 16, right: 12, top: 10, bottom: 10 })
        }
        .backgroundColor(Color.White).borderRadius(18).border({ width: 1, color: Theme.RULE })

        Button() {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.speaker_wave_2')).fontSize(18).fontColor([Color.White])
            Text('试听当前语速').fontSize(16).fontWeight(FontWeight.Bold).fontColor(Color.White)
          }
        }
        .width('100%').height(50)
        .margin({ top: 18 })
        .backgroundColor(Theme.INK)
        .onClick(() => {
          this.sp.preview('欢迎使用耳闻目睹，这是当前的语速和音调效果。')
            .catch((e: Error) => this.toast(e.message));
        })
        .id('preview')

        Text('新闻由 DeepSeek 联网检索真实报道后整理；朗读使用 HarmonyOS 系统文本转语音引擎。')
          .fontSize(11).fontColor(Theme.INK3).lineHeight(17).margin({ top: 14 }).width('100%')
      }
      .padding({ left: 20, right: 20, top: this.vp(this.store.topPx) + 6, bottom: this.vp(this.store.bottomPx) + 120 })
    }
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .width('100%').height('100%')
    .backgroundColor(Theme.PAPER)
  }

  @Builder
  SliderRow(label: string, value: number, shownText: string, change: (v: number) => void) {
    Row() {
      this.Cell(label)
      Slider({ value: value, min: 0.5, max: 2.0, step: 0.1 })
        .layoutWeight(1)
        .margin({ left: 12, right: 8 })
        .selectedColor(Theme.INK)
        .trackColor(Theme.RULE)
        .onChange((v: number, mode: SliderChangeMode) => {
          change(v);
          if (mode === SliderChangeMode.End) {
            this.store.saveSettings();
          }
        })
      Text(shownText).fontSize(13).fontColor(Theme.INK3).width(36).textAlign(TextAlign.End)
    }
    .width('100%').padding({ left: 16, right: 16, top: 6, bottom: 6 })
    .border({ width: { bottom: 1 }, color: Theme.RULE })
  }

  // ───────────────────────── 迷你播放条 ─────────────────────────

  @Builder
  MiniPlayer() {
    if (this.sp.current && this.curTab !== 2) {
      Stack({ alignContent: Alignment.Bottom }) {
        Row({ space: 10 }) {
          Column() {
            SymbolGlyph($r('sys.symbol.speaker_wave_2')).fontSize(20).fontColor([Color.White])
          }
          .width(42).height(42).borderRadius(21).backgroundColor(Theme.SEAL)
          .justifyContent(FlexAlign.Center)

          Column({ space: 2 }) {
            Text(this.sp.current.title).fontSize(14).fontWeight(FontWeight.Bold).fontColor(Theme.INK)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`第 ${this.sp.index + 1}/${this.sp.queue.length} 条 · ${this.store.speed}x`)
              .fontSize(11).fontColor(Theme.INK3)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.forward_end_fill')).fontSize(18).fontColor([Theme.INK])
          }
          .width(40).height(40).backgroundColor(Color.Transparent)
          .onClick(() => this.sp.nextItem())

          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(this.sp.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
              .fontSize(20).fontColor([Color.White])
          }
          .width(46).height(46).backgroundColor(Theme.INK)
          .onClick(() => this.sp.toggle())
          .id('miniToggle')
        }
        .width('100%').height(62)
        .padding({ left: 10, right: 8 })

        Progress({ value: this.sp.progress * 100, total: 100, type: ProgressType.Linear })
          .color(Theme.SEAL).backgroundColor(Theme.RULE)
          .style({ strokeWidth: 2 })
          .width('62%')
          .margin({ bottom: 4 })
      }
      .margin({ left: 16, right: 16, bottom: this.vp(this.store.bottomPx) + 88 })
      .borderRadius(31)
      .backgroundColor('#E6FFFFFF')
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      .border({ width: 1, color: '#E0D9CD' })
      .shadow({ radius: 26, color: '#40281E14', offsetY: 10 })
      .onClick(() => {
        const c = this.sp.current;
        if (c) {
          this.openDetail(c, this.sp.queue);
        }
      })
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 30 })).animation({ duration: 250 }))
      .id('miniPlayer')
    }
  }

  private newsCats(): string[] {
    const out: string[] = [];
    this.store.news.forEach((n: NewsItem) => {
      if (out.indexOf(n.category) < 0) {
        out.push(n.category);
      }
    });
    return out;
  }

  private todayText(): string {
    const d = new Date();
    return `${d.getMonth() + 1}月${d.getDate()}日 周${WEEK[d.getDay()]}`;
  }

  private switchTab(i: number): void {
    this.curTab = i;
    this.tabs.changeIndex(i);
    if (i === 2) {
      this.keyDraft = this.store.apiKey;
    }
  }

  /** 自绘悬浮胶囊页签里的一项：选中时浅红底 + 红色图标文字 */
  @Builder
  TabItem(i: number, icon: Resource, label: string) {
    Column({ space: 2 }) {
      SymbolGlyph(icon).fontSize(22).fontColor([this.curTab === i ? Theme.SEAL : Theme.INK2])
      Text(label).fontSize(11).fontWeight(FontWeight.Medium)
        .fontColor(this.curTab === i ? Theme.SEAL : Theme.INK2)
    }
    .justifyContent(FlexAlign.Center)
    .width(72).height(52)
    .borderRadius(26)
    .backgroundColor(this.curTab === i ? '#1AC8371F' : Color.Transparent)
    .animation({ duration: 200, curve: Curve.EaseOut })
    .onClick(() => this.switchTab(i))
    .id(`tab${i}`)
  }

  /** 液态玻璃胶囊：半透明白 + 系统模糊材质 + 细描边 + 投影，在纸白底上也有清楚轮廓 */
  @Builder
  TabBar() {
    Row() {
      this.TabItem(0, $r('sys.symbol.doc_text'), '热点')
      this.TabItem(1, $r('sys.symbol.bookmark'), '收藏')
      this.TabItem(2, $r('sys.symbol.gearshape'), '设置')
    }
    .justifyContent(FlexAlign.SpaceAround)
    .width(260).height(64)
    .padding({ left: 6, right: 6 })
    .borderRadius(32)
    .backgroundColor('#CCFFFFFF')
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
    .border({ width: 1, color: '#E0D9CD' })
    .shadow({ radius: 28, color: '#38281E14', offsetY: 10 })
    .margin({ bottom: this.vp(this.store.bottomPx) + 12 })
  }

  build() {
    Navigation(this.stack) {
      Stack({ alignContent: Alignment.Bottom }) {
        // 内容区用系统 Tabs（隐藏自带页签栏），页签由下面自绘的悬浮胶囊切换
        Tabs({ barPosition: BarPosition.End, index: this.curTab, controller: this.tabs }) {
          TabContent() {
            this.HomeTab()
          }

          TabContent() {
            this.FavTab()
          }

          TabContent() {
            this.SettingsTab()
          }
        }
        .barHeight(0)
        .scrollable(false)
        .animationDuration(0)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .width('100%').height('100%')

        // 底部渐隐：列表滚到胶囊下面时淡出，胶囊轮廓更清楚
        Column()
          .width('100%')
          .height(this.vp(this.store.bottomPx) + 110)
          .linearGradient({ angle: 180, colors: [['#00FBFAF7', 0], ['#E6FBFAF7', 0.55], ['#FFFBFAF7', 1]] })
          .hitTestBehavior(HitTestMode.Transparent)

        this.MiniPlayer()
        this.TabBar()

        // 状态栏遮罩：滚动时内容不和时间、电量叠在一起
        Column()
          .width('100%')
          .height(this.vp(this.store.topPx) + 6)
          .linearGradient({ angle: 180, colors: [['#FFFBFAF7', 0], ['#FFFBFAF7', 0.7], ['#00FBFAF7', 1]] })
          .hitTestBehavior(HitTestMode.Transparent)
          .position({ x: 0, y: 0 })
      }
      .width('100%').height('100%')
      .backgroundColor(Theme.PAPER)
    }
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .hideToolBar(true)
    .navDestination(PageMap)
    .backgroundColor(Theme.PAPER)
  }
}
