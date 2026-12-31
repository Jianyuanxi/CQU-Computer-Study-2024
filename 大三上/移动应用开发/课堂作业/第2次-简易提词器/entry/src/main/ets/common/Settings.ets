import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

// 提词配色方案
export interface ThemeItem {
  name: string;
  text: string;
  bg: string;
}

export const THEMES: ThemeItem[] = [
  { name: '黑底白字', text: '#FFFFFF', bg: '#000000' },
  { name: '黑底黄字', text: '#FFD54F', bg: '#000000' },
  { name: '白底黑字', text: '#000000', bg: '#FFFFFF' },
  { name: '蓝底白字', text: '#FFFFFF', bg: '#0D47A1' }
];

// 提词页方向：0 跟随系统 1 竖屏 2 横屏
export const ORIENT_NAMES: string[] = ['跟随系统', '竖屏', '横屏'];

export const SAMPLE_TEXT: string =
  '各位老师、同学们，大家好！\n' +
  '今天我要介绍的是一款基于 HarmonyOS 开发的简易提词器应用。\n' +
  '它可以输入或从手机导入演讲稿，按照设定的字号、颜色和速度自动滚动文字，' +
  '帮助演讲者在录制视频或现场发言时保持流畅、自然。\n' +
  '应用支持横竖屏切换：编辑页面会根据屏幕方向自动调整布局，' +
  '提词页面可以指定横屏或竖屏全屏显示。\n' +
  '在提词过程中，轻触屏幕即可暂停或继续，还可以随时加速、减速、镜像翻转，' +
  '配合提词器玻璃使用也没有问题。\n' +
  '以上就是我的介绍，谢谢大家！';

const STORE_NAME: string = 'prompter_store';

// 设置与稿件持久化：启动时读入 AppStorage，页面通过 @StorageLink 双向绑定
export class SettingStore {
  private static pref: preferences.Preferences | undefined = undefined;

  static init(context: common.UIAbilityContext): void {
    try {
      SettingStore.pref = preferences.getPreferencesSync(context, { name: STORE_NAME });
    } catch (e) {
      SettingStore.pref = undefined;
    }
    const p = SettingStore.pref;
    AppStorage.setOrCreate<string>('script', p ? p.getSync('script', SAMPLE_TEXT) as string : SAMPLE_TEXT);
    AppStorage.setOrCreate<number>('fontSize', p ? p.getSync('fontSize', 40) as number : 40);
    AppStorage.setOrCreate<number>('speed', p ? p.getSync('speed', 50) as number : 50);
    AppStorage.setOrCreate<number>('themeIdx', p ? p.getSync('themeIdx', 0) as number : 0);
    AppStorage.setOrCreate<boolean>('mirror', p ? p.getSync('mirror', false) as boolean : false);
    AppStorage.setOrCreate<number>('orient', p ? p.getSync('orient', 0) as number : 0);
  }

  static save(): void {
    const p = SettingStore.pref;
    if (!p) {
      return;
    }
    p.putSync('script', AppStorage.get<string>('script') ?? '');
    p.putSync('fontSize', AppStorage.get<number>('fontSize') ?? 40);
    p.putSync('speed', AppStorage.get<number>('speed') ?? 50);
    p.putSync('themeIdx', AppStorage.get<number>('themeIdx') ?? 0);
    p.putSync('mirror', AppStorage.get<boolean>('mirror') ?? false);
    p.putSync('orient', AppStorage.get<number>('orient') ?? 0);
    p.flush().catch(() => {
    });
  }
}
