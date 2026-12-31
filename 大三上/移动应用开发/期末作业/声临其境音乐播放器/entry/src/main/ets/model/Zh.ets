/**
 * 繁体转简体：用系统 ICU 的 Hant-Hans 转写器（i18n.Transliterator），找不到时原样返回。
 * 歌词、联网返回的歌名歌手都先过一遍，界面上只出现简体，比对时也不会因繁简不同而匹配失败。
 */
import { i18n } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** 繁转简工具类（静态方法） */
export class Zh {
  // undefined=还没尝试创建；null=创建失败（以后不再重试，直接原样返回）
  private static tr: i18n.Transliterator | null | undefined = undefined;

  /** 繁体转简体；空串、转写器不可用时原样返回 */
  static simp(s: string): string {
    if (!s) {
      return s;
    }
    if (Zh.tr === undefined) {
      try {
        Zh.tr = i18n.Transliterator.getInstance('Hant-Hans');
      } catch (e) {
        Zh.tr = null;
        hilog.warn(0, 'Zh', 'no Hant-Hans transliterator');
      }
    }
    return Zh.tr === null ? s : Zh.tr.transform(s);
  }
}
