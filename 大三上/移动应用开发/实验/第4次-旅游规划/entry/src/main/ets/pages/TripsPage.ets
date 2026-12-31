/**
 * 我的行程：多条行程的新建、切换、改名、删除（ArkData 关系库持久化）。
 */
import { window } from '@kit.ArkUI';
import { TripStore } from '../service/TripStore';
import { TripBrief } from '../model/TripModels';
import { stamp } from '../common/TimeUtil';
import { bottomInset } from '../common/SafeArea';
import { PageHeader, PillButton } from '../components/Widgets';
import { CINNABAR, CINNABAR_D, GROUND, INK, INK2, INK3, PINE, PINE_D, PINE_T } from '../common/Theme';

@ComponentV2
export struct TripsPage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local store: TripStore = TripStore.get();
  /** 编辑框：-2 关闭，-1 新建，其余为改名的行程 id */
  @Local editId: number = -2;
  @Local draft: string = '';

  aboutToAppear(): void {
    this.store.refreshBriefs();
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private async submit(): Promise<void> {
    const name: string = this.draft.trim();
    if (this.editId === -1) {
      await this.store.newTrip(name);
      this.editId = -2;
      this.toast('已新建并切换到该行程');
      this.pathStack.pop();
      return;
    }
    if (name.length === 0) {
      this.toast('名称不能为空');
      return;
    }
    if (this.editId === this.store.trip.id) {
      await this.store.renameTrip(name);
    }
    this.editId = -2;
  }

  private confirmDelete(b: TripBrief): void {
    this.getUIContext().showAlertDialog({
      title: `删除「${b.name}」？`,
      message: '该行程的所有地点和打卡记录都会删除（相册原图保留）。',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除', fontColor: CINNABAR_D, action: () => {
          this.store.deleteTrip(b.id);
        }
      }
    });
  }

  build() {
    NavDestination() {
      Column() {
        PageHeader({ title: '我的行程', onBack: () => this.pathStack.pop() })

        if (this.editId !== -2) {
          Column({ space: 10 }) {
            Text(this.editId === -1 ? '新建行程' : '修改名称').fontSize(15).fontWeight(FontWeight.Bold).fontColor(INK)
            TextInput({ text: this.draft, placeholder: '例如：杭州两日游 Day1' })
              .height(44)
              .defaultFocus(true)
              .onChange((v: string) => {
                this.draft = v;
              })
              .onSubmit(() => this.submit())
              .id('tripNameInput')
            Row({ space: 10 }) {
              PillButton({ label: '取消', pillHeight: 38, fill: true, onTap: () => {
                this.editId = -2;
              } }).layoutWeight(1)
              PillButton({ label: this.editId === -1 ? '创建' : '保存', solid: true, pillHeight: 38, fill: true,
                onTap: () => this.submit() }).layoutWeight(1).id('btnTripSubmit')
            }
          }
          .alignItems(HorizontalAlign.Start)
          .padding(16)
          .margin({ left: 16, right: 16, bottom: 12 })
          .borderRadius(20)
          .backgroundColor('#FFFFFF')
        } else {
          Row() {
            PillButton({ icon: $r('sys.symbol.plus'), label: '新建行程', solid: true, pillHeight: 40, onTap: () => {
              this.draft = '';
              this.editId = -1;
            } }).id('btnNewTrip')
            Blank()
            PillButton({ icon: $r('sys.symbol.picture'), label: '载入示例：武汉一日游', pillHeight: 40, onTap: async () => {
              await this.store.loadDemo();
              this.toast('已载入示例行程（含风景打卡照）');
              this.pathStack.pop();
            } }).id('btnDemoTrip')
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 12 })
        }

        List({ space: 12 }) {
          ForEach(this.store.briefs, (b: TripBrief) => {
            ListItem() {
              this.tripRow(b)
            }
          }, (b: TripBrief) => `${b.id}-${b.name}-${b.stopCount}-${b.photoCount}-${this.store.trip.id}`)
        }
        .layoutWeight(1)
        .padding({ left: 16, right: 16 })
        .contentEndOffset(bottomInset(this.avoid) + 20)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(GROUND)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .hideTitleBar(true)
    .backgroundColor(GROUND)
  }

  @Builder
  tripRow(b: TripBrief) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(b.name).fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (b.id === this.store.trip.id) {
          Text('当前').fontSize(12).fontColor(PINE_D).fontWeight(FontWeight.Bold)
            .padding({ left: 8, right: 8, top: 2, bottom: 2 }).borderRadius(10).backgroundColor(PINE_T)
        }
      }
      .width('100%')
      Text(`${b.stopCount} 个目的地 · ${b.photoCount} 张打卡照片 · 创建于 ${stamp(b.createdAt)}`)
        .fontSize(12).fontColor(INK3)
      Row({ space: 10 }) {
        if (b.id !== this.store.trip.id) {
          PillButton({ label: '切换到此行程', solid: true, pillHeight: 32, onTap: async () => {
            await this.store.switchTrip(b.id);
            this.toast(`已切换到「${b.name}」`);
            this.pathStack.pop();
          } })
        } else {
          PillButton({ label: '改名', pillHeight: 32, onTap: () => {
            this.draft = b.name;
            this.editId = b.id;
          } })
        }
        Blank()
        PillButton({ label: '删除', pillHeight: 32, bg: '#FBE9E5', fg: CINNABAR_D, onTap: () => this.confirmDelete(b) })
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .borderRadius(20)
    .backgroundColor('#FFFFFF')
    .border(b.id === this.store.trip.id ? { width: 2, color: PINE } : { width: 0 })
  }
}
