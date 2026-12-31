/**
 * 城市总览：同一界面列出所有城市的当前天气。
 * 每张卡片用该城市自己的天空色；左滑删除；长按拖动排序；
 * 「编辑」进入 API 26 的 List 编辑模式，滑动多选后批量删除。
 */
import { promptAction, window } from '@kit.ArkUI';
import { bottomInset, topInset } from '../common/SafeArea';
import { cardGradient, TEXT_DIM, TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { codeIcon, codeText, themeOf } from '../common/WeatherCode';
import { hhmm } from '../common/Advice';
import { CityWeather } from '../model/WeatherModels';
import { WeatherStore } from '../service/WeatherStore';
import { SkyBackground } from '../components/SkyBackground';
import { PageHeader } from '../components/PageHeader';

@ComponentV2
export struct CityListPage {
  @Consumer('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local store: WeatherStore = WeatherStore.get();
  @Local editing: boolean = false;
  /** 编辑模式下选中的城市 id */
  @Local selectedIds: number[] = [];

  private isSelected(id: number): boolean {
    return this.selectedIds.includes(id);
  }

  private toggle(id: number, on: boolean): void {
    if (on && !this.isSelected(id)) {
      this.selectedIds = [...this.selectedIds, id];
    } else if (!on) {
      this.selectedIds = this.selectedIds.filter((x: number): boolean => x !== id);
    }
  }

  private async removeSelected(): Promise<void> {
    const ids: number[] = [...this.selectedIds];
    for (const id of ids) {
      await this.store.removeCity(id);
    }
    promptAction.openToast({ message: `已删除 ${ids.length} 个城市` });
    this.selectedIds = [];
    this.editing = false;
  }

  /** 左滑出现的删除按钮 */
  @Builder
  deleteAction(cw: CityWeather) {
    Row() {
      Image($r('app.media.ic_trash')).width(22).height(22)
    }
    .width(72)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(22)
    .backgroundColor('#E5484D')
    .margin({ left: 10 })
    .onClick(() => {
      this.store.removeCity(cw.city.id);
    })
  }

  /** 一张城市卡片 */
  @Builder
  cityCard(cw: CityWeather) {
    Row() {
      Column({ space: 4 }) {
        Row({ space: 4 }) {
          if (cw.city.located) {
            Image($r('app.media.ic_nav')).width(14).height(14)
          }
          Text(cw.city.name).fontSize(22).fontColor(TEXT_MAIN).fontWeight(FontWeight.Medium)
        }
        Text(cw.city.located ? '我的位置' : (cw.city.admin.length > 0 ? cw.city.admin : cw.city.country))
          .fontSize(12)
          .fontColor(TEXT_SUB)
        Blank()
        Text(cw.data !== undefined ? codeText(cw.data.current.code) : (cw.loading ? '更新中…' : '暂无数据'))
          .fontSize(14)
          .fontColor(TEXT_MAIN)
      }
      .alignItems(HorizontalAlign.Start)
      .height('100%')
      .layoutWeight(1)

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          if (cw.data !== undefined) {
            Image(codeIcon(cw.data.current.code, cw.data.current.isDay)).width(30).height(30)
          }
          Text(cw.data !== undefined ? `${cw.data.current.temp}°` : '--')
            .fontSize(44)
            .fontWeight(FontWeight.Lighter)
            .fontColor(TEXT_MAIN)
        }
        Blank()
        if (cw.data !== undefined && cw.data.days.length > 0) {
          Text(`${cw.data.days[0].tMax}° / ${cw.data.days[0].tMin}°`).fontSize(13).fontColor(TEXT_SUB)
          Text(`${hhmm(cw.data.updatedAt)} 更新`).fontSize(11).fontColor(TEXT_DIM)
        }
      }
      .alignItems(HorizontalAlign.End)
      .height('100%')
    }
    .width('100%')
    .height(112)
    .padding(16)
    .borderRadius(22)
    .linearGradient(cardGradient(themeOf(cw)))
    .border({ width: 1, color: 'rgba(255,255,255,0.18)' })
    .shadow({ radius: 16, color: 'rgba(0,0,0,0.18)', offsetY: 6 })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        SkyBackground({ theme: 'nightCloudy', animated: false })
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

        Column() {
          PageHeader({ title: '城市管理', onBack: () => {
            this.pathStack.pop();
          } })
          // 搜索入口
          Row({ space: 8 }) {
            Image($r('app.media.ic_search')).width(18).height(18).opacity(0.7)
            Text('搜索城市（中文）').fontSize(15).fontColor(TEXT_DIM)
          }
          .width('100%')
          .height(44)
          .padding({ left: 14 })
          .borderRadius(22)
          .backgroundColor('rgba(255,255,255,0.12)')
          .margin({ bottom: 12 })
          .onClick(() => {
            this.pathStack.pushPathByName('search', null);
          })

          Row() {
            Text(this.editing ? `已选 ${this.selectedIds.length} 个，滑过卡片可连续多选` : `共 ${this.store.list.length} 个城市 · 长按拖动排序`)
              .fontSize(12)
              .fontColor(TEXT_DIM)
            Blank()
            if (this.editing) {
              Text('删除')
                .fontSize(14)
                .fontColor(this.selectedIds.length > 0 ? '#FF8A8A' : TEXT_DIM)
                .margin({ right: 16 })
                .onClick(() => {
                  if (this.selectedIds.length > 0) {
                    this.removeSelected();
                  }
                })
            }
            Text(this.editing ? '完成' : '编辑')
              .fontSize(14)
              .fontColor(TEXT_MAIN)
              .onClick(() => {
                this.editing = !this.editing;
                this.selectedIds = [];
              })
          }
          .width('100%')
          .margin({ bottom: 8 })

          List({ space: 12 }) {
            ForEach(this.store.list, (cw: CityWeather, i: number) => {
              ListItem() {
                this.cityCard(cw)
              }
              .swipeAction(this.editing ? {} : { end: { builder: () => {
                this.deleteAction(cw);
              } } })
              .selectable(this.editing)
              .selected(this.isSelected(cw.city.id))
              .onSelect((on: boolean) => {
                this.toggle(cw.city.id, on);
              })
              .onClick(() => {
                if (this.editing) {
                  this.toggle(cw.city.id, !this.isSelected(cw.city.id));
                  return;
                }
                this.store.currentIndex = i;
                this.pathStack.pop();
              })
            }, (cw: CityWeather) => `${cw.city.id}`)
              .onMove((from: number, to: number) => {
                this.store.move(from, to);
              })
          }
          .enableEditMode(this.editing)
          .editModeOptions({ useDefaultMultiSelectStyle: true })
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .contentEndOffset(bottomInset(this.avoid) + 16)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: topInset(this.avoid) })
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
  }
}
