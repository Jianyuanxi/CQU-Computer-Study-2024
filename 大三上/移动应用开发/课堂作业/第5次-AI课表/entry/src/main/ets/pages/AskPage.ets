// 问课表：自然语言查询。先本地规则解析，解析不了再问大模型
import { Course, Palette } from '../model/Course';
import { store } from '../common/CourseStore';
import { TermClock, localAnswer, llmAnswer, Answer } from '../service/QueryEngine';

class ChatMsg {
  id: number = 0;
  mine: boolean = false;
  text: string = '';
  source: string = '';
}

@Entry
@Component
struct AskPage {
  @State msgs: ChatMsg[] = [];
  @State input: string = '';
  @State busy: boolean = false;
  private courses: Course[] = [];
  private seq: number = 0;
  private scroller: Scroller = new Scroller();
  private chips: string[] = ['今天有什么课', '明天上午有课吗', '本周还剩几节课', '高等数学在哪上', '这学期哪天课最多'];

  async aboutToAppear(): Promise<void> {
    this.courses = await store.all();
    this.push(false, this.courses.length === 0 ? '还没有课程，先去导入课表吧。' :
      `我记得你的 ${this.courses.length} 条上课记录。想问什么？`, '');
  }

  push(mine: boolean, text: string, source: string): void {
    const m = new ChatMsg();
    m.id = ++this.seq;
    m.mine = mine;
    m.text = text;
    m.source = source;
    this.msgs = this.msgs.concat([m]);
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Bottom);
    }, 50);
  }

  async ask(q: string): Promise<void> {
    const text = q.trim();
    if (!text || this.busy) {
      return;
    }
    this.input = '';
    this.push(true, text, '');
    const clk = TermClock.now(store.settings.termStart);
    const local: Answer | null = localAnswer(text, this.courses, clk);
    if (local) {
      this.push(false, local.text, local.source);
      return;
    }
    if (!store.settings.keyA) {
      this.push(false, '这个问题本地规则答不了，需要在设置里填写智谱 API Key 后交给大模型。', '');
      return;
    }
    this.busy = true;
    try {
      const a = await llmAnswer(text, this.courses, clk, store.settings);
      this.push(false, a.text, a.source);
    } catch (e) {
      this.push(false, '大模型请求失败：' + (e as Error).message, '');
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(22).fontColor([Palette.INK]).padding(6)
          .onClick(() => this.getUIContext().getRouter().back())
        Text('问课表').fontSize(20).fontWeight(FontWeight.Bolder).fontColor(Palette.INK)
      }
      .width('100%').padding({ left: 10, right: 20, top: 8, bottom: 4 })
      .border({ width: { bottom: 1.5 }, color: Palette.INK })

      List({ scroller: this.scroller, space: 12 }) {
        ForEach(this.msgs, (m: ChatMsg) => {
          ListItem() {
            Column() {
              Text(m.text).fontSize(15).lineHeight(22)
                .fontColor(m.mine ? Palette.INK : Palette.INK)
                .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                .backgroundColor(m.mine ? Palette.YELLOW : Palette.PAPER)
                .border({ width: m.mine ? 0 : 1.5, color: Palette.INK })
                .borderRadius(8)
                .constraintSize({ maxWidth: '82%' })
              if (m.source) {
                Text(m.source).fontSize(11).fontColor(Palette.MUTE).margin({ top: 3 })
              }
            }
            .width('100%')
            .alignItems(m.mine ? HorizontalAlign.End : HorizontalAlign.Start)
          }
        }, (m: ChatMsg) => String(m.id))
        if (this.busy) {
          ListItem() {
            Row() {
              LoadingProgress().width(20).height(20).color(Palette.INK)
              Text('大模型思考中…').fontSize(13).fontColor(Palette.MUTE).margin({ left: 6 })
            }
          }
        }
      }
      .layoutWeight(1).padding({ left: 16, right: 16, top: 12 }).scrollBar(BarState.Off)

      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.chips, (c: string) => {
            Text(c).fontSize(13).fontColor(Palette.INK)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .border({ width: 1, color: Palette.INK }).borderRadius(16)
              .onClick(() => {
                this.ask(c);
              })
          }, (c: string) => c)
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').margin({ bottom: 8 })

      Row() {
        TextInput({ placeholder: '比如：周五下午有什么课', text: this.input })
          .layoutWeight(1).height(44).backgroundColor(Palette.PAPER).borderRadius(8)
          .border({ width: 1.5, color: Palette.INK })
          .onChange((v: string) => {
            this.input = v;
          })
          .onSubmit(() => {
            this.ask(this.input);
          })
        Button() {
          SymbolGlyph($r('sys.symbol.paperplane')).fontSize(20).fontColor([Palette.INK])
        }
        .width(44).height(44).margin({ left: 8 }).borderRadius(8).backgroundColor(Palette.YELLOW)
        .onClick(() => {
          this.ask(this.input);
        })
      }
      .width('100%').padding({ left: 16, right: 16, bottom: 12 })
    }
    .width('100%').height('100%').backgroundColor(Palette.PAPER)
  }
}
