/**
 * 播放页：全屏 XComponent 由原生 libvisual.so 用 OpenGL ES 3.0 渲染律动画面（地形 / 星球 / 丝绸 / 封面粒子），
 * 上面叠一层 ArkUI 控件：多行歌词（融进画面）、悬浮玻璃控制卡、「⋯」面板、播放列表面板。拖动画面可转动场景。
 * 沉浸视图：播放中 4 秒不碰屏幕，控制卡用弹簧动画收缩成只包住「上一首 / 播放 / 下一首」的胶囊并下沉，歌词区变高。
 */
import { curves, LengthMetrics } from '@kit.ArkUI';
import visual from 'libvisual.so';
import { Player, LoopMode } from '../model/Player';
import { Song, SongData, accentOf, fmtTime, withA } from '../model/Song';
import { Library, PlaylistData } from '../model/Library';
import { OnlineFill } from '../model/OnlineFill';
import { CoverView } from './CoverView';
import { C } from '../common/Theme';
import { IconBtn, Haptic, pressFx, Pulse, SpinIcon, Glass, SHEET_BG, SHEET_BLUR, SheetGlass, CHIP_BG } from './Controls';

// 沉浸胶囊宽度 168 = 三个缩小后的按钮宽度（42+48+42）加间距
const IMM_W: number = 168;   // 沉浸胶囊宽度：刚好包住三个缩小后的按钮

@ComponentV2
export struct NowPlaying {
  // 顶部/底部避让高度（vp），由 Index 传入，保证按钮不压在状态栏和导航条上
  @Param topPad: number = 36;
  @Param bottomPad: number = 20;
  @Event onClose: () => void = () => {};
  // 「⋯」面板是否打开
  @Local sheet: boolean = false;
  // 播放列表面板是否打开
  @Local qSheet: boolean = false;
  // 正在拖进度条：此时时间文字显示手指位置，且不进入沉浸视图
  @Local dragging: boolean = false;
  // 拖动中的目标位置（毫秒）
  @Local dragPos: number = 0;
  // 轻提示文字，空串表示不显示
  @Local toast: string = '';
  // 「重新补全」点击计数，图标据此转一圈
  @Local syncTurn: number = 0;
  // 是否处于沉浸视图（控制卡收缩成胶囊）
  @Local imm: boolean = false;
  // 页面宽度，控制卡宽度 = 页面宽 - 24
  @Local fullW: number = 360;
  // 「⋯」面板里是否正在输入新歌单名
  @Local creating: boolean = false;
  @Local newName: string = '';
  // 最近一次触摸的时间戳，用来判断是否 4 秒无操作
  private lastTouch: number = Date.now();
  private idleTimer: number = -1;
  // 上一次拖动事件的坐标，用来算相邻两次事件的位移增量
  private lastX: number = 0;
  private lastY: number = 0;
  private toastTimer: number = -1;

  /** 主题色（来自封面） */
  private accent(): string {
    const s: Song | undefined = Player.get().current;
    return s ? accentOf(s.d.hue, s.d.sat) : C.DEFAULT_ACCENT;
  }

  /** 带透明度的主题色 */
  private accentA(a: number): string {
    const s: Song | undefined = Player.get().current;
    return accentOf(s?.d.hue ?? 30, s?.d.sat ?? 0.5, a);
  }

  /** 打开播放页：启动沉浸计时，播放中 4 秒无操作自动进入沉浸视图 */
  aboutToAppear(): void {
    // 每 500ms 检查一次是否该进入沉浸视图
    this.idleTimer = setInterval(() => {
      const idle: boolean = Date.now() - this.lastTouch > 4000;
      // 进入条件：4 秒无操作 + 正在播放 + 没有弹窗 + 没在拖进度；任一不满足就退出沉浸
      const want: boolean = idle && Player.get().playing && !this.sheet && !this.qSheet && !this.dragging;
      if (want !== this.imm) {
        this.setImm(want);
      }
    }, 500);
  }

  /** 关闭播放页：停止计时 */
  aboutToDisappear(): void {
    clearInterval(this.idleTimer);
  }

  /** 进出沉浸都走弹簧动画：卡片宽高、按钮增减、歌词区高度一起过渡 */
  private setImm(v: boolean): void {
    this.getUIContext().animateTo({ curve: curves.springMotion(0.55, 0.86) }, () => {
      this.imm = v;
    });
  }

  /** 有操作时退出沉浸视图，一段时间无操作再收起控件 */
  private wake(): void {
    this.lastTouch = Date.now();
    if (this.imm) {
      this.setImm(false);
    }
  }

  /** 轻提示 */
  private say(msg: string): void {
    this.toast = msg;
    clearTimeout(this.toastTimer);
    // 1.6 秒后自动消失；先清掉上一个计时，连续提示不会被提前清掉
    this.toastTimer = setTimeout(() => this.toast = '', 1600);
  }

  /** 播放模式图标：列表循环 / 单曲循环 / 随机 */
  private modeIcon(): Resource {
    const m: LoopMode = Player.get().mode;
    return m === LoopMode.ONE ? $r('app.media.ic_one') : m === LoopMode.SHUFFLE ? $r('app.media.ic_shuffle') :
      $r('app.media.ic_repeat');
  }

  /** 播放中才把节拍计数传给按钮，暂停时界面不跳 */
  private beat(): number {
    return Player.get().playing ? Player.get().beatCount : 0;
  }

  // ---------- 「⋯」面板 ----------
  /** 「⋯」面板：视觉、律动密度、收藏到歌单、重新补全、定时关闭 */
  @Builder
  sheetBuilder() {
    Column({ space: 16 }) {
      // 三个分区标题：视觉 / 律动 / 收藏到歌单
      Text('视觉').fontSize(13).fontColor(C.TEXT3).width('100%')
      // 视觉四选一：点哪个就切换并通知原生层
      Row({ space: 8 }) {
        ForEach(['山海', '星渊', '霓裳', '浮影'], (n: string, i: number) => {
          OptChip({ label: n, on: Player.get().visMode === i, accent: this.accent(), onTap: () => Player.get().setVisMode(i) })
            .layoutWeight(1)
        }, (n: string) => n)
      }.width('100%')
      Text('律动').fontSize(13).fontColor(C.TEXT3).width('100%')
      Row({ space: 8 }) {
        // 律动密度三档，直接写入 Player.density
        ForEach(['稀', '中', '密'], (n: string, i: number) => {
          OptChip({ label: n, on: Player.get().density === i, accent: this.accent(), onTap: () => Player.get().density = i })
            .layoutWeight(1)
        }, (n: string) => n)
      }.width('100%')
      Text('收藏到歌单').fontSize(13).fontColor(C.TEXT3).width('100%')
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        // 「我喜欢」不是歌单，而是歌曲自身的 fav 标记；改完立即保存
        PlChip({ label: '我喜欢', on: Player.get().current?.d.fav ?? false, accent: this.accent(), onTap: () => {
          const s: Song | undefined = Player.get().current;
          if (s !== undefined) {
            s.update((d: SongData) => d.fav = !d.fav);
            Library.get().save();
          }
        } })
        ForEach(Library.get().playlists, (p: PlaylistData) => {
          PlChip({ label: p.name, on: p.ids.includes(Player.get().current?.d.id ?? ''), accent: this.accent(), onTap: () => {
            const s: Song | undefined = Player.get().current;
            if (s !== undefined) {
              // 返回 true 表示加入、false 表示移出，据此给出不同的提示
              const inside: boolean = Library.get().toggleInPlaylist(p.id, s.d.id);
              this.say(inside ? `已加入「${p.name}」` : `已从「${p.name}」移除`);
            }
          } })
        }, (p: PlaylistData) => `${p.id}_${p.ids.length}`)
        if (this.creating) {
          // 点「新建歌单」后原地变输入框，回车创建并把当前歌加进去
          TextInput({ placeholder: '歌单名', text: $$this.newName })
            .width(150).height(36).fontSize(14).fontColor(C.TEXT).placeholderColor(C.TEXT3)
            .backgroundColor(CHIP_BG).borderRadius(18).defaultFocus(true)
            .onSubmit(() => this.createPl())
        } else {
          Row({ space: 4 }) {
            Text('＋ 新建歌单').fontSize(14).fontColor(this.accent())
          }.height(36).padding({ left: 14, right: 14 }).borderRadius(18)
          .border({ width: 1, color: this.accentA(0.5), style: BorderStyle.Dashed })
          .clickEffect(pressFx())
          .onClick(() => {
            Haptic.tap();
            this.creating = true;
          })
        }
      }.width('100%')
      // 分隔线：上面是选项，下面是操作行
      Divider().color(C.LINE)
      // 补全信息：点一下图标转一圈
      Row({ space: 14 }) {
        Stack() {
          SpinIcon({ icon: $r('app.media.ic_sync'), iconSize: 20, color: this.accent(), turn: this.syncTurn })
        }.width(40).height(40).borderRadius(20).backgroundColor(CHIP_BG)
        Column({ space: 2 }) {
          // 重新联网查封面和歌词，歌词对不上时用
          Text('重新补全信息').fontSize(15).fontColor(C.TEXT)
          Text('联网重查封面和歌词（歌词对不上时用）').fontSize(12).fontColor(C.TEXT3)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.width('100%').padding(10).borderRadius(18)
      .stateStyles({ pressed: { .backgroundColor('rgba(255,255,255,0.06)') }, normal: { .backgroundColor(Color.Transparent) } })
      .clickEffect(pressFx())
      .onClick(() => {
        Haptic.tap();
        this.syncTurn++;
        const s: Song | undefined = Player.get().current;
        if (s !== undefined) {
          s.update((d: SongData) => {
            // 清掉「已联网补全」标记，让补全队列重新处理这首歌
            d.onlineDone = false;
            if (d.lyric.startsWith(Library.get().lrcDir)) {
              // 只作废联网下载的歌词（存在 lrcDir 里）；用户自带的同名 .lrc 保留
              d.lyric = '';   // 联网下载的歌词作废重查；本地 .lrc 保留
            }
          });
          // true = 强制重查（忽略已完成状态），插到队列最前面
          OnlineFill.get().push(s.d.id, true);
          this.say('已开始补全');
        }
      })
      SheetRow({ icon: $r('app.media.ic_timer'), title: '定时关闭', accent: this.accent(),
        sub: Player.get().sleepAt > 0 ? `${Math.ceil((Player.get().sleepAt - Date.now()) / 60000)} 分钟后停止` : '关闭',
        onTap: () => {
        const p: Player = Player.get();
        // 定时关闭档位（分钟）：0 = 关闭；每点一次循环到下一档
        const opts: number[] = [0, 15, 30, 60];
        const curMin: number = p.sleepAt > 0 ? Math.round((p.sleepAt - Date.now()) / 60000) : 0;
        let idx: number = opts.findIndex((m: number): boolean => m >= curMin && m > 0);
        // 当前未设置时从 15 分钟开始；已设置则切到下一档，到末尾回到「关闭」
        idx = curMin === 0 ? 1 : (idx + 1) % opts.length;
        // sleepAt 是到点停止播放的时间戳，0 表示未设置
        p.sleepAt = opts[idx] > 0 ? Date.now() + opts[idx] * 60000 : 0;
        this.say(opts[idx] > 0 ? `${opts[idx]} 分钟后停止播放` : '已关闭定时');
      } })
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 28, bottom: 28 })
    .attributeModifier(new SheetGlass())
  }

  /** 新建歌单并把当前歌加进去 */
  private createPl(): void {
    const name: string = this.newName.trim();
    this.creating = false;
    this.newName = '';
    if (!name) {
      return;
    }
    const p: PlaylistData = Library.get().createPlaylist(name);
    const s: Song | undefined = Player.get().current;
    if (s !== undefined) {
      Library.get().toggleInPlaylist(p.id, s.d.id);
    }
    this.say(`已新建「${name}」并加入当前歌曲`);
  }


  // ---------- 播放列表面板 ----------
  /** 播放列表弹窗：显示当前队列，点歌切换 */
  @Builder
  queueBuilder() {
    Column() {
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('播放列表').fontSize(19).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
          Text(`${Player.get().queueName} · ${Player.get().queue.length} 首`).fontSize(12).fontColor(C.TEXT3)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Row({ space: 6 }) {
          Image(this.modeIcon()).width(18).height(18).fillColor(this.accent())
          // 当前播放模式的文字（与 LoopMode 枚举顺序一致）
          Text(['列表循环', '单曲循环', '随机播放'][Player.get().mode]).fontSize(13).fontColor(C.TEXT2)
        }.height(34).padding({ left: 12, right: 12 }).borderRadius(17).backgroundColor(CHIP_BG)
        .clickEffect(pressFx())
        .onClick(() => {
          Haptic.tap();
          Player.get().cycleMode();
        })
      }.width('100%').padding({ left: 22, right: 18, top: 26, bottom: 10 })
      // 打开时滚到当前歌前 3 行的位置，当前歌大致出现在列表上部
      List({ initialIndex: Math.max(0, this.curQueueIdx() - 3) }) {
        // 队列里存的是歌曲 id，行内容再去曲库按 id 查歌
        ForEach(Player.get().queue, (id: string, i: number) => {
          ListItem() {
            this.queueRow(id, i)
          }
          .clickEffect(pressFx())
          .onClick(() => {
            Haptic.tap();
            const s: Song | undefined = Library.get().find(id);
            if (s !== undefined) {
              // 不传队列参数：沿用当前队列，只切歌
              Player.get().play(s);
            }
          })
        }, (id: string) => id)
      }
      .layoutWeight(1).scrollBar(BarState.Off).padding({ left: 12, right: 12, bottom: 12 })
    }.width('100%').height('100%')
    .attributeModifier(new SheetGlass())
  }

  /** 播放列表的一行 */
  @Builder
  queueRow(id: string, i: number) {
    Row({ space: 12 }) {
      if (Player.get().current?.d.id === id) {
        Image($r('app.media.ic_wave')).width(18).height(18).fillColor(this.accent())
      } else {
        // 序号固定 18 宽，保证封面左边缘对齐
        Text(`${i + 1}`).fontSize(13).fontColor(C.TEXT3).width(18).textAlign(TextAlign.Center)
      }
      CoverView({ song: Library.get().find(id), side: 42 })
      Column({ space: 2 }) {
        Text(Library.get().find(id)?.d.title ?? '').fontSize(15).maxLines(1)
          .fontColor(Player.get().current?.d.id === id ? this.accent() : C.TEXT)
        Text(Library.get().find(id)?.d.artist ?? '').fontSize(12).fontColor(C.TEXT3).maxLines(1)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
    }
    .height(60).padding({ left: 10, right: 10 }).borderRadius(18)
    .backgroundColor(Player.get().current?.d.id === id ? this.accentA(0.12) : Color.Transparent)
  }

  /** 当前歌在队列里的位置（打开列表时滚动到这里） */
  private curQueueIdx(): number {
    const id: string = Player.get().current?.d.id ?? '';
    return Player.get().queue.indexOf(id);
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // ① 原生渲染层
      // 最底层：原生 OpenGL 画面，library 'visual' 对应 libvisual.so
      XComponent({ id: 'terrain', type: XComponentType.SURFACE, libraryname: 'visual' })
        .width('100%').height('100%')
        // 拖动手势：移动超过 2vp 才算拖动；把相邻事件的位移增量交给原生层转动场景
        .gesture(PanGesture({ distance: 2 })
          .onActionStart((e: GestureEvent) => {
            this.lastX = e.offsetX;
            this.lastY = e.offsetY;
          })
          .onActionUpdate((e: GestureEvent) => {
            visual.drag(e.offsetX - this.lastX, e.offsetY - this.lastY);
            this.lastX = e.offsetX;
            this.lastY = e.offsetY;
          }))

      // ② 控件层
      Column() {
        // 顶栏：沉浸时上滑淡出
        Row() {
          IconBtn({ icon: $r('app.media.ic_down'), iconSize: 22, side: 44, glassBg: true, onTap: () => this.onClose() })
          Column() {
            // 顶栏中间：小字「正在播放」+ 队列名（如「全部歌曲」）
            Text('正在播放').fontSize(12).fontColor(C.TEXT3)
            Text(Player.get().queueName).fontSize(13).fontColor(C.TEXT2).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1)
          Stack() {
            IconBtn({ icon: $r('app.media.ic_more'), iconSize: 22, side: 44, glassBg: true, onTap: () => this.sheet = true })
          }
          .bindSheet($$this.sheet, this.sheetBuilder(), {
            height: SheetSize.FIT_CONTENT, backgroundColor: SHEET_BG, dragBar: true, showClose: false,
            blurStyle: SHEET_BLUR, onDisappear: () => this.creating = false
          })
        }
        .width('100%').padding({ left: 16, right: 16, top: this.topPad + 4 })
        .opacity(this.imm ? 0 : 1).translate({ y: this.imm ? -24 : 0 })
        // 沉浸时顶栏已淡出，同时不再响应点击，避免点到看不见的按钮
        .hitTestBehavior(this.imm ? HitTestMode.None : HitTestMode.Default)

        // 歌词由原生层画在 3D 场景上方（发光字 + 流动光点），这里只留空
        Blank()

        // 控制卡：悬浮玻璃；沉浸时收缩成胶囊，只留三个按钮
        Column() {
          if (!this.imm) {
            Row({ space: 14 }) {
              // 封面跟着节拍弹 7%
              Pulse({ beat: this.beat(), amp: 0.07 }) {
                CoverView({ song: Player.get().current, side: 54 })
              }
              Column({ space: 4 }) {
                // 歌名：21 号粗体，一行，超出省略
                Text(Player.get().current?.d.title ?? '未在播放').fontSize(21).fontWeight(FontWeight.Bold).fontColor(C.TEXT)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                // 歌手 · BPM
                Text(this.subtitle()).fontSize(13).fontColor(C.TEXT2).maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              IconBtn({
                // 喜欢按钮：实心/空心图标随状态切换，开启时主题色 + 小圆点
                icon: Player.get().current?.d.fav ? $r('app.media.ic_heart_fill') : $r('app.media.ic_heart'), side: 44,
                iconSize: 24, active: Player.get().current?.d.fav ?? false, accent: this.accent(), fg: C.TEXT2,
                onTap: () => {
                  const s: Song | undefined = Player.get().current;
                  if (s !== undefined) {
                    s.update((d: SongData) => d.fav = !d.fav);
                    Library.get().save();
                    this.say(s.d.fav ? '已加入「我喜欢」' : '已取消喜欢');
                  }
                }
              })
            }.width('100%').padding({ left: 18, right: 12, top: 16 })
            .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 16 })))

            Column() {
              // 自绘进度条：onDrag 通知拖动中的位置（时间文字用），onSeek 在松手时才真正跳转
              SeekBar({
                pos: Player.get().posMs, dur: Player.get().durMs, accent: this.accent(),
                onDrag: (on: boolean, v: number) => {
                  this.dragging = on;
                  this.dragPos = v;
                },
                onSeek: (v: number) => Player.get().seek(v)
              })
              Row() {
                // 拖动时显示手指位置，否则显示实际播放进度
                Text(fmtTime(this.dragging ? this.dragPos : Player.get().posMs)).fontSize(11).fontColor(C.TEXT3)
                Blank()
                Text(fmtTime(Player.get().durMs)).fontSize(11).fontColor(C.TEXT3)
              }.width('100%').padding({ left: 4, right: 4 })
            }.padding({ left: 14, right: 14, top: 6 })
            .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 16 })))
          }

          Row() {
            if (!this.imm) {
              IconBtn({
                // 播放模式：不是默认的列表循环时算「开启」，图标高亮
                icon: this.modeIcon(), iconSize: 24, side: 48, active: Player.get().mode !== LoopMode.LIST,
                accent: this.accent(), onTap: () => {
                  const m: LoopMode = Player.get().cycleMode();
                  this.say(['列表循环', '单曲循环', '随机播放'][m]);
                }
              })
                .transition(TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.4, y: 0.4 })))
            }
            IconBtn({
              icon: $r('app.media.ic_prev'), iconSize: this.imm ? 22 : 30, side: this.imm ? 42 : 54,
              beat: this.beat(), beatAmp: 0.06,
              onTap: () => Player.get().next(-1)
            })
            Stack() {
              // 尺寸用百分比跟着外层走：这里挂着无限循环动画，直接改宽高会被一起循环
              // 播放主按钮后的呼吸光圈：播放时 1.4 秒一次缓慢放大缩小（Alternate 往返）
              Circle().width('93%').height('93%').fill(this.accent())
                .opacity(Player.get().playing ? 0.22 : 0)
                .scale({ x: Player.get().playing ? 1.12 : 0.9, y: Player.get().playing ? 1.12 : 0.9 })
                .animation({ duration: 1400, iterations: -1, playMode: PlayMode.Alternate, curve: Curve.EaseInOut })
              IconBtn({
                icon: Player.get().playing ? $r('app.media.ic_pause') : $r('app.media.ic_play'),
                iconSize: this.imm ? 22 : 32, side: this.imm ? 48 : 70,
                // 主按钮节拍弹跳幅度最大（12%），上下首只有 6%
                filled: true, accent: this.accent(), beat: this.beat(), beatAmp: 0.12,
                // 圆形主题色光晕（0.45 透明度）
                glow: accentOf(Player.get().current?.d.hue ?? 30, 0.6, 0.45),
                onTap: () => Player.get().toggle()
              })
            // 主按钮外框：沉浸 60 / 正常 90，给呼吸光圈留空间
            }.width(this.imm ? 60 : 90).height(this.imm ? 60 : 90)
            IconBtn({
              icon: $r('app.media.ic_next'), iconSize: this.imm ? 22 : 30, side: this.imm ? 42 : 54,
              beat: this.beat(), beatAmp: 0.06,
              onTap: () => Player.get().next(1)
            })
            if (!this.imm) {
              Stack() {
                IconBtn({ icon: $r('app.media.ic_queue'), iconSize: 24, side: 48, onTap: () => this.qSheet = true })
              }
              .bindSheet($$this.qSheet, this.queueBuilder(), {
                height: 560, backgroundColor: SHEET_BG, dragBar: true, showClose: false, blurStyle: SHEET_BLUR
              })
              .transition(TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.4, y: 0.4 })))
            }
          }
          .width('100%').justifyContent(FlexAlign.SpaceEvenly)
          .padding({ top: this.imm ? 2 : 0, bottom: this.imm ? 2 : 12 })
        }
        // 控制卡宽度：沉浸时收成 168 的胶囊，正常时是页面宽度减去左右各 12
        .width(this.imm ? IMM_W : this.fullW - 24)
        // 底部边距：正常状态比沉浸多 8，让卡片悬浮得更明显
        .margin({ bottom: this.imm ? this.bottomPad : this.bottomPad + 8 })
        .borderRadius(this.imm ? 32 : 32)
        // 玻璃卡片：深色半透明底 + 斜向光泽 + 背景模糊 30 + 顶边亮边 + 下沉投影
        .backgroundColor('rgba(22,20,28,0.42)')
        .linearGradient(Glass.SHEEN)
        .backdropBlur(30)
        .border({
          width: { top: 0.8, left: 0.5, right: 0.5, bottom: 0.5 },
          color: { top: 'rgba(255,255,255,0.30)', left: 'rgba(255,255,255,0.13)', right: 'rgba(255,255,255,0.07)',
            bottom: 'rgba(255,255,255,0.04)' }
        })
        .shadow({ radius: 36, color: 'rgba(0,0,0,0.45)', offsetY: 12 })
      }
      .width('100%').height('100%')
      .hitTestBehavior(HitTestMode.Transparent)

      // 轻提示：浮在顶部，用淡入淡出
      if (this.toast) {
        Text(this.toast).fontSize(14).fontColor(C.TEXT)
          .padding({ left: 16, right: 16, top: 9, bottom: 9 }).borderRadius(20).backgroundColor('rgba(30,28,36,0.5)')
          .linearGradient(Glass.SHEEN).backdropBlur(24)
          .border({ width: { top: 1, left: 0.6, right: 0.6, bottom: 0.6 }, color: 'rgba(255,255,255,0.16)', radius: 20 })
          .margin({ top: this.topPad + 64 })
          .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
      }
    }
    .width('100%').height('100%')
    .backgroundColor('#060509')
    // 记录页面宽度，用于控制卡尺寸
    .onSizeChange((o: SizeOptions, n: SizeOptions) => this.fullW = n.width as number)
    .onTouch((e: TouchEvent) => {
      if (e.type === TouchType.Down) {
        this.wake();
      }
    })
  }

  /** 歌名下方的副标题：歌手 · BPM */
  private subtitle(): string {
    const s: Song | undefined = Player.get().current;
    if (s === undefined) {
      return '';
    }
    // 未分析的歌（bpm 为 0）不显示 BPM
    const bpm: string = s.d.bpm > 0 ? ` · ${s.d.bpm} BPM` : '';
    return `${s.d.artist}${bpm}`;
  }
}

/*
 * 下面三个是面板里的小控件。选中状态会变，所以写成带 @Param 的组件：
 * @Builder 按值传参时参数只在首次构建时取值，状态改了界面不刷新。
 */

/** 单选标签（视觉、律动）：选中时主题色底 */
@ComponentV2
// 面板里的单选标签（占满所在列），选中时主题色底、深色字
struct OptChip {
  @Param label: string = '';
  @Param on: boolean = false;
  @Param accent: string = C.DEFAULT_ACCENT;
  @Event onTap: () => void = () => {};

  build() {
    Text(this.label).fontSize(15).fontColor(this.on ? C.INK : C.TEXT)
      .textAlign(TextAlign.Center).width('100%').height(40).borderRadius(20)
      .backgroundColor(this.on ? this.accent : CHIP_BG)
      .animation({ duration: 200 })
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
      .onClick(() => {
        Haptic.tap();
        this.onTap();
      })
  }
}

/** 歌单标签：已收藏时主题色底 + 勾 */
@ComponentV2
// 歌单标签：宽度随文字，收藏进该歌单时前面显示 ✓
struct PlChip {
  @Param label: string = '';
  @Param on: boolean = false;
  @Param accent: string = C.DEFAULT_ACCENT;
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      if (this.on) {
        Text('✓').fontSize(13).fontColor(C.INK)
      }
      Text(this.label).fontSize(14).fontColor(this.on ? C.INK : C.TEXT).maxLines(1)
    }.height(36).padding({ left: 14, right: 14 }).borderRadius(18)
    .backgroundColor(this.on ? this.accent : CHIP_BG)
    .animation({ duration: 200 })
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
    .onClick(() => {
      Haptic.tap();
      this.onTap();
    })
  }
}

/** 面板里的功能行：图标 + 标题 + 状态小字 + 箭头 */
@ComponentV2
// 功能行：左图标圆底、中间标题和状态小字、右箭头
struct SheetRow {
  @Param icon: Resource = $r('app.media.ic_timer');
  @Param title: string = '';
  @Param sub: string = '';
  @Param accent: string = C.DEFAULT_ACCENT;
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 14 }) {
      Stack() {
        Image(this.icon).width(20).height(20).fillColor(this.accent)
      }.width(40).height(40).borderRadius(20).backgroundColor(CHIP_BG)
      Column({ space: 2 }) {
        Text(this.title).fontSize(15).fontColor(C.TEXT)
        Text(this.sub).fontSize(12).fontColor(C.TEXT3)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Image($r('app.media.ic_right')).width(16).height(16).fillColor(C.TEXT3)
    }.width('100%').padding(10).borderRadius(18)
    // 按下时底色微亮，松手恢复透明
    .stateStyles({ pressed: { .backgroundColor('rgba(255,255,255,0.06)') }, normal: { .backgroundColor(Color.Transparent) } })
    .clickEffect(pressFx())
    .onClick(() => {
      Haptic.tap();
      this.onTap();
    })
  }
}

/**
 * 播放进度条：圆形拖动头。按下时进度条加粗、圆头放大并亮起主题色光晕，头顶弹出时间气泡；
 * 松手后弹簧收回。播放中圆头位置用 250ms 线性动画补间，不随 4Hz 的进度刷新一跳一跳。
 */
@ComponentV2
struct SeekBar {
  @Param pos: number = 0;
  @Param dur: number = 0;
  @Param accent: string = '#E3A35C';
  @Event onDrag: (on: boolean, v: number) => void = () => {};
  @Event onSeek: (v: number) => void = () => {};
  // 进度条实际像素宽度（onAreaChange 里取得），用来把比例换算成坐标
  @Local barW: number = 0;
  // 手指是否按在进度条上（控制加粗、光晕、气泡）
  @Local active: boolean = false;
  // 拖动中的位置（毫秒）
  @Local dragV: number = 0;

  /** 进度条当前比例（拖动中用手指位置） */
  private frac(): number {
    const d: number = Math.max(1, this.dur);
    return Math.min(1, Math.max(0, (this.active ? this.dragV : this.pos) / d));
  }

  /** 触点横坐标换算成播放位置（毫秒） */
  private valueAt(x: number): number {
    return Math.min(1, Math.max(0, x / Math.max(1, this.barW))) * Math.max(0, this.dur);
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      // 轨道和已播放部分
      Stack({ alignContent: Alignment.Start }) {
        // 已播放部分：宽度 = 进度比例 × 轨道宽，主题色渐变；拖动时动画时长为 0，紧跟手指
        Column().width(this.frac() * this.barW).height('100%')
          .linearGradient({ angle: 90, colors: [[withA(this.accent, 0.6), 0], [this.accent, 1]] })
          .borderRadius(4)
          // 位置变化用 250ms 线性补间：播放进度只有 4Hz 刷新，补间让圆头平滑移动；拖动时不补间
          .animation({ duration: this.active ? 0 : 250, curve: Curve.Linear })
      }
      // 轨道：平时 4 高，按下加粗到 8
      .width('100%').height(this.active ? 8 : 4).borderRadius(4)
      .backgroundColor('rgba(255,255,255,0.14)')
      .animation({ duration: 260, curve: curves.springMotion(0.35, 0.7) })

      // 光晕
      // 主题色光晕：以圆头为中心的 36 圆，按下时淡入放大
      Circle().width(36).height(36).fill(this.accent)
        .opacity(this.active ? 0.28 : 0).scale({ x: this.active ? 1 : 0.4, y: this.active ? 1 : 0.4 })
        .animation({ duration: 300, curve: curves.springMotion(0.4, 0.6) })
        .position({ x: this.frac() * this.barW - 18, y: 4 })
        .animation({ duration: this.active ? 0 : 250, curve: Curve.Linear })
        .hitTestBehavior(HitTestMode.Transparent)

      // 圆形拖动头
      // 圆形拖动头 14×14：按下放大到 1.5 倍并加大光晕
      Column().width(14).height(14).borderRadius(7).backgroundColor(C.TEXT)   // Circle 的投影是方的，用圆角 Column
        .shadow({ radius: this.active ? 14 : 6, color: this.accent, offsetX: 0, offsetY: 0 })
        .scale({ x: this.active ? 1.5 : 1, y: this.active ? 1.5 : 1 })
        .animation({ duration: 300, curve: curves.springMotion(0.35, 0.55) })
        .position({ x: this.frac() * this.barW - 7, y: 15 })
        .animation({ duration: this.active ? 0 : 250, curve: Curve.Linear })
        .hitTestBehavior(HitTestMode.Transparent)

      // 时间气泡
      // 头顶的时间气泡：按下才出现，位置限制在轨道范围内（宽 60，水平居中于圆头）
      Text(fmtTime(this.dragV)).fontSize(12).fontWeight(FontWeight.Bold).fontColor('#1A1410')
        .padding({ left: 9, right: 9, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.accent)
        .width(60).textAlign(TextAlign.Center)
        .opacity(this.active ? 1 : 0)
        .scale({ x: this.active ? 1 : 0.6, y: this.active ? 1 : 0.6, centerY: '100%' })
        .translate({ y: this.active ? 0 : 8 })
        .animation({ duration: 280, curve: curves.springMotion(0.35, 0.65) })
        // x 夹在 [0, 轨道宽-60]，气泡不会冒出两侧；y=-22 在轨道上方
        .position({ x: Math.min(this.barW - 60, Math.max(0, this.frac() * this.barW - 30)), y: -22 })
        .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%').height(44)
    .hitTestBehavior(HitTestMode.Block)   // 拖进度条时不让触摸穿到后面的 3D 场景去转镜头
    // 布局完成后记下宽度
    .onAreaChange((_o: Area, n: Area) => this.barW = Number(n.width))
    .onTouch((e: TouchEvent) => {
      // 优先取按下的触点；抬起/取消事件里 touches 为空，改取 changedTouches
      const t: TouchObject | undefined = e.touches[0] ?? e.changedTouches[0];
      if (t === undefined) {
        return;
      }
      const v: number = this.valueAt(t.x);
      if (e.type === TouchType.Down) {
        Haptic.tap();
        this.dragV = v;
        this.active = true;
        this.onDrag(true, v);
      } else if (e.type === TouchType.Move && this.active) {
        this.dragV = v;
        this.onDrag(true, v);
      } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
        if (this.active) {
          this.active = false;
          this.onDrag(false, v);
          // 只有正常抬起才真正跳转；取消（被系统打断）不跳
          if (e.type === TouchType.Up) {
            this.onSeek(v);
          }
        }
      }
      // 阻止触摸继续向下传给 3D 场景
      e.stopPropagation();
    })
  }
}
