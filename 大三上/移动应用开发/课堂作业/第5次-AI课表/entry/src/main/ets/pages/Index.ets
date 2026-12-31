// 首页：今日 / 周课表 / 全部课程 / 统计 / 设置 五个 Tab，外加课程编辑面板
import { promptAction } from '@kit.ArkUI';
import {
  Course, newCourse, copyCourse, SECTION_START, SECTION_END, SECTION_COUNT, WEEKDAY_NAMES, HIGHLIGHTS, Palette,
  sectionHours, shortName
} from '../model/Course';
import { store } from '../common/CourseStore';
import { TermClock, dayCourses, inWeek, dateOf, toMin } from '../service/QueryEngine';
import { Marker } from '../components/Marker';

const ROW_H: number = 46;

class TabInfo {
  label: string = '';
  icon: Resource;

  constructor(label: string, icon: Resource) {
    this.label = label;
    this.icon = icon;
  }
}

class CourseStat {
  name: string = '';
  hours: number = 0;
  color: number = 0;
}

@Entry
@Component
struct Index {
  @State tab: number = 0;
  @State courses: Course[] = [];
  @State clk: TermClock = new TermClock();
  @State selDay: number = 1;
  @State viewWeek: number = 1;
  @State keyword: string = '';
  @State showEdit: boolean = false;
  @State editing: Course = newCourse();
  // 设置表单
  @State fTermStart: string = '';
  @State fTotalWeeks: string = '16';
  @State fKeyA: string = '';
  @State fModelA: string = '';
  @State fKeyB: string = '';
  @State fModelB: string = '';
  @State fProviderB: string = 'modelscope';
  @StorageLink('storeReady') @Watch('onReady') storeReady: boolean = false;
  private inited: boolean = false;
  private timer: number = -1;
  private tabs: TabInfo[] = [
    new TabInfo('今日', $r('sys.symbol.sun_max')),
    new TabInfo('周课表', $r('sys.symbol.calendar')),
    new TabInfo('全部', $r('sys.symbol.list_bullet')),
    new TabInfo('统计', $r('sys.symbol.square_grid_2x2')),
    new TabInfo('设置', $r('sys.symbol.gearshape'))
  ];

  aboutToAppear(): void {
    if (this.storeReady) {
      this.reload();
    }
    this.timer = setInterval(() => {
      this.clk = TermClock.now(store.settings.termStart);
    }, 30000);
  }

  aboutToDisappear(): void {
    clearInterval(this.timer);
  }

  onPageShow(): void {
    if (this.storeReady) {
      this.reload();
    }
  }

  onReady(): void {
    if (this.storeReady) {
      this.reload();
    }
  }

  async reload(): Promise<void> {
    this.courses = await store.all();
    this.clk = TermClock.now(store.settings.termStart);
    if (!this.inited) {
      this.inited = true;
      this.selDay = this.clk.weekday;
      this.viewWeek = Math.min(Math.max(this.clk.week, 1), store.settings.totalWeeks);
    }
    const s = store.settings;
    this.fTermStart = s.termStart;
    this.fTotalWeeks = String(s.totalWeeks);
    this.fKeyA = s.keyA;
    this.fModelA = s.modelA;
    this.fKeyB = s.keyB;
    this.fModelB = s.modelB;
    this.fProviderB = s.providerB;
  }

  toast(msg: string): void {
    promptAction.showToast({ message: msg, duration: 1800 });
  }

  openEdit(c: Course): void {
    this.editing = copyCourse(c);
    this.showEdit = true;
  }

  openNew(): void {
    const c = newCourse();
    c.weekday = this.selDay;
    this.editing = c;
    this.showEdit = true;
  }

  colorFor(name: string): number {
    for (const c of this.courses) {
      if (shortName(c.name) === shortName(name)) {
        return c.color;
      }
    }
    return this.courseNames().length % HIGHLIGHTS.length;
  }

  async saveEdit(): Promise<void> {
    const c = this.editing;
    c.name = c.name.trim();
    if (!c.name) {
      this.toast('请填写课程名');
      return;
    }
    if (c.weekday < 1 || c.weekday > 7 || c.startSection < 1 || c.endSection > SECTION_COUNT ||
      c.startSection > c.endSection || c.startWeek < 1 || c.startWeek > c.endWeek) {
      this.toast('星期、节次或周次不正确');
      return;
    }
    if (c.id === 0) {
      c.color = this.colorFor(c.name);
      await store.insert(c);
    } else {
      await store.update(c);
    }
    this.showEdit = false;
    await this.reload();
    this.toast('已保存');
  }

  async deleteEdit(): Promise<void> {
    if (this.editing.id !== 0) {
      await store.remove(this.editing.id);
    }
    this.showEdit = false;
    await this.reload();
    this.toast('已删除');
  }

  courseNames(): string[] {
    const names: string[] = [];
    for (const c of this.courses) {
      const n = shortName(c.name);
      if (names.indexOf(n) < 0) {
        names.push(n);
      }
    }
    return names;
  }

  weekSections(week: number): number {
    return this.courses.filter((c: Course) => inWeek(c, week))
      .reduce((s: number, c: Course) => s + sectionHours(c), 0);
  }

  isNow(c: Course): boolean {
    if (this.selDay !== this.clk.weekday) {
      return false;
    }
    const m = this.clk.minutes;
    return m >= toMin(SECTION_START[c.startSection - 1]) && m < toMin(SECTION_END[c.endSection - 1]);
  }

  isDone(c: Course): boolean {
    if (this.selDay !== this.clk.weekday) {
      return false;
    }
    return this.clk.minutes >= toMin(SECTION_END[c.endSection - 1]);
  }

  nowProgress(c: Course): number {
    const s = toMin(SECTION_START[c.startSection - 1]);
    const e = toMin(SECTION_END[c.endSection - 1]);
    return Math.round((this.clk.minutes - s) * 100 / (e - s));
  }

  dayDate(day: number): Date {
    return dateOf(store.settings.termStart, this.clk.week, day);
  }

  // ---------------- 今日 ----------------
  @Builder
  TodayTab() {
    Scroll() {
      Column() {
        Text(`第 ${this.clk.week} 周 · 2026 秋季学期`)
          .fontSize(13).fontColor(Palette.MUTE).margin({ top: 8 })
        Row() {
          Text(`${this.dayDate(this.selDay).getMonth() + 1}月${this.dayDate(this.selDay).getDate()}日`)
            .fontSize(40).fontWeight(FontWeight.Bolder).fontColor(Palette.INK)
          Text('周' + WEEKDAY_NAMES[this.selDay - 1])
            .fontSize(18).fontWeight(FontWeight.Medium).fontColor(Palette.INK2).margin({ left: 10, bottom: 7 })
        }
        .alignItems(VerticalAlign.Bottom)
        .margin({ top: 2 })

        Row() {
          SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(18).fontColor([Palette.INK2])
          Text('问问课表：明天有什么课？')
            .fontSize(15).fontColor(Palette.MUTE).margin({ left: 8 }).layoutWeight(1)
          Text('AI').fontSize(12).fontWeight(FontWeight.Bold).fontColor(Palette.INK)
            .backgroundColor(Palette.YELLOW).borderRadius(4).padding({ left: 6, right: 6, top: 2, bottom: 2 })
        }
        .width('100%').height(46).padding({ left: 14, right: 12 }).margin({ top: 16 })
        .border({ width: 1.5, color: Palette.INK }).borderRadius(8)
        .onClick(() => {
          this.getUIContext().getRouter().pushUrl({ url: 'pages/AskPage' });
        })

        // 7 天日期条
        Row() {
          ForEach([1, 2, 3, 4, 5, 6, 7], (d: number) => {
            Column() {
              Text(WEEKDAY_NAMES[d - 1]).fontSize(12)
                .fontColor(d === this.selDay ? Palette.PAPER : Palette.MUTE)
              Text(String(this.dayDate(d).getDate())).fontSize(17).fontWeight(FontWeight.Bold).margin({ top: 2 })
                .fontColor(d === this.selDay ? Palette.PAPER : Palette.INK)
              Row().width(14).height(3).borderRadius(2).margin({ top: 3 })
                .backgroundColor(d === this.clk.weekday ? Palette.YELLOW : '#00000000')
            }
            .layoutWeight(1).padding({ top: 7, bottom: 6 }).borderRadius(8)
            .backgroundColor(d === this.selDay ? Palette.INK : '#00000000')
            .onClick(() => {
              this.selDay = d;
            })
          }, (d: number) => String(d))
        }
        .width('100%').margin({ top: 16 })

        Row() {
          Text('节次').fontSize(12).fontColor(Palette.MUTE).width(64)
          Text('课程').fontSize(12).fontColor(Palette.MUTE).layoutWeight(1)
        }
        .width('100%').margin({ top: 18 }).padding({ bottom: 6 })
        .border({ width: { bottom: 1.5 }, color: Palette.INK })

        if (dayCourses(this.courses, this.clk.week, this.selDay).length === 0) {
          Column() {
            Text(this.courses.length === 0 ? '还没有课程' : '这天没有课').fontSize(18).fontWeight(FontWeight.Bold)
              .fontColor(Palette.INK)
            Text(this.courses.length === 0 ? '拍一张教务网课表，交给两个大模型识别' : '可以安排自习，或者问问课表别的日子')
              .fontSize(13).fontColor(Palette.MUTE).margin({ top: 6 })
            if (this.courses.length === 0) {
              Button('导入课表').fontColor(Palette.INK).fontWeight(FontWeight.Bold)
                .backgroundColor(Palette.YELLOW).borderRadius(8).height(40).margin({ top: 14 })
                .onClick(() => {
                  this.getUIContext().getRouter().pushUrl({ url: 'pages/ImportPage' });
                })
            }
          }
          .width('100%').padding({ top: 48, bottom: 48 })
        } else {
          ForEach(dayCourses(this.courses, this.clk.week, this.selDay), (c: Course) => {
            this.CourseRow(c)
          }, (c: Course) => `${c.id}-${this.selDay}-${this.clk.week}`)
        }
      }
      .padding({ left: 20, right: 20, bottom: 20 })
      .alignItems(HorizontalAlign.Start)
    }
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .height('100%')
  }

  @Builder
  CourseRow(c: Course) {
    Row() {
      Column() {
        Text(`${c.startSection}-${c.endSection}`).fontSize(16).fontWeight(FontWeight.Bold).fontColor(Palette.INK)
        Text(SECTION_START[c.startSection - 1]).fontSize(12).fontColor(Palette.MUTE).margin({ top: 2 })
      }
      .width(64).alignItems(HorizontalAlign.Start)

      Column() {
        Marker({ label: c.name, colorIdx: c.color, fontPx: 17 })
        Text(`${c.location} · ${c.teacher}`).fontSize(13).fontColor(Palette.INK2).margin({ top: 5 })
        if (this.isNow(c)) {
          Row() {
            Text('正在上').fontSize(11).fontWeight(FontWeight.Bold).fontColor(Palette.PAPER)
              .backgroundColor(Palette.INK).borderRadius(4).padding({ left: 6, right: 6, top: 2, bottom: 2 })
            Progress({ value: this.nowProgress(c), total: 100, type: ProgressType.Linear })
              .color(Palette.INK).backgroundColor(Palette.SOFT).layoutWeight(1).margin({ left: 8 })
            Text(`至 ${SECTION_END[c.endSection - 1]}`).fontSize(11).fontColor(Palette.MUTE).margin({ left: 8 })
          }
          .width('100%').margin({ top: 8 })
        }
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)
    }
    .width('100%').padding({ top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Top)
    .border({ width: { bottom: 1 }, color: Palette.SOFT })
    .opacity(this.isDone(c) ? 0.4 : 1)
    .onClick(() => this.openEdit(c))
  }

  // ---------------- 周课表 ----------------
  @Builder
  WeekTab() {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(20).fontColor([Palette.INK])
          .padding(8).onClick(() => {
          this.viewWeek = Math.max(1, this.viewWeek - 1);
        })
        Column() {
          Text(`第 ${this.viewWeek} 周`).fontSize(20).fontWeight(FontWeight.Bolder).fontColor(Palette.INK)
          Text(this.viewWeek === this.clk.week ? '本周' : `本周是第 ${this.clk.week} 周`)
            .fontSize(12).fontColor(Palette.MUTE)
        }
        .layoutWeight(1)
        .onClick(() => {
          this.viewWeek = this.clk.week;
        })

        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(20).fontColor([Palette.INK])
          .padding(8).onClick(() => {
          this.viewWeek = Math.min(store.settings.totalWeeks, this.viewWeek + 1);
        })
      }
      .width('100%').padding({ left: 12, right: 12, top: 8 })

      Row() {
        Text('').width(24)
        ForEach([1, 2, 3, 4, 5, 6, 7], (d: number) => {
          Column() {
            Text(WEEKDAY_NAMES[d - 1]).fontSize(13).fontWeight(FontWeight.Bold).fontColor(Palette.INK)
            Text(String(dateOf(store.settings.termStart, this.viewWeek, d).getDate()))
              .fontSize(10).fontColor(Palette.MUTE)
            Row().width(16).height(3).borderRadius(2).margin({ top: 2 })
              .backgroundColor(this.viewWeek === this.clk.week && d === this.clk.weekday ? Palette.YELLOW : '#00000000')
          }
          .layoutWeight(1)
        }, (d: number) => String(d))
      }
      .width('100%').padding({ left: 6, right: 6, top: 10, bottom: 6 })
      .border({ width: { bottom: 1.5 }, color: Palette.INK })

      Scroll() {
        Row() {
          Column() {
            ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11], (n: number) => {
                Text(String(n)).fontSize(11).fontColor(Palette.MUTE).height(ROW_H).width(24)
                  .textAlign(TextAlign.Center)
              }, (n: number) => String(n))
          }
          .width(24)

          ForEach([1, 2, 3, 4, 5, 6, 7], (d: number) => {
            Stack({ alignContent: Alignment.TopStart }) {
              Column() {
                ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11], (n: number) => {
                  Row().width('100%').height(ROW_H)
                    .border({ width: { bottom: n === 4 || n === 8 ? 1 : 0.5 }, color: n === 4 || n === 8 ? '#C9C9C4' : Palette.SOFT })
                }, (n: number) => String(n))
              }

              ForEach(this.courses.filter((c: Course) => c.weekday === d), (c: Course) => {
                Column() {
                  Text(shortName(c.name)).fontSize(11).fontWeight(FontWeight.Bold).fontColor(Palette.INK)
                    .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(c.location.replace('A区', '').replace('D区', '')).fontSize(9).fontColor(Palette.INK2)
                    .margin({ top: 2 }).maxLines(2)
                }
                .position({ x: 0, y: (c.startSection - 1) * ROW_H + 1 })
                .width('100%').height(sectionHours(c) * ROW_H - 3)
                .padding(3).borderRadius(4)
                .alignItems(HorizontalAlign.Start)
                .backgroundColor(HIGHLIGHTS[c.color % HIGHLIGHTS.length])
                .opacity(inWeek(c, this.viewWeek) ? 1 : 0.3)
                .onClick(() => this.openEdit(c))
              }, (c: Course) => `${c.id}-${this.viewWeek}`)
            }
            .layoutWeight(1).height(ROW_H * SECTION_COUNT).padding({ left: 1, right: 1 })
          }, (d: number) => String(d))
        }
        .width('100%').padding({ left: 6, right: 6 })
        .alignItems(VerticalAlign.Top)
      }
      .layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)

      Text('淡色块：本周不上的课').fontSize(11).fontColor(Palette.MUTE).padding(6)
    }
    .height('100%')
  }

  // ---------------- 全部课程 ----------------
  @Builder
  AllTab() {
    Column() {
      Row() {
        Text('全部课程').fontSize(24).fontWeight(FontWeight.Bolder).fontColor(Palette.INK).layoutWeight(1)
        Text(`${this.courseNames().length} 门`).fontSize(13).fontColor(Palette.MUTE)
      }
      .width('100%').padding({ top: 10 })

      TextInput({ placeholder: '搜课程、老师、教室', text: this.keyword })
        .height(42).margin({ top: 12 }).borderRadius(8).backgroundColor(Palette.PAPER)
        .border({ width: 1.5, color: Palette.INK })
        .onChange((v: string) => {
          this.keyword = v;
        })

      Row({ space: 10 }) {
        Button() {
          Row() {
            SymbolGlyph($r('sys.symbol.picture')).fontSize(16).fontColor([Palette.INK])
            Text('拍照导入').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Palette.INK).margin({ left: 6 })
          }
        }
        .layoutWeight(1).height(40).borderRadius(8).backgroundColor(Palette.YELLOW)
        .onClick(() => {
          this.getUIContext().getRouter().pushUrl({ url: 'pages/ImportPage' });
        })

        Button() {
          Row() {
            SymbolGlyph($r('sys.symbol.plus')).fontSize(16).fontColor([Palette.INK])
            Text('手动添加').fontSize(14).fontWeight(FontWeight.Bold).fontColor(Palette.INK).margin({ left: 6 })
          }
        }
        .type(ButtonType.Normal)
        .layoutWeight(1).height(40).borderRadius(8).backgroundColor(Palette.PAPER)
        .border({ width: 1.5, color: Palette.INK, radius: 8 })
        .onClick(() => this.openNew())
      }
      .width('100%').margin({ top: 10 })

      List() {
        ForEach(this.filteredNames(), (name: string) => {
          ListItem() {
            this.CourseGroup(name)
          }
        }, (name: string) => name)
      }
      .layoutWeight(1).margin({ top: 8 }).scrollBar(BarState.Off)
    }
    .padding({ left: 20, right: 20 })
    .height('100%')
  }

  filteredNames(): string[] {
    const k = this.keyword.trim();
    return this.courseNames().filter((n: string) => {
      if (!k) {
        return true;
      }
      return this.courses.some((c: Course) => shortName(c.name) === n &&
        (c.name.includes(k) || c.teacher.includes(k) || c.location.includes(k)));
    });
  }

  @Builder
  CourseGroup(name: string) {
    Column() {
      Marker({ label: name, colorIdx: this.colorFor(name), fontPx: 17 })
      ForEach(this.courses.filter((c: Course) => shortName(c.name) === name), (c: Course) => {
        Row() {
          Text(`周${WEEKDAY_NAMES[c.weekday - 1]}  ${c.startSection}-${c.endSection}节`)
            .fontSize(13).fontColor(Palette.INK).width(112)
          Text(`${c.location} · ${c.teacher} · ${c.startWeek}-${c.endWeek}周`).fontSize(12).fontColor(Palette.INK2)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(15).fontColor([Palette.MUTE])
        }
        .width('100%').margin({ top: 8 })
        .onClick(() => this.openEdit(c))
      }, (c: Course) => String(c.id))
    }
    .width('100%').alignItems(HorizontalAlign.Start)
    .padding({ top: 14, bottom: 14 })
    .border({ width: { bottom: 1 }, color: Palette.SOFT })
  }

  // ---------------- 统计 ----------------
  courseStats(): CourseStat[] {
    const list: CourseStat[] = [];
    for (const name of this.courseNames()) {
      const st = new CourseStat();
      st.name = name;
      st.color = this.colorFor(name);
      st.hours = this.courses.filter((c: Course) => shortName(c.name) === name)
        .reduce((s: number, c: Course) => s + sectionHours(c) * (c.endWeek - c.startWeek + 1), 0);
      list.push(st);
    }
    return list.sort((a: CourseStat, b: CourseStat) => b.hours - a.hours);
  }

  daySections(d: number): number {
    return dayCourses(this.courses, this.clk.week, d).reduce((s: number, c: Course) => s + sectionHours(c), 0);
  }

  maxDaySections(): number {
    let m = 1;
    for (let d = 1; d <= 7; d++) {
      m = Math.max(m, this.daySections(d));
    }
    return m;
  }

  @Builder
  Kv(value: string, label: string) {
    Column() {
      Text(value).fontSize(28).fontWeight(FontWeight.Bolder).fontColor(Palette.INK)
      Text(label).fontSize(12).fontColor(Palette.MUTE).margin({ top: 2 })
    }
    .layoutWeight(1).alignItems(HorizontalAlign.Start)
  }

  @Builder
  StatsTab() {
    Scroll() {
      Column() {
        Text('统计').fontSize(24).fontWeight(FontWeight.Bolder).fontColor(Palette.INK).margin({ top: 10 })
        Row() {
          this.Kv(String(this.courseNames().length), '门课程')
          this.Kv(String(this.weekSections(this.clk.week)), '本周节数')
          this.Kv(String(this.courseStats().reduce((s: number, x: CourseStat) => s + x.hours, 0)), '学期总节数')
        }
        .width('100%').margin({ top: 14 }).padding({ top: 14, bottom: 14 })
        .border({ width: { top: 1.5, bottom: 1.5 }, color: Palette.INK })

        Text(`第 ${this.clk.week} 周每天的节数`).fontSize(15).fontWeight(FontWeight.Bold).fontColor(Palette.INK)
          .margin({ top: 20 })
        Row() {
          ForEach([1, 2, 3, 4, 5, 6, 7], (d: number) => {
            Column() {
              Text(String(this.daySections(d))).fontSize(12).fontColor(Palette.INK2)
              Row()
                .width(22)
                .height(Math.max(3, this.daySections(d) * 110 / this.maxDaySections()))
                .backgroundColor(d === this.clk.weekday ? Palette.INK : '#D5D5CF')
                .borderRadius({ topLeft: 3, topRight: 3 })
                .margin({ top: 4 })
              Text(WEEKDAY_NAMES[d - 1]).fontSize(12).margin({ top: 6 })
                .fontColor(d === this.clk.weekday ? Palette.INK : Palette.MUTE)
                .fontWeight(d === this.clk.weekday ? FontWeight.Bold : FontWeight.Normal)
            }
            .layoutWeight(1).justifyContent(FlexAlign.End)
          }, (d: number) => String(d))
        }
        .width('100%').height(160).margin({ top: 10 }).alignItems(VerticalAlign.Bottom)

        Text('各课程学期总节数').fontSize(15).fontWeight(FontWeight.Bold).fontColor(Palette.INK).margin({ top: 22 })
        ForEach(this.courseStats(), (st: CourseStat) => {
          Column() {
            Row() {
              Text(st.name).fontSize(13).fontColor(Palette.INK).layoutWeight(1)
              Text(`${st.hours} 节`).fontSize(12).fontColor(Palette.MUTE)
            }
            .width('100%')

            Row() {
              Row()
                .width(`${st.hours * 100 / Math.max(1, this.courseStats()[0].hours)}%`)
                .height(10).borderRadius(2)
                .backgroundColor(HIGHLIGHTS[st.color % HIGHLIGHTS.length])
            }
            .width('100%').margin({ top: 4 })
          }
          .margin({ top: 10 })
        }, (st: CourseStat) => st.name)

        Text('学期进度').fontSize(15).fontWeight(FontWeight.Bold).fontColor(Palette.INK).margin({ top: 22 })
        Row() {
          Progress({
            value: Math.min(Math.max(this.clk.week, 0), store.settings.totalWeeks),
            total: store.settings.totalWeeks, type: ProgressType.Linear
          })
            .color(Palette.INK).backgroundColor(Palette.SOFT).style({ strokeWidth: 10 }).layoutWeight(1)
          Text(`${this.clk.week}/${store.settings.totalWeeks} 周`).fontSize(13).fontColor(Palette.INK2)
            .margin({ left: 10 })
        }
        .width('100%').margin({ top: 10, bottom: 24 })
      }
      .padding({ left: 20, right: 20 })
      .alignItems(HorizontalAlign.Start)
    }
    .scrollBar(BarState.Off).align(Alignment.Top).height('100%')
  }

  // ---------------- 设置 ----------------
  @Builder
  GroupTitle(t: string) {
    Text(t).fontSize(13).fontWeight(FontWeight.Bold).fontColor(Palette.MUTE).margin({ top: 22, bottom: 6 })
  }

  @Builder
  FieldRow(label: string, value: string, password: boolean, onInput: (v: string) => void) {
    Row() {
      Text(label).fontSize(14).fontColor(Palette.INK).width(92)
      TextInput({ text: value })
        .type(password ? InputType.Password : InputType.Normal)
        .fontSize(14).height(40).layoutWeight(1).borderRadius(6).backgroundColor('#F6F6F3')
        .onChange((v: string) => onInput(v))
    }
    .width('100%').padding({ top: 4, bottom: 4 })
  }

  async saveSettings(): Promise<void> {
    const s = store.settings;
    const weeks = Number(this.fTotalWeeks);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(this.fTermStart.trim()) || isNaN(weeks) || weeks < 1 || weeks > 30) {
      this.toast('开学日期格式为 2026-09-07，周数 1-30');
      return;
    }
    s.termStart = this.fTermStart.trim();
    s.totalWeeks = weeks;
    s.keyA = this.fKeyA.trim();
    s.modelA = this.fModelA.trim() || 'glm-4v-flash';
    s.keyB = this.fKeyB.trim();
    s.modelB = this.fModelB.trim() || 'Qwen/Qwen3.5-35B-A3B';
    s.providerB = this.fProviderB;
    await store.saveSettings();
    this.inited = false;
    await this.reload();
    this.toast('设置已保存');
  }

  @Builder
  ProviderChip(value: string, label: string) {
    Text(label).fontSize(13).fontWeight(FontWeight.Bold)
      .fontColor(this.fProviderB === value ? Palette.INK : Palette.MUTE)
      .backgroundColor(this.fProviderB === value ? Palette.YELLOW : Palette.PAPER)
      .border({ width: 1.5, color: this.fProviderB === value ? Palette.INK : Palette.SOFT })
      .borderRadius(8).padding({ left: 10, right: 10, top: 7, bottom: 7 })
      .onClick(() => {
        this.fProviderB = value;
      })
  }

  @Builder
  SettingsTab() {
    Scroll() {
      Column() {
        Text('设置').fontSize(24).fontWeight(FontWeight.Bolder).fontColor(Palette.INK).margin({ top: 10 })
        this.GroupTitle('学期')
        this.FieldRow('第一周周一', this.fTermStart, false, (v: string) => {
          this.fTermStart = v;
        })
        this.FieldRow('学期周数', this.fTotalWeeks, false, (v: string) => {
          this.fTotalWeeks = v;
        })

        this.GroupTitle('识别模型 A（智谱）')
        this.FieldRow('API Key', this.fKeyA, true, (v: string) => {
          this.fKeyA = v;
        })
        Text(this.fKeyA ? `已填写 ${this.fKeyA.trim().length} 位` : '未填写').fontSize(12).fontColor(Palette.MUTE)
        this.FieldRow('模型', this.fModelA, false, (v: string) => {
          this.fModelA = v;
        })

        this.GroupTitle('识别模型 B')
        Row({ space: 8 }) {
          this.ProviderChip('modelscope', '魔搭 Qwen')
          this.ProviderChip('zhipu', '智谱 GLM-4.1V-Thinking')
        }
        .width('100%').padding({ top: 4, bottom: 6 })

        if (this.fProviderB === 'modelscope') {
          this.FieldRow('魔搭 Key', this.fKeyB, true, (v: string) => {
            this.fKeyB = v;
          })
          this.FieldRow('模型', this.fModelB, false, (v: string) => {
            this.fModelB = v;
          })
        } else {
          Text('使用模型 A 的智谱 Key 调用 glm-4.1v-thinking-flash').fontSize(12).fontColor(Palette.MUTE)
        }

        Button('保存设置').width('100%').height(44).margin({ top: 16 })
          .fontColor(Palette.INK).fontWeight(FontWeight.Bold).backgroundColor(Palette.YELLOW).borderRadius(8)
          .onClick(() => {
            this.saveSettings();
          })

        this.GroupTitle('数据')
        Row() {
          Text(`已存 ${this.courses.length} 条上课记录`).fontSize(14).fontColor(Palette.INK).layoutWeight(1)
          Text('清空课程').fontSize(14).fontColor(Palette.BAD).fontWeight(FontWeight.Bold)
            .onClick(() => {
              this.getUIContext().showAlertDialog({
                title: '清空全部课程？',
                message: '清空后需要重新导入，无法恢复。',
                primaryButton: {
                  value: '取消', action: () => {
                  }
                },
                secondaryButton: {
                  value: '清空', fontColor: Palette.BAD, action: async () => {
                    await store.clear();
                    await this.reload();
                    this.toast('已清空');
                  }
                }
              });
            })
        }
        .width('100%').padding({ top: 6, bottom: 6 })

        this.GroupTitle('作息时间')
        ForEach([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10], (i: number) => {
          Row() {
            Text(`第 ${i + 1} 节`).fontSize(13).fontColor(Palette.INK).width(80)
            Text(`${SECTION_START[i]} - ${SECTION_END[i]}`).fontSize(13).fontColor(Palette.INK2)
          }
          .width('100%').padding({ top: 3, bottom: 3 })
        }, (i: number) => String(i))

        this.GroupTitle('关于')
        Text('AI课表 1.0 · 课表图片由两个大模型分别识别后交叉比对，冲突项由你确认。')
          .fontSize(13).fontColor(Palette.INK2).margin({ bottom: 30 })
      }
      .padding({ left: 20, right: 20 })
      .alignItems(HorizontalAlign.Start)
    }
    .scrollBar(BarState.Off).align(Alignment.Top).height('100%')
  }

  // ---------------- 编辑面板 ----------------
  @Builder
  NumField(label: string, value: number, onInput: (v: number) => void) {
    Column() {
      Text(label).fontSize(12).fontColor(Palette.MUTE)
      TextInput({ text: String(value) }).type(InputType.Number).height(40).margin({ top: 4 })
        .borderRadius(6).backgroundColor('#F6F6F3')
        .onChange((v: string) => onInput(Number(v)))
    }
    .layoutWeight(1).alignItems(HorizontalAlign.Start)
  }

  @Builder
  EditSheet() {
    Column() {
      Text('课程名').fontSize(12).fontColor(Palette.MUTE)
      TextInput({ text: this.editing.name }).height(42).margin({ top: 4 }).borderRadius(6)
        .backgroundColor('#F6F6F3').onChange((v: string) => {
        this.editing.name = v;
      })
      Row({ space: 10 }) {
        Column() {
          Text('教师').fontSize(12).fontColor(Palette.MUTE)
          TextInput({ text: this.editing.teacher }).height(40).margin({ top: 4 }).borderRadius(6)
            .backgroundColor('#F6F6F3').onChange((v: string) => {
            this.editing.teacher = v;
          })
        }
        .layoutWeight(1).alignItems(HorizontalAlign.Start)

        Column() {
          Text('教室').fontSize(12).fontColor(Palette.MUTE)
          TextInput({ text: this.editing.location }).height(40).margin({ top: 4 }).borderRadius(6)
            .backgroundColor('#F6F6F3').onChange((v: string) => {
            this.editing.location = v;
          })
        }
        .layoutWeight(1).alignItems(HorizontalAlign.Start)
      }
      .margin({ top: 12 })

      Text('星期').fontSize(12).fontColor(Palette.MUTE).margin({ top: 12 })
      Row({ space: 6 }) {
        ForEach([1, 2, 3, 4, 5, 6, 7], (d: number) => {
          Text(WEEKDAY_NAMES[d - 1]).fontSize(14).fontWeight(FontWeight.Bold).textAlign(TextAlign.Center)
            .layoutWeight(1).height(36).borderRadius(6)
            .fontColor(this.editing.weekday === d ? Palette.PAPER : Palette.INK)
            .backgroundColor(this.editing.weekday === d ? Palette.INK : '#F6F6F3')
            .onClick(() => {
              this.editing.weekday = d;
            })
        }, (d: number) => String(d))
      }
      .width('100%').margin({ top: 4 })

      Row({ space: 10 }) {
        this.NumField('开始节', this.editing.startSection, (v: number) => {
          this.editing.startSection = v;
        })
        this.NumField('结束节', this.editing.endSection, (v: number) => {
          this.editing.endSection = v;
        })
        this.NumField('起始周', this.editing.startWeek, (v: number) => {
          this.editing.startWeek = v;
        })
        this.NumField('结束周', this.editing.endWeek, (v: number) => {
          this.editing.endWeek = v;
        })
      }
      .margin({ top: 12 })

      Row({ space: 10 }) {
        if (this.editing.id !== 0) {
          Button('删除').layoutWeight(1).height(44).fontColor(Palette.BAD).backgroundColor(Palette.PAPER)
            .border({ width: 1.5, color: Palette.BAD }).borderRadius(8)
            .onClick(() => {
              this.deleteEdit();
            })
        }
        Button('保存').layoutWeight(2).height(44).fontColor(Palette.INK).fontWeight(FontWeight.Bold)
          .backgroundColor(Palette.YELLOW).borderRadius(8)
          .onClick(() => {
            this.saveEdit();
          })
      }
      .margin({ top: 20 })
    }
    .padding({ left: 20, right: 20, top: 4 })
    .alignItems(HorizontalAlign.Start)
  }

  // ---------------- 底部 Tab ----------------
  @Builder
  TabBar() {
    Row() {
      ForEach(this.tabs, (t: TabInfo, i: number) => {
        Column() {
          Stack() {
            Row().width(52).height(30).borderRadius(15)
              .backgroundColor(this.tab === i ? Palette.YELLOW : '#00000000')
            SymbolGlyph(t.icon).fontSize(20).fontColor([Palette.INK])
          }

          Text(t.label).fontSize(11).margin({ top: 2 })
            .fontColor(this.tab === i ? Palette.INK : Palette.MUTE)
            .fontWeight(this.tab === i ? FontWeight.Bold : FontWeight.Normal)
        }
        .layoutWeight(1).padding({ top: 6, bottom: 4 })
        .onClick(() => {
          this.tab = i;
        })
      }, (t: TabInfo) => t.label)
    }
    .width('100%')
    .border({ width: { top: 1.5 }, color: Palette.INK })
    .backgroundColor(Palette.PAPER)
  }

  build() {
    Column() {
      Column() {
        if (this.tab === 0) {
          this.TodayTab()
        } else if (this.tab === 1) {
          this.WeekTab()
        } else if (this.tab === 2) {
          this.AllTab()
        } else if (this.tab === 3) {
          this.StatsTab()
        } else {
          this.SettingsTab()
        }
      }
      .layoutWeight(1)

      this.TabBar()
    }
    .width('100%').height('100%')
    .backgroundColor(Palette.PAPER)
    .bindSheet($$this.showEdit, this.EditSheet(), {
      height: 560,
      title: { title: this.editing.id === 0 ? '添加课程' : '编辑课程' },
      backgroundColor: Palette.PAPER
    })
  }
}
