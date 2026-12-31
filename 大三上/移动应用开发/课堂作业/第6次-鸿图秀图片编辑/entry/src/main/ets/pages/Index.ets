import { HdsTabs, hdsMaterial } from '@kit.UIDesignKit';
import { SymbolGlyphModifier, promptAction } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { fileUri } from '@kit.CoreFileKit';
import { Theme, Pickers } from '../common/Theme';
import { ImageUtil } from '../common/ImageUtil';

interface QuickTool {
  name: string;
  desc: string;
  icon: Resource;
  tool: string;
  tint: string;   // 卡片底色
  ink: string;    // 图标色
}

interface FilterDemo {
  name: string;
  img: Resource;
}

@Entry
@Component
struct Index {
  @StorageLink('sharedUri') @Watch('onShared') sharedUri: string = '';
  @StorageProp('topPx') topPx: number = 0;
  @State curTab: number = 0;
  @State works: string[] = [];
  @State pieces: image.PixelMap[] = [];
  @State nineLoading: boolean = false;

  private tools: QuickTool[] = [
    { name: '一键美化', desc: '提亮 · 增色 · 一步到位', icon: $r('sys.symbol.wand_and_stars'), tool: 'beauty',
      tint: Theme.ACCENT, ink: '#FFFFFF' },
    { name: '裁剪旋转', desc: '1:1 · 4:3 · 16:9', icon: $r('sys.symbol.crop_rotate'), tool: 'crop',
      tint: '#EAF3FF', ink: '#0A84FF' },
    { name: '胶片滤镜', desc: '8 款调色随手换', icon: $r('sys.symbol.circle_lefthalf_inset_filled'), tool: 'filter',
      tint: '#F3EDFF', ink: '#8E5BE8' },
    { name: '时间水印', desc: '把此刻印在角落', icon: $r('sys.symbol.clock'), tool: 'stamp',
      tint: '#FFF5E3', ink: '#E08E00' }
  ];
  private demos: FilterDemo[] = [
    { name: '鲜艳', img: $r('app.media.sample_vivid') },
    { name: '胶片', img: $r('app.media.sample_film') },
    { name: '暖阳', img: $r('app.media.sample_warm') },
    { name: '清冷', img: $r('app.media.sample_cool') },
    { name: '怀旧', img: $r('app.media.sample_vintage') },
    { name: '黑白', img: $r('app.media.sample_gray') }
  ];

  private greeting(): string {
    const h = new Date().getHours();
    return h < 6 ? '夜深了' : h < 11 ? '早上好' : h < 14 ? '中午好' : h < 18 ? '下午好' : '晚上好';
  }

  private today(): string {
    const d = new Date();
    const w = ['日', '一', '二', '三', '四', '五', '六'][d.getDay()];
    return `${d.getMonth() + 1} 月 ${d.getDate()} 日 · 星期${w}`;
  }

  private ctx(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.refreshWorks();
    this.onShared();
  }

  onPageShow(): void {
    this.refreshWorks();
  }

  refreshWorks(): void {
    this.works = ImageUtil.listWorks(this.ctx());
  }

  /** 其他应用分享来的图片：直接进编辑页 */
  onShared(): void {
    if (this.sharedUri.length > 0) {
      const uri = this.sharedUri;
      this.sharedUri = '';
      this.openEditor(uri, '');
    }
  }

  openEditor(uri: string, tool: string): void {
    if (uri.length === 0) {
      return;
    }
    this.getUIContext().getRouter().pushUrl({ url: 'pages/Editor', params: { uri: uri, tool: tool } });
  }

  async fromCamera(tool: string): Promise<void> {
    try {
      this.openEditor(await Pickers.takePhoto(this.ctx()), tool);
    } catch (e) {
      promptAction.showToast({ message: '相机打不开，请从相册导入' });
    }
  }

  async fromAlbum(tool: string): Promise<void> {
    this.openEditor(await Pickers.pickPhoto(), tool);
  }

  // ---------- 创作 Tab ----------
  /** 相机对焦框：四个角 */
  @Builder
  FocusBox() {
    Stack() {
      Column().width(16).height(16).border({ width: { top: 2, left: 2 }, color: '#FFD60A' })
        .position({ x: 0, y: 0 })
      Column().width(16).height(16).border({ width: { top: 2, right: 2 }, color: '#FFD60A' })
        .position({ x: 48, y: 0 })
      Column().width(16).height(16).border({ width: { bottom: 2, left: 2 }, color: '#FFD60A' })
        .position({ x: 0, y: 48 })
      Column().width(16).height(16).border({ width: { bottom: 2, right: 2 }, color: '#FFD60A' })
        .position({ x: 48, y: 48 })
      Circle().width(4).height(4).fill('#FFD60A')
    }
    .width(64).height(64)
  }

  @Builder
  SectionTitle(title: string, sub: string) {
    Row() {
      Text(title).fontSize(18).fontWeight(FontWeight.Bold).fontColor(Theme.INK)
      Blank()
      Text(sub).fontSize(12).fontColor(Theme.INK2)
    }
    .width('100%')
    .margin({ top: 26, bottom: 12 })
  }

  @Builder
  HomeTab() {
    Scroll() {
      Column() {
        // 顶部：品牌小、问候大
        Row() {
          Row({ space: 6 }) {
            Stack() {
              SymbolGlyph($r('sys.symbol.camera_fill')).fontSize(12).fontColor([Color.White])
            }
            .width(22).height(22).borderRadius(7).backgroundColor(Theme.ACCENT)

            Text('鸿图秀').fontSize(15).fontWeight(FontWeight.Medium).fontColor(Theme.INK)
          }

          Blank()
          Text(this.today()).fontSize(12).fontColor(Theme.INK2)
        }
        .width('100%')
        .padding({ top: this.getUIContext().px2vp(this.topPx) + 10 })

        Text(`${this.greeting()}，今天修点什么？`)
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(Theme.INK)
          .width('100%').margin({ top: 14 })

        // 拍照：页面最大的元素，做成取景器的样子
        Stack({ alignContent: Alignment.TopStart }) {
          // 三分构图线
          Column().width(1).height('100%').backgroundColor('#40FFFFFF').position({ x: '33.3%', y: 0 })
          Column().width(1).height('100%').backgroundColor('#40FFFFFF').position({ x: '66.6%', y: 0 })
          Row().height(1).width('100%').backgroundColor('#40FFFFFF').position({ x: 0, y: '33.3%' })
          Row().height(1).width('100%').backgroundColor('#40FFFFFF').position({ x: 0, y: '66.6%' })

          Column() {
            Text('拍一张\n马上修').fontSize(34).fontWeight(FontWeight.Bold).fontColor(Color.White).lineHeight(42)
            Text('调用系统相机，拍完直接进入编辑').fontSize(13).fontColor('#E6FFFFFF').margin({ top: 8 })
          }
          .alignItems(HorizontalAlign.Start)
          .padding(22)

          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.bolt_fill')).fontSize(12).fontColor([Color.White])
            Text('HDR · 自动').fontSize(11).fontColor(Color.White)
          }
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(12)
          .backgroundColor('#33FFFFFF')
          .position({ x: '100%', y: 20 })
          .markAnchor({ x: 112, y: 0 })

          Stack() {
            this.FocusBox()
          }
          .position({ x: '56%', y: 104 })

          Row({ space: 6 }) {
            Circle().width(7).height(7).fill('#FF453A')
            Text('后置相机 · 点任意处开拍').fontSize(12).fontColor('#E6FFFFFF')
          }
          .position({ x: 22, y: '100%' })
          .markAnchor({ x: 0, y: 36 })

          Stack() {
            Circle().width(84).height(84).fill('#55FFFFFF').stroke(Color.White).strokeWidth(4)
            Circle().width(62).height(62).fill(Color.White)
            SymbolGlyph($r('sys.symbol.camera_fill')).fontSize(28).fontColor([Theme.ACCENT])
          }
          .position({ x: '100%', y: '100%' })
          .markAnchor({ x: 104, y: 104 })
        }
        .width('100%')
        .height(290)
        .borderRadius(30)
        .clip(true)
        .linearGradient({
          angle: 160,
          colors: [['#9FC7E8', 0], ['#F3C9A0', 0.5], ['#E88A5C', 0.64], ['#4F6D5A', 0.65], ['#2F4A3C', 1]]
        })
        .shadow({ radius: 28, color: '#30E8402E', offsetY: 12 })
        .margin({ top: 16 })
        .onClick(() => {
          this.fromCamera('');
        })

        // 相册导入：第二大，右侧叠放最近作品
        Row({ space: 16 }) {
          Stack() {
            SymbolGlyph($r('sys.symbol.picture')).fontSize(32).fontColor([Theme.ACCENT])
          }
          .width(60).height(60).borderRadius(20).backgroundColor(Color.White)
          .shadow({ radius: 10, color: '#14000000', offsetY: 3 })

          Column({ space: 4 }) {
            Text('从相册导入').fontSize(20).fontWeight(FontWeight.Bold).fontColor(Theme.INK)
            Text('分享来的图也能改').fontSize(12).fontColor(Theme.INK2)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this.works.length > 0) {
            Stack() {
              ForEach(this.works.slice(0, 3), (p: string, i: number) => {
                Image(fileUri.getUriFromPath(p)).width(42).height(42).borderRadius(11)
                  .objectFit(ImageFit.Cover)
                  .border({ width: 2, color: Color.White })
                  .rotate({ angle: (i - 1) * 12 })
                  .offset({ x: (i - 1) * 13 })
                  .zIndex(3 - i)
              }, (p: string) => p)
            }
            .width(84).height(56)
          } else {
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(18).fontColor([Theme.INK2])
          }
        }
        .width('100%')
        .padding(18)
        .borderRadius(26)
        .backgroundColor(Theme.FILL)
        .margin({ top: 12 })
        .onClick(() => {
          this.fromAlbum('');
        })

        // 快捷工具：2x2 彩色大卡
        this.SectionTitle('快捷工具', '先选图，再直达工具')
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
          ForEach(this.tools, (t: QuickTool) => {
            Column() {
              Stack() {
                SymbolGlyph(t.icon).fontSize(22).fontColor([t.tool === 'beauty' ? Theme.ACCENT : t.ink])
              }
              .width(42).height(42).borderRadius(14).backgroundColor(Color.White)

              Blank()
              Text(t.name).fontSize(16).fontWeight(FontWeight.Bold)
                .fontColor(t.tool === 'beauty' ? Color.White : Theme.INK)
              Text(t.desc).fontSize(11).margin({ top: 3 })
                .fontColor(t.tool === 'beauty' ? '#E6FFFFFF' : Theme.INK2)
            }
            .alignItems(HorizontalAlign.Start)
            .width('48.5%')
            .height(124)
            .padding(14)
            .margin({ bottom: 10 })
            .borderRadius(22)
            .backgroundColor(t.tint)
            .onClick(() => {
              this.fromAlbum(t.tool);
            })
          }, (t: QuickTool) => t.tool)
        }
        .width('100%')

        // 滤镜灵感：同一张风景套 6 种滤镜，点一下选图并直接套用
        this.SectionTitle('滤镜灵感', '点一下套用到你的照片')
        Scroll() {
          Row({ space: 10 }) {
            ForEach(this.demos, (f: FilterDemo) => {
              Stack({ alignContent: Alignment.BottomStart }) {
                Image(f.img).width('100%').height('100%').objectFit(ImageFit.Cover)
                Column()
                  .width('100%').height(48)
                  .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#80000000', 1]] })
                Text(f.name).fontSize(13).fontWeight(FontWeight.Medium).fontColor(Color.White).margin(10)
              }
              .width(96).height(128).borderRadius(18).clip(true)
              .onClick(() => {
                this.fromAlbum(`filter:${f.name}`);
              })
            }, (f: FilterDemo) => f.name)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.Start)
        .width('100%')

        if (this.works.length > 0) {
          Row() {
            Text('最近作品').fontSize(18).fontWeight(FontWeight.Bold).fontColor(Theme.INK)
            Blank()
            Text(`全部 ${this.works.length}`).fontSize(13).fontColor(Theme.ACCENT).onClick(() => {
              this.curTab = 2;
            })
          }
          .width('100%').margin({ top: 26, bottom: 12 })

          Scroll() {
            Row({ space: 10 }) {
              ForEach(this.works.slice(0, 8), (p: string) => {
                Image(fileUri.getUriFromPath(p)).width(104).height(104).borderRadius(18).objectFit(ImageFit.Cover)
                  .onClick(() => {
                    this.openEditor(fileUri.getUriFromPath(p), '');
                  })
              }, (p: string) => p)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .align(Alignment.Start)
          .width('100%')
        }
      }
      .padding({ left: 16, right: 16, bottom: 120 })
    }
    .scrollBar(BarState.Off)
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .backgroundColor(Theme.BG)
  }

  // ---------- 九宫格 Tab ----------
  async pickNine(): Promise<void> {
    const uri = await Pickers.pickPhoto();
    if (uri.length === 0) {
      return;
    }
    this.nineLoading = true;
    try {
      const pm = await ImageUtil.loadPixelMap(uri);
      this.pieces = await ImageUtil.splitNine(pm);
      pm.release();
    } finally {
      this.nineLoading = false;
    }
  }

  async shareNine(): Promise<void> {
    const paths: string[] = [];
    for (let i = 0; i < this.pieces.length; i++) {
      paths.push(await ImageUtil.saveToCache(this.ctx(), this.pieces[i], `nine_${i + 1}`));
    }
    await ImageUtil.share(this.ctx(), paths);
  }

  @Builder
  NineTab() {
    Column() {
      Text('九宫格').fontSize(28).fontWeight(FontWeight.Bold).fontColor(Theme.INK).width('100%')
      Text('一张图切成 9 张，按顺序发朋友圈，好友那边刚好拼回一整张')
        .fontSize(13).fontColor(Theme.INK2).width('100%').margin({ top: 4 })

      Stack() {
        if (this.pieces.length === 9) {
          Grid() {
            ForEach(this.pieces, (pm: image.PixelMap, i: number) => {
              GridItem() {
                Stack({ alignContent: Alignment.TopStart }) {
                  Image(pm).width('100%').height('100%').objectFit(ImageFit.Cover)
                  Text(`${i + 1}`).fontSize(11).fontColor(Color.White).backgroundColor('#66000000')
                    .borderRadius(8).padding({ left: 6, right: 6, top: 1, bottom: 1 }).margin(6)
                }
              }
              .aspectRatio(1)
            }, (pm: image.PixelMap, i: number) => `${i}`)
          }
          .columnsTemplate('1fr 1fr 1fr')
          .columnsGap(4)
          .rowsGap(4)
        } else {
          // 空状态：示例图 + 切线预览，一眼看懂效果
          Stack() {
            Image($r('app.media.sample_scene')).width('100%').height('100%').objectFit(ImageFit.Cover)
              .opacity(0.55)
            Column().width(4).height('100%').backgroundColor(Color.White).position({ x: '33.3%', y: 0 })
              .markAnchor({ x: 2, y: 0 })
            Column().width(4).height('100%').backgroundColor(Color.White).position({ x: '66.6%', y: 0 })
              .markAnchor({ x: 2, y: 0 })
            Row().height(4).width('100%').backgroundColor(Color.White).position({ x: 0, y: '33.3%' })
              .markAnchor({ x: 0, y: 2 })
            Row().height(4).width('100%').backgroundColor(Color.White).position({ x: 0, y: '66.6%' })
              .markAnchor({ x: 0, y: 2 })
            Row({ space: 8 }) {
              if (this.nineLoading) {
                LoadingProgress().width(20).height(20).color(Theme.ACCENT)
              } else {
                SymbolGlyph($r('sys.symbol.plus')).fontSize(18).fontColor([Theme.ACCENT])
              }
              Text(this.nineLoading ? '正在切图…' : '选一张照片开始切图')
                .fontSize(15).fontWeight(FontWeight.Medium).fontColor(Theme.INK)
            }
            .padding({ left: 20, right: 20, top: 12, bottom: 12 })
            .borderRadius(24)
            .backgroundColor(Color.White)
            .shadow({ radius: 16, color: '#1F000000', offsetY: 4 })
          }
          .width('100%')
          .height('100%')
          .onClick(() => {
            this.pickNine();
          })
        }
      }
      .width('100%')
      .aspectRatio(1)
      .borderRadius(24)
      .clip(true)
      .backgroundColor(Theme.FILL)
      .margin({ top: 18 })

      Row({ space: 10 }) {
        Button() {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.picture')).fontSize(18).fontColor([Theme.INK])
            Text(this.pieces.length === 9 ? '换一张' : '选照片').fontSize(15).fontColor(Theme.INK)
          }
        }
        .type(ButtonType.Capsule).backgroundColor(Theme.FILL).height(50).layoutWeight(1)
        .onClick(() => {
          this.pickNine();
        })

        Button() {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.share')).fontSize(18).fontColor([Color.White])
            Text('分享 9 张').fontSize(15).fontColor(Color.White)
          }
        }
        .type(ButtonType.Capsule).backgroundColor(Theme.ACCENT).height(50).layoutWeight(1.3)
        .enabled(this.pieces.length === 9)
        .opacity(this.pieces.length === 9 ? 1 : 0.4)
        .onClick(() => {
          this.shareNine();
        })
      }
      .margin({ top: 18 })

      if (this.pieces.length === 9) {
        // 安全控件：点一下即获得一次保存授权，无需申请相册权限
        SaveButton({ icon: SaveIconStyle.FULL_FILLED, text: SaveDescription.SAVE_ALL, buttonType: ButtonType.Capsule })
          .fontColor(Theme.ACCENT)
          .iconColor(Theme.ACCENT)
          .backgroundColor(Theme.ACCENT_SOFT)
          .height(44)
          .onClick(async (event: ClickEvent, result: SaveButtonOnClickResult) => {
            if (result !== SaveButtonOnClickResult.SUCCESS) {
              return;
            }
            for (const pm of this.pieces) {
              await ImageUtil.saveToAlbum(this.ctx(), pm);
            }
            promptAction.showToast({ message: '9 张已存入相册' });
          })
        Blank().height(1)
      } else {
        Row() {
          ForEach(['选一张图', '自动切 9 张', '按序号发布'], (s: string, i: number) => {
            Column({ space: 6 }) {
              Text(`${i + 1}`).fontSize(13).fontWeight(FontWeight.Bold).fontColor(Theme.ACCENT)
                .width(26).height(26).textAlign(TextAlign.Center).borderRadius(13)
                .backgroundColor(Theme.ACCENT_SOFT)
              Text(s).fontSize(12).fontColor(Theme.INK2)
            }
            .layoutWeight(1)
          }, (s: string) => s)
        }
        .width('100%')
        .margin({ top: 22 })
      }
    }
    .padding({ left: 20, right: 20, top: this.getUIContext().px2vp(this.topPx) + 16 })
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }

  // ---------- 作品 Tab ----------
  @Builder
  WorksTab() {
    Column() {
      Row() {
        Text('作品').fontSize(28).fontWeight(FontWeight.Bold).fontColor(Theme.INK)
        Blank()
        Text(`${this.works.length} 张`).fontSize(13).fontColor(Theme.ACCENT)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(12).backgroundColor(Theme.ACCENT_SOFT)
      }
      .width('100%')
      Text('在鸿图秀里保存过的图片，点开可以接着改').fontSize(13).fontColor(Theme.INK2)
        .width('100%').margin({ top: 4, bottom: 16 })
      if (this.works.length === 0) {
        Column({ space: 14 }) {
          SymbolGlyph($r('sys.symbol.picture')).fontSize(48).fontColor([Theme.INK2])
          Text('还没有作品').fontSize(15).fontColor(Theme.INK)
          Button('去拍第一张').backgroundColor(Theme.ACCENT).fontColor(Color.White).height(44)
            .onClick(() => {
              this.curTab = 0;
            })
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .layoutWeight(1)
      } else {
        Grid() {
          ForEach(this.works, (p: string) => {
            GridItem() {
              Image(fileUri.getUriFromPath(p)).width('100%').height('100%').objectFit(ImageFit.Cover)
                .borderRadius(14)
                .onClick(() => {
                  this.openEditor(fileUri.getUriFromPath(p), '');
                })
            }
            .aspectRatio(1)
          }, (p: string) => p)
          GridItem() {
          }
          .height(110)
          .columnStart(0)
          .columnEnd(2)
        }
        .columnsTemplate('1fr 1fr 1fr')
        .columnsGap(6)
        .rowsGap(6)
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .padding({ left: 16, right: 16, top: this.getUIContext().px2vp(this.topPx) + 16 })
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }

  private tabSymbol(res: Resource): TabBarSymbol {
    return {
      normal: new SymbolGlyphModifier(res).fontColor([Theme.INK2]),
      selected: new SymbolGlyphModifier(res).fontColor([Theme.ACCENT])
    };
  }

  build() {
    HdsTabs({ barPosition: BarPosition.End, index: this.curTab }) {
      TabContent() {
        Stack({ alignContent: Alignment.Top }) {
          this.HomeTab()
          // 状态栏遮罩：滚动时内容不和时间、电量叠在一起
          Column()
            .width('100%')
            .height(this.getUIContext().px2vp(this.topPx) + 10)
            .linearGradient({ angle: 180, colors: [['#FFFFFFFF', 0], ['#FFFFFFFF', 0.75], ['#00FFFFFF', 1]] })
            .hitTestBehavior(HitTestMode.Transparent)
        }
      }
      .tabBar(new BottomTabBarStyle(this.tabSymbol($r('sys.symbol.house')), '创作')
        .labelStyle({ unselectedColor: Theme.INK2, selectedColor: Theme.ACCENT }))

      TabContent() {
        this.NineTab()
      }
      .tabBar(new BottomTabBarStyle(this.tabSymbol($r('sys.symbol.square_grid_2x2')), '九宫格')
        .labelStyle({ unselectedColor: Theme.INK2, selectedColor: Theme.ACCENT }))

      TabContent() {
        this.WorksTab()
      }
      .tabBar(new BottomTabBarStyle(this.tabSymbol($r('sys.symbol.picture')), '作品')
        .labelStyle({ unselectedColor: Theme.INK2, selectedColor: Theme.ACCENT }))
    }
    // 鸿蒙 6.1 HDS 悬浮页签：胶囊悬浮在内容上方 + 系统玻璃材质
    .barOverlap(true)
    .barFloatingStyle({
      barBottomMargin: 16,
      systemMaterialEffect: {
        materialType: hdsMaterial.MaterialType.ADAPTIVE,
        materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
      }
    })
    .onChange((i: number) => {
      this.curTab = i;
      if (i === 2) {
        this.refreshWorks();
      }
    })
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.BG)
  }
}
