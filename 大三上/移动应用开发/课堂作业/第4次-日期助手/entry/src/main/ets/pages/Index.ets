import { curves, LengthMetrics, promptAction } from '@kit.ArkUI';
import { DateUtil, Milestone } from '../common/DateUtil';
import { Store, DateEvent, HistoryItem, CardData } from '../common/Store';

const PRIMARY: string = '#3F6FE0';
const VIOLET: string = '#7B5CE0';
const ORANGE: string = '#F08A3C';
const GREEN: string = '#22A06B';
const BG: string = '#EEF1F8';
const TEXT: string = '#1B1F2A';
const SUB: string = '#8A90A0';
const TYPE_NAMES: string[] = ['倒计时', '纪念日', '每年'];
const TYPE_COLORS: string[] = [PRIMARY, ORANGE, GREEN];
const TAB_TITLES: string[] = ['倒计时', '计算', '工具', '历史'];
const TAB_ICONS: string[] = ['⏳', '🧮', '🧰', '🕘'];

// 颜色加透明度：#RRGGBB + alpha(两位十六进制) → #AARRGGBB
function alpha(color: string, a: string): string {
  return '#' + a + color.substring(1);
}

@Entry
@Component
struct Index {
  @StorageProp('topH') topH: number = 36;
  @StorageProp('bottomH') bottomH: number = 20;
  @State curTab: number = 0;
  @State events: DateEvent[] = [];
  @State history: HistoryItem[] = [];
  // 日期差值
  @State diffA: string = DateUtil.today();
  @State diffB: string = DateUtil.addDays(DateUtil.today(), 100);
  @State diffResult: string = '';
  // 日期推算
  @State calcBase: string = DateUtil.today();
  @State calcN: string = '100';
  @State calcResult: string = '';
  // 工作日
  @State workA: string = DateUtil.today();
  @State workB: string = '2026-12-31';
  @State workResult: string = '';
  // 新增事件
  @State showAdd: boolean = false;
  @State newTitle: string = '';
  @State newDate: string = DateUtil.addDays(DateUtil.today(), 30);
  @State newType: number = 0;
  // 进度环入场动画：从 0 涨到目标值
  @State ringReady: boolean = false;
  private tabsController: TabsController = new TabsController();

  private ctx(): Context {
    return this.getUIContext().getHostContext() as Context;
  }

  aboutToAppear(): void {
    this.events = Store.loadEvents(this.ctx());
    if (this.events.length === 0) {
      this.events = this.sampleEvents();
      Store.saveEvents(this.ctx(), this.events);
    }
    this.history = Store.loadHistory(this.ctx());
    setTimeout(() => this.playRings(), 150);
  }

  // 弹窗打开时，返回键先关闭弹窗
  onBackPress(): boolean {
    if (this.showAdd) {
      this.animate(() => { this.showAdd = false; });
      return true;
    }
    return false;
  }

  private playRings(): void {
    this.ringReady = false;
    setTimeout(() => {
      this.getUIContext().animateTo({ duration: 900, curve: Curve.EaseOut }, () => {
        this.ringReady = true;
      });
    }, 16);
  }

  private sampleEvents(): DateEvent[] {
    const list: DateEvent[] = [];
    const add = (title: string, date: string, type: number, start: string) => {
      const e: DateEvent = new DateEvent();
      e.id = Date.now() + list.length;
      e.title = title;
      e.date = date;
      e.type = type;
      e.startDate = start;
      list.push(e);
    };
    add('距离毕业', '2027-06-30', 0, '2023-09-01');
    add('元旦', '2027-01-01', 0, '2026-01-01');
    add('春节', '2027-02-06', 0, '2026-02-17');
    add('我的生日', '2005-03-15', 2, '');
    add('在一起', '2025-05-20', 1, '');
    return list;
  }

  private pickDate(cur: string, done: (v: string) => void): void {
    this.getUIContext().showDatePickerDialog({
      start: new Date(1900, 0, 1),
      end: new Date(2100, 11, 31),
      selected: DateUtil.parse(cur),
      lunarSwitch: true,
      onDateAccept: (v: Date) => done(DateUtil.format(v))
    });
  }

  private record(kind: string, content: string): void {
    this.history = Store.addHistory(this.ctx(), kind, content);
  }

  private animate(fn: () => void): void {
    this.getUIContext().animateTo({ duration: 320, curve: curves.springMotion(0.4, 0.85) }, fn);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 背景：顶部淡彩渐变，铺满状态栏和导航条
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({ angle: 180, colors: [['#DCE5FF', 0], ['#EEF1F8', 0.35], [BG, 1]] })

      Tabs({ index: this.curTab, controller: this.tabsController }) {
        TabContent() { this.CountdownTab() }
        TabContent() { this.CalcTab() }
        TabContent() { this.ToolTab() }
        TabContent() { this.HistoryTab() }
      }
      .barHeight(0)
      .scrollable(true)
      .animationDuration(260)
      .width('100%')
      .height('100%')
      .onChange((i: number) => {
        this.curTab = i;
        if (i === 0 || i === 2) {
          this.playRings();
        }
      })

      this.BottomBar()

      // 状态栏遮罩：与背景顶部同色并向下渐隐，滚动内容不与时钟、信号图标重叠
      Column()
        .width('100%')
        .height(this.topH + 12)
        .linearGradient({ angle: 180, colors: [['#DCE5FF', 0], ['#DCE5FF', 0.7], ['#00DCE5FF', 1]] })
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.Transparent)

      if (this.showAdd) {
        this.AddDialog()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(BG)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  // 悬浮毛玻璃底栏，选中项带滑动胶囊
  @Builder
  BottomBar() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width('25%')
        .height(52)
        .borderRadius(26)
        .backgroundColor(alpha(PRIMARY, '1F'))
        .translate({ x: `${this.curTab * 100}%` })
        .animation({ duration: 300, curve: curves.springMotion(0.35, 0.8) })
      Row() {
        ForEach(TAB_TITLES, (t: string, i: number) => {
          Column({ space: 2 }) {
            Text(TAB_ICONS[i]).fontSize(this.curTab === i ? 20 : 18)
              .animation({ duration: 200 })
            Text(t).fontSize(11)
              .fontWeight(this.curTab === i ? FontWeight.Bold : FontWeight.Regular)
              .fontColor(this.curTab === i ? PRIMARY : SUB)
          }
          .layoutWeight(1)
          .height(52)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.curTab = i;
            this.tabsController.changeIndex(i);
          })
        }, (t: string) => t)
      }
      .width('100%')
    }
    .width('92%')
    .height(64)
    .padding(6)
    .borderRadius(32)
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
    .border({ width: 1, color: '#80FFFFFF' })
    .shadow({ radius: 24, color: '#1A2A3A7A', offsetY: 8 })
    .margin({ bottom: this.bottomH + 8 })
  }

  @Builder
  PageTitle(title: string, sub: string) {
    Column({ space: 4 }) {
      Text(title).fontSize(28).fontWeight(FontWeight.Bold).fontColor(TEXT)
      Text(sub).fontSize(13).fontColor(SUB)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding({ left: 4, right: 4, top: this.topH + 16, bottom: 0 })
  }

  @Builder
  DateField(label: string, value: string, onPick: () => void) {
    Row() {
      Text(label).fontSize(15).fontColor('#555B6A')
      Blank()
      Text(`${value}  ${DateUtil.weekday(value)}`).fontSize(15).fontColor(PRIMARY).fontWeight(FontWeight.Medium)
      Text('›').fontSize(20).fontColor('#B8BECC').margin({ left: 6 })
    }
    .width('100%')
    .height(48)
    .padding({ left: 12, right: 12 })
    .borderRadius(12)
    .backgroundColor('#F4F6FB')
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
    .onClick(onPick)
  }

  @Builder
  ActionButton(text: string, c1: string, c2: string, action: () => void) {
    Button() {
      Text(text).fontSize(16).fontWeight(FontWeight.Medium).fontColor(Color.White)
    }
    .type(ButtonType.Capsule)
    .width('100%')
    .height(46)
    .linearGradient({ angle: 90, colors: [[c1, 0], [c2, 1]] })
    .shadow({ radius: 14, color: alpha(c1, '55'), offsetY: 6 })
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.95 })
    .onClick(action)
  }

  @Builder
  ResultBox(text: string, color: string) {
    Text(text)
      .width('100%')
      .fontSize(16)
      .fontColor(color)
      .lineHeight(26)
      .padding(14)
      .borderRadius(12)
      .backgroundColor(alpha(color, '14'))
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -10 }))
        .animation({ duration: 280, curve: Curve.EaseOut }))
  }

  // ---------- 倒计时页 ----------
  @Builder
  CountdownTab() {
    List({ space: 12 }) {
      ListItem() { this.Hero() }
      ForEach(this.events, (e: DateEvent) => {
        ListItem() { this.EventCard(e) }
          .swipeAction({ end: { builder: () => { this.DeleteBtn(e.id) } } })
          .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ x: 40 })))
      }, (e: DateEvent) => e.id.toString())
      ListItem() { Column().height(this.bottomH + 96) }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
    .edgeEffect(EdgeEffect.Spring)
    .scrollBar(BarState.Off)
  }

  @Builder
  Hero() {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 4 }) {
          Text('日期助手').fontSize(28).fontWeight(FontWeight.Bold).fontColor(TEXT)
          Text(`${DateUtil.today()}  ${DateUtil.weekday(DateUtil.today())}`).fontSize(13).fontColor(SUB)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Button() {
          Text('+').fontSize(26).fontColor(Color.White).margin({ bottom: 3 })
        }
        .type(ButtonType.Circle)
        .width(46)
        .height(46)
        .linearGradient({ angle: 135, colors: [[PRIMARY, 0], [VIOLET, 1]] })
        .shadow({ radius: 14, color: alpha(PRIMARY, '55'), offsetY: 6 })
        .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.9 })
        .onClick(() => {
          this.newTitle = '';
          this.newType = 0;
          this.newDate = DateUtil.addDays(DateUtil.today(), 30);
          this.animate(() => { this.showAdd = true; });
        })
      }
      .width('100%')

      // 今日卡：渐变 + 农历 + 最近倒计时
      Column({ space: 6 }) {
        Text('今天 · 农历').fontSize(12).fontColor('#D9E2FF')
        Text(DateUtil.lunar(DateUtil.today())).fontSize(24).fontWeight(FontWeight.Bold).fontColor(Color.White)
        Text(this.nearestText()).fontSize(13).fontColor('#EEF2FF')
      }
      .width('100%')
      .padding(18)
      .borderRadius(20)
      .alignItems(HorizontalAlign.Start)
      .linearGradient({ angle: 120, colors: [[PRIMARY, 0], [VIOLET, 1]] })
      .shadow({ radius: 20, color: alpha(PRIMARY, '40'), offsetY: 8 })
    }
    .padding({ top: this.topH + 16, bottom: 4 })
  }

  private nearestText(): string {
    // 依赖 events，删除/新增后会随之刷新
    const c: CardData = Store.nearestOf(this.events);
    return c.date.length > 0 ? `最近：${c.title} 还有 ${c.days} 天` : '还没有倒计时，点右上角 + 新建';
  }

  @Builder
  DeleteBtn(id: number) {
    Row() {
      Text('删除').fontSize(15).fontColor(Color.White)
    }
    .height('100%')
    .padding({ left: 22, right: 22 })
    .margin({ left: 10 })
    .borderRadius(18)
    .backgroundColor('#E5484D')
    .onClick(() => {
      this.animate(() => {
        this.events = this.events.filter((x: DateEvent) => x.id !== id);
      });
      Store.saveEvents(this.ctx(), this.events);
      promptAction.openToast({ message: '已删除' });
    })
  }

  @Builder
  EventCard(e: DateEvent) {
    Row({ space: 12 }) {
      // 左侧色条
      Column().width(4).height(44).borderRadius(2).backgroundColor(TYPE_COLORS[e.type])
      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Text(TYPE_NAMES[e.type]).fontSize(11).fontColor(TYPE_COLORS[e.type])
            .backgroundColor(alpha(TYPE_COLORS[e.type], '1F'))
            .padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(8)
          Text(e.title).fontSize(17).fontWeight(FontWeight.Medium).fontColor(TEXT)
        }
        Text(`${Store.targetOf(e)} ${DateUtil.weekday(Store.targetOf(e))}`).fontSize(12).fontColor(SUB)
        Text(`农历 ${DateUtil.lunar(Store.targetOf(e))}`).fontSize(12).fontColor(SUB)
        if (e.type === 1) {
          Text(this.milestoneText(e.date)).fontSize(12).fontColor(ORANGE)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (e.type === 0 && e.startDate.length > 0) {
        Stack() {
          Progress({ value: this.ringReady ? this.progressOf(e) : 0, total: 100, type: ProgressType.Ring })
            .width(46).height(46).color(PRIMARY).backgroundColor('#E6ECFA').style({ strokeWidth: 5 })
          Text(`${this.progressOf(e)}%`).fontSize(10).fontColor('#555B6A')
        }
      }

      Column() {
        Text(this.daysText(e)).fontSize(30).fontWeight(FontWeight.Bold)
          .fontColor(TYPE_COLORS[e.type])
        Text(e.type === 1 ? '已经 / 天' : '还有 / 天').fontSize(11).fontColor(SUB)
      }
      .width(76) // 天数列固定宽度，左侧进度环在各卡片中对齐
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ left: 14, right: 16, top: 16, bottom: 16 })
    .borderRadius(18)
    .backgroundColor('#F7FFFFFF')
    .shadow({ radius: 16, color: '#122A3A7A', offsetY: 4 })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.97 })
  }

  private daysText(e: DateEvent): string {
    if (e.type === 1) {
      return (DateUtil.diffDays(e.date, DateUtil.today()) + 1).toString();
    }
    const left: number = DateUtil.diffDays(DateUtil.today(), Store.targetOf(e));
    return left >= 0 ? left.toString() : `过${-left}`;
  }

  private progressOf(e: DateEvent): number {
    const total: number = DateUtil.diffDays(e.startDate, e.date);
    if (total <= 0) {
      return 100;
    }
    const passed: number = DateUtil.diffDays(e.startDate, DateUtil.today());
    return Math.max(0, Math.min(100, Math.round(passed * 100 / total)));
  }

  private milestoneText(start: string): string {
    const m: Milestone = DateUtil.nextMilestone(start);
    if (m.day === 0) {
      return '已超过所有里程碑';
    }
    return m.remain === 0 ? `🎉 今天是第 ${m.day} 天！` : `下个里程碑：第 ${m.day} 天 · ${m.date} · 还有 ${m.remain} 天`;
  }

  @Builder
  AddDialog() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 遮罩
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#59101828')
        .transition(TransitionEffect.OPACITY.animation({ duration: 220 }))
        .onClick(() => this.animate(() => { this.showAdd = false; }))

      // 底部弹出面板
      Column({ space: 14 }) {
        Column().width(36).height(4).borderRadius(2).backgroundColor('#D5DAE5').alignSelf(ItemAlign.Center)
        Text('新建日子').fontSize(20).fontWeight(FontWeight.Bold).fontColor(TEXT)
        TextInput({ placeholder: '名称，如：距离考研', text: this.newTitle })
          .height(46)
          .backgroundColor('#F4F6FB')
          .onChange((v: string) => { this.newTitle = v; })
        Row({ space: 8 }) {
          ForEach(TYPE_NAMES, (name: string, i: number) => {
            Text(name)
              .fontSize(14)
              .fontColor(this.newType === i ? Color.White : '#4A5060')
              .padding({ left: 16, right: 16, top: 8, bottom: 8 })
              .borderRadius(18)
              .backgroundColor(this.newType === i ? TYPE_COLORS[i] : '#EEF1F7')
              .animation({ duration: 200 })
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
              .onClick(() => { this.newType = i; })
          }, (name: string) => name)
        }
        this.DateField(this.newType === 1 ? '起始日' : '日期', this.newDate,
          () => this.pickDate(this.newDate, (v: string) => { this.newDate = v; }))
        Text(`农历 ${DateUtil.lunar(this.newDate)}`).fontSize(12).fontColor(SUB)
        Row({ space: 12 }) {
          Button('取消')
            .type(ButtonType.Capsule)
            .height(44)
            .layoutWeight(1)
            .backgroundColor('#EEF1F7')
            .fontColor('#4A5060')
            .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
            .onClick(() => this.animate(() => { this.showAdd = false; }))
          Button('保存')
            .type(ButtonType.Capsule)
            .height(44)
            .layoutWeight(1)
            .linearGradient({ angle: 90, colors: [[PRIMARY, 0], [VIOLET, 1]] })
            .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.95 })
            .onClick(() => this.saveNew())
        }
      }
      .width('100%')
      .padding({ left: 22, right: 22, top: 10, bottom: this.bottomH + 22 })
      .borderRadius({ topLeft: 28, topRight: 28 })
      .backgroundColor(Color.White)
      .alignItems(HorizontalAlign.Start)
      .shadow({ radius: 30, color: '#26000000' })
      .transition(TransitionEffect.translate({ y: 500 })
        .animation({ duration: 360, curve: curves.springMotion(0.45, 0.9) }))
    }
    .width('100%')
    .height('100%')
  }

  private saveNew(): void {
    const title: string = this.newTitle.trim();
    if (title.length === 0) {
      promptAction.openToast({ message: '请输入名称' });
      return;
    }
    const e: DateEvent = new DateEvent();
    e.id = Date.now();
    e.title = title;
    e.date = this.newDate;
    e.type = this.newType;
    e.startDate = this.newType === 0 ? DateUtil.today() : '';
    this.animate(() => {
      this.events = [e].concat(this.events);
      this.showAdd = false;
    });
    Store.saveEvents(this.ctx(), this.events);
    this.record('新建', `${TYPE_NAMES[e.type]}「${title}」${e.date}`);
    promptAction.openToast({ message: '已添加' });
  }

  // ---------- 计算页 ----------
  @Builder
  CalcTab() {
    Scroll() {
      Column({ space: 14 }) {
        this.PageTitle('日期计算', '差值计算 · 日期推算')
        Column({ space: 12 }) { this.DiffCard() }.attributeModifier(new CardModifier())
        Column({ space: 12 }) { this.PushCard() }.attributeModifier(new CardModifier())
        Column().height(this.bottomH + 96)
      }
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .edgeEffect(EdgeEffect.Spring)
    .scrollBar(BarState.Off)
  }

  @Builder
  CardTitle(title: string, color: string) {
    Row({ space: 8 }) {
      Column().width(4).height(16).borderRadius(2).backgroundColor(color)
      Text(title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(TEXT)
    }
  }

  @Builder
  DiffCard() {
    this.CardTitle('日期差值', PRIMARY)
    this.DateField('开始日期', this.diffA, () => this.pickDate(this.diffA, (v: string) => { this.diffA = v; }))
    this.DateField('结束日期', this.diffB, () => this.pickDate(this.diffB, (v: string) => { this.diffB = v; }))
    this.ActionButton('计算相差天数', PRIMARY, VIOLET, () => {
      const d: number = DateUtil.diffDays(this.diffA, this.diffB);
      const abs: number = Math.abs(d);
      this.animate(() => {
        this.diffResult = `相差 ${abs} 天\n约 ${(abs / 7).toFixed(1)} 周 / ${DateUtil.diffYMD(this.diffA, this.diffB)}\n` +
          `其中工作日 ${DateUtil.workdays(this.diffA, this.diffB)} 天`;
      });
      this.record('差值', `${this.diffA} → ${this.diffB}：${abs} 天`);
    })
    if (this.diffResult.length > 0) {
      this.ResultBox(this.diffResult, PRIMARY)
    }
  }

  @Builder
  PushCard() {
    this.CardTitle('日期推算', VIOLET)
    this.DateField('基准日期', this.calcBase, () => this.pickDate(this.calcBase, (v: string) => { this.calcBase = v; }))
    Row({ space: 8 }) {
      Text('天数').fontSize(15).fontColor('#555B6A')
      TextInput({ text: this.calcN, placeholder: '负数为往前' })
        .type(InputType.NUMBER_DECIMAL)
        .layoutWeight(1)
        .height(44)
        .backgroundColor('#F4F6FB')
        .onChange((v: string) => { this.calcN = v; })
    }
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
      ForEach(['-100', '-30', '+7', '+30', '+100', '+365'], (s: string) => {
        Text(s)
          .fontSize(13)
          .fontColor(this.calcN === s.replace('+', '') ? Color.White : '#4A5060')
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .borderRadius(14)
          .backgroundColor(this.calcN === s.replace('+', '') ? VIOLET : '#EEF1F7')
          .animation({ duration: 180 })
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
          .onClick(() => { this.calcN = s.replace('+', ''); })
      }, (s: string) => s)
    }
    this.ActionButton('推算日期', VIOLET, PRIMARY, () => {
      const n: number = Number.parseInt(this.calcN);
      if (Number.isNaN(n)) {
        promptAction.openToast({ message: '请输入整数天数' });
        return;
      }
      const r: string = DateUtil.addDays(this.calcBase, n);
      this.animate(() => {
        this.calcResult = `${n >= 0 ? n + ' 天后' : -n + ' 天前'}是 ${r}\n${DateUtil.weekday(r)} · 农历${DateUtil.lunar(r)}`;
      });
      this.record('推算', `${this.calcBase} ${n >= 0 ? '+' : ''}${n} 天 = ${r}`);
    })
    if (this.calcResult.length > 0) {
      this.ResultBox(this.calcResult, VIOLET)
    }
  }

  // ---------- 工具页（特色功能） ----------
  @Builder
  ToolTab() {
    Scroll() {
      Column({ space: 14 }) {
        this.PageTitle('特色工具', '时间进度 · 工作日计算')
        Column({ space: 12 }) { this.YearProgressCard() }.attributeModifier(new CardModifier())
        Column({ space: 12 }) { this.WorkdayCard() }.attributeModifier(new CardModifier())
        Column().height(this.bottomH + 96)
      }
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .edgeEffect(EdgeEffect.Spring)
    .scrollBar(BarState.Off)
  }

  @Builder
  WorkdayCard() {
    this.CardTitle('工作日计算器', GREEN)
    Text('扣除周末与 2026 年法定节假日，计入调休上班日').fontSize(12).fontColor(SUB)
    this.DateField('开始', this.workA, () => this.pickDate(this.workA, (v: string) => { this.workA = v; }))
    this.DateField('结束', this.workB, () => this.pickDate(this.workB, (v: string) => { this.workB = v; }))
    this.ActionButton('计算工作日', GREEN, '#2BB5A0', () => {
      const w: number = DateUtil.workdays(this.workA, this.workB);
      const all: number = Math.abs(DateUtil.diffDays(this.workA, this.workB)) + 1;
      this.animate(() => {
        this.workResult = `共 ${all} 天\n工作日 ${w} 天 · 休息日 ${all - w} 天`;
      });
      this.record('工作日', `${this.workA} ~ ${this.workB}：工作日 ${w} 天`);
    })
    if (this.workResult.length > 0) {
      this.ResultBox(this.workResult, GREEN)
    }
  }

  @Builder
  YearProgressCard() {
    this.CardTitle('时间进度', ORANGE)
    Row() {
      this.Ring('今年', this.yearPercent(), PRIMARY)
      this.Ring('本月', this.monthPercent(), ORANGE)
      this.Ring('本周', this.weekPercent(), GREEN)
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceAround)
    Text(`今年已过去 ${DateUtil.diffDays(`${new Date().getFullYear()}-01-01`, DateUtil.today()) + 1} 天，` +
      `还剩 ${DateUtil.diffDays(DateUtil.today(), `${new Date().getFullYear()}-12-31`)} 天`)
      .fontSize(13).fontColor(SUB)
  }

  @Builder
  Ring(label: string, value: number, color: string) {
    Column({ space: 8 }) {
      Stack() {
        Progress({ value: this.ringReady ? value : 0, total: 100, type: ProgressType.Ring })
          .width(78).height(78).color(color).backgroundColor(alpha(color, '22')).style({ strokeWidth: 8 })
        Text(`${value}%`).fontSize(16).fontWeight(FontWeight.Bold).fontColor(TEXT)
      }
      Text(label).fontSize(13).fontColor('#555B6A')
    }
  }

  private yearPercent(): number {
    const y: number = new Date().getFullYear();
    const total: number = DateUtil.diffDays(`${y}-01-01`, `${y + 1}-01-01`);
    return Math.round((DateUtil.diffDays(`${y}-01-01`, DateUtil.today()) + 1) * 100 / total);
  }

  private monthPercent(): number {
    const d: Date = new Date();
    const total: number = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
    return Math.round(d.getDate() * 100 / total);
  }

  private weekPercent(): number {
    const w: number = new Date().getDay();
    return Math.round((w === 0 ? 7 : w) * 100 / 7);
  }

  // ---------- 历史页 ----------
  @Builder
  HistoryTab() {
    Column() {
      Row() {
        Column({ space: 4 }) {
          Text('历史记录').fontSize(28).fontWeight(FontWeight.Bold).fontColor(TEXT)
          Text(`共 ${this.history.length} 条`).fontSize(13).fontColor(SUB)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Text('清空')
          .fontSize(14)
          .fontColor('#E5484D')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .borderRadius(16)
          .backgroundColor('#1FE5484D')
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.92 })
          .onClick(() => this.confirmClear())
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: this.topH + 16, bottom: 12 })

      if (this.history.length === 0) {
        Column({ space: 10 }) {
          Text('🗂️').fontSize(44)
          Text('还没有记录').fontSize(15).fontColor('#555B6A')
          Text('去“计算”页算一算吧').fontSize(13).fontColor(SUB)
        }
        .margin({ top: 80 })
        .transition(TransitionEffect.OPACITY.animation({ duration: 300 }))
      }
      List({ space: 10 }) {
        ForEach(this.history, (h: HistoryItem) => {
          ListItem() {
            Row({ space: 12 }) {
              Text(h.kind)
                .fontSize(12)
                .fontColor(this.kindColor(h.kind))
                .backgroundColor(alpha(this.kindColor(h.kind), '1F'))
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(8)
              Column({ space: 4 }) {
                Text(h.content).fontSize(15).fontColor(TEXT)
                Text(h.time).fontSize(11).fontColor(SUB)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }
            .width('100%')
            .padding(14)
            .borderRadius(16)
            .backgroundColor('#F7FFFFFF')
            .shadow({ radius: 12, color: '#0F2A3A7A', offsetY: 3 })
          }
          .transition(TransitionEffect.OPACITY)
        }, (h: HistoryItem) => h.time + h.content)
        ListItem() { Column().height(this.bottomH + 96) }
      }
      .layoutWeight(1)
      .padding({ left: 16, right: 16 })
      .edgeEffect(EdgeEffect.Spring)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  private confirmClear(): void {
    if (this.history.length === 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '清空历史',
      message: `确定删除全部 ${this.history.length} 条记录吗？`,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '清空', fontColor: '#E5484D', action: () => {
          Store.clearHistory(this.ctx());
          this.animate(() => { this.history = []; });
        }
      }
    });
  }

  private kindColor(kind: string): string {
    if (kind === '推算') {
      return VIOLET;
    }
    if (kind === '工作日') {
      return GREEN;
    }
    if (kind === '新建') {
      return ORANGE;
    }
    return PRIMARY;
  }
}

// 统一卡片材质：半透明白 + 柔和投影
class CardModifier implements AttributeModifier<ColumnAttribute> {
  applyNormalAttribute(instance: ColumnAttribute): void {
    instance
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor('#F7FFFFFF')
      .shadow({ radius: 18, color: '#122A3A7A', offsetY: 4 })
      .alignItems(HorizontalAlign.Start)
  }
}
