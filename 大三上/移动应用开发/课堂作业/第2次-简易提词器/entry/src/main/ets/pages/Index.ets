import { picker, fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { THEMES, ORIENT_NAMES, SAMPLE_TEXT, SettingStore, ThemeItem } from '../common/Settings';

@Entry
@Component
struct Index {
  @StorageLink('script') script: string = '';
  @StorageLink('fontSize') fontSize: number = 40;
  @StorageLink('speed') speed: number = 50;
  @StorageLink('themeIdx') themeIdx: number = 0;
  @StorageLink('mirror') mirror: boolean = false;
  @StorageLink('orient') orient: number = 0;
  @State isLandscape: boolean = false;
  @State previewMode: boolean = false;

  onPageHide(): void {
    SettingStore.save();
  }

  toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1500 });
  }

  wordCount(): number {
    return this.script.replace(/\s/g, '').length;
  }

  // 通过系统文件选择器导入手机中的文本文件
  async importFile(): Promise<void> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['文本文件|.txt,.md'];
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const documentPicker = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await documentPicker.select(options);
      if (uris.length === 0) {
        return;
      }
      const file = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
      const size = fs.statSync(file.fd).size;
      const buf = new ArrayBuffer(size);
      fs.readSync(file.fd, buf);
      fs.closeSync(file);
      const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
      this.script = decoder.decodeToString(new Uint8Array(buf));
      this.previewMode = false;
      this.toast(`已导入 ${this.wordCount()} 字`);
    } catch (e) {
      this.toast('导入失败：' + JSON.stringify(e));
    }
  }

  // 编辑页手动切换横竖屏
  async switchOrientation(): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const win = await window.getLastWindow(ctx);
      await win.setPreferredOrientation(this.isLandscape ? window.Orientation.PORTRAIT : window.Orientation.LANDSCAPE);
    } catch (e) {
      this.toast('切换方向失败');
    }
  }

  start(): void {
    if (this.script.trim().length === 0) {
      this.toast('请先输入或导入提词内容');
      return;
    }
    SettingStore.save();
    this.getUIContext().getRouter().pushUrl({ url: 'pages/Prompter' });
  }

  @Builder
  EditorArea() {
    Column() {
      Row() {
        Text(this.previewMode ? '效果预览' : '编辑稿件').fontSize(16).fontWeight(FontWeight.Medium)
        Blank()
        Button(this.previewMode ? '返回编辑' : '预览')
          .fontSize(14)
          .height(32)
          .onClick(() => {
            this.previewMode = !this.previewMode;
          })
      }
      .width('100%')
      .margin({ bottom: 8 })

      if (this.previewMode) {
        Scroll() {
          Text(this.script)
            .fontSize(this.fontSize)
            .fontColor(THEMES[this.themeIdx].text)
            .lineHeight(this.fontSize * 1.6)
            .width('100%')
            .padding(16)
            .scale({ x: this.mirror ? -1 : 1 })
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .backgroundColor(THEMES[this.themeIdx].bg)
        .borderRadius(8)
      } else {
        TextArea({ text: $$this.script, placeholder: '在此输入或粘贴提词内容，也可以点击“导入文件”' })
          .width('100%')
          .layoutWeight(1)
          .fontSize(16)
      }
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  SettingsPanel() {
    Column({ space: 8 }) {
      Row() {
        Text('字号').fontSize(14).width(64)
        Slider({ value: this.fontSize, min: 20, max: 80, step: 2 })
          .layoutWeight(1)
          .onChange((v: number) => {
            this.fontSize = Math.round(v);
          })
        Text(`${this.fontSize}`).fontSize(14).width(32)
      }.width('100%')

      Row() {
        Text('滚动速度').fontSize(14).width(64)
        Slider({ value: this.speed, min: 10, max: 200, step: 5 })
          .layoutWeight(1)
          .onChange((v: number) => {
            this.speed = Math.round(v);
          })
        Text(`${this.speed}`).fontSize(14).width(32)
      }.width('100%')

      Row() {
        Text('配色').fontSize(14).width(64)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(THEMES, (t: ThemeItem, i: number) => {
            Text(t.name)
              .fontSize(12)
              .fontColor(t.text)
              .backgroundColor(t.bg)
              .padding(6)
              .margin(3)
              .borderRadius(4)
              .border({ width: i === this.themeIdx ? 3 : 1, color: i === this.themeIdx ? '#FF6D00' : '#CCCCCC' })
              .onClick(() => {
                this.themeIdx = i;
              })
          })
        }.layoutWeight(1)
      }.width('100%')

      Row() {
        Text('镜像翻转').fontSize(14).width(64)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.mirror })
          .onChange((on: boolean) => {
            this.mirror = on;
          })
      }.width('100%')

      Row({ space: 6 }) {
        Text('提词方向').fontSize(14).width(64)
        ForEach(ORIENT_NAMES, (n: string, i: number) => {
          Button(n)
            .fontSize(12)
            .height(30)
            .backgroundColor(i === this.orient ? '#0A59F7' : '#E5E5EA')
            .fontColor(i === this.orient ? Color.White : Color.Black)
            .onClick(() => {
              this.orient = i;
            })
        })
      }.width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#F1F3F5')
    .borderRadius(12)
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('简易提词器').fontSize(22).fontWeight(FontWeight.Bold)
        Blank()
        Text(`${this.wordCount()} 字 · 约 ${Math.max(1, Math.ceil(this.wordCount() / 200))} 分钟`)
          .fontSize(13)
          .fontColor('#666666')
          .margin({ right: 8 })
        Button(this.isLandscape ? '切竖屏' : '切横屏')
          .fontSize(13)
          .height(30)
          .onClick(() => this.switchOrientation())
      }
      .width('100%')

      if (this.isLandscape) {
        Row({ space: 12 }) {
          this.EditorArea()
          Scroll() {
            this.SettingsPanel()
          }
          .width('45%')
          .height('100%')
          .align(Alignment.Top)
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        this.EditorArea()
        this.SettingsPanel()
      }

      Row({ space: 8 }) {
        Button('导入文件').fontSize(14).height(40).onClick(() => this.importFile())
        Button('示例').fontSize(14).height(40).backgroundColor('#E5E5EA').fontColor(Color.Black)
          .onClick(() => {
            this.script = SAMPLE_TEXT;
          })
        Button('清空').fontSize(14).height(40).backgroundColor('#E5E5EA').fontColor(Color.Black)
          .onClick(() => {
            this.script = '';
          })
        Button('开始提词').fontSize(15).height(40).layoutWeight(1).backgroundColor('#FF6D00')
          .onClick(() => this.start())
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      this.isLandscape = Number(newValue.width) > Number(newValue.height);
    })
  }
}
