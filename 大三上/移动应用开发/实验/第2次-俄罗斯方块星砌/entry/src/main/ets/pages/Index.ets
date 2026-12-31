/**
 * 入口页：Navigation 容器 + 首页。
 * 子页面（游戏、关卡、排行榜、设置）以 NavDestination 形式按名称路由。
 */
import { bottomInset, topInset } from '../common/SafeArea';
import { window } from '@kit.ArkUI';
import { StarfieldBg } from '../components/StarfieldBg';
import { GlassButton } from '../components/GlassPanel';
import { ACCENT, TEXT_MAIN, TEXT_SUB } from '../common/Theme';
import { SaveService } from '../service/SaveService';
import { GameArgs, GamePage } from './GamePage';
import { StagePage } from './StagePage';
import { LeaderboardPage } from './LeaderboardPage';
import { SettingsPage } from './SettingsPage';
import { STAGES } from '../model/Stages';

/** 首页标题的方块拼字装饰 */
@Builder
function logoBlocks() {
  Row({ space: 4 }) {
    ForEach(['#4FD8FF', '#FFD25A', '#B57BFF', '#5CF2A6', '#FF6B8A'], (c: string, i: number) => {
      Row()
        .width(14)
        .height(14)
        .borderRadius(4)
        .backgroundColor(c)
        .shadow({ radius: 10, color: c })
        .translate({ y: i % 2 === 0 ? 0 : -6 })
    }, (c: string) => c)
  }
}

@Entry
@ComponentV2
struct Index {
  @Provider('nav') pathStack: NavPathStack = new NavPathStack();
  @Env(ReadonlyEnvKey.WINDOW_AVOID_AREA) avoid: window.UIEnvWindowAvoidAreaInfoVP;
  @Local appear: boolean = false;

  @Builder
  pageMap(name: string, param: Object) {
    if (name === 'game') {
      GamePage()
    } else if (name === 'stages') {
      StagePage()
    } else if (name === 'leaderboard') {
      LeaderboardPage()
    } else if (name === 'settings') {
      SettingsPage()
    }
  }

  build() {
    Navigation(this.pathStack) {
      Stack() {
        StarfieldBg()
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        Column({ space: 14 }) {
          Blank()
          logoBlocks()
          Text('星 砌')
            .fontSize(56)
            .fontWeight(FontWeight.Bolder)
            .fontColor(TEXT_MAIN)
            .letterSpacing(12)
            .textShadow({ radius: 24, color: 'rgba(127,231,255,0.75)' })
          Text('把坠落的星光，砌回夜空')
            .fontSize(14)
            .fontColor(TEXT_SUB)
            .letterSpacing(4)
          Blank().height(28)
          if (SaveService.state.hasSave) {
            GlassButton({ label: '继续游戏', sub: '回到上次离开的地方', widthValue: 260, heightValue: 64, accent: ACCENT,
              onTap: () => {
                this.pathStack.pushPathByName('game', new GameArgs(0, true));
              } })
          }
          GlassButton({ label: '星图之旅', sub: `已点亮 ${SaveService.state.totalStars}/${STAGES.length * 3} 颗星`,
            widthValue: 260, heightValue: 64, onTap: () => {
              this.pathStack.pushPathByName('stages', null);
            } })
          GlassButton({ label: '无尽星河', sub: `最高分 ${SaveService.state.endlessBest}`, widthValue: 260, heightValue: 64,
            onTap: () => {
              SaveService.clearGame();
              this.pathStack.pushPathByName('game', new GameArgs(0, false));
            } })
          Row({ space: 12 }) {
            GlassButton({ label: '排行榜', widthValue: 124, heightValue: 48, onTap: () => {
              this.pathStack.pushPathByName('leaderboard', null);
            } })
            GlassButton({ label: '设置', widthValue: 124, heightValue: 48, onTap: () => {
              this.pathStack.pushPathByName('settings', null);
            } })
          }
          Blank()
          Text('HarmonyOS 26 · ArkTS').fontSize(10).fontColor('rgba(200,210,255,0.4)').margin({ bottom: bottomInset(this.avoid) + 8 })
        }
        .width('100%')
        .height('100%')
        .opacity(this.appear ? 1 : 0)
        .translate({ y: this.appear ? 0 : 30 })
        .animation({ duration: 700, curve: Curve.EaseOut })
        .onAppear(() => {
          this.appear = true;
        })
      }
      .width('100%')
      .height('100%')
    }
    .navDestination(this.pageMap)
    .hideTitleBar(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
  }
}
