import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

/** 书签或历史记录的一条 */
export class PageItem {
  title: string = '';
  url: string = '';
  time: number = 0;
}

const DEFAULT_BOOKMARKS: PageItem[] = [
  { title: '智慧教务', url: 'https://my.cqu.edu.cn/', time: 0 },
  { title: '重庆大学官网', url: 'https://www.cqu.edu.cn/', time: 0 },
  { title: '图书馆', url: 'https://lib.cqu.edu.cn/', time: 0 },
  { title: '教务处', url: 'https://jwc.cqu.edu.cn/', time: 0 }
];

const HISTORY_MAX: number = 50;

/** 书签、浏览历史等非敏感数据存 Preferences（账号密码另存 Asset Store） */
export class LocalStore {
  private static pref: preferences.Preferences | undefined = undefined;

  static init(ctx: common.Context): void {
    LocalStore.pref = preferences.getPreferencesSync(ctx, { name: 'cquweb' });
  }

  private static readList(key: string, fallback: PageItem[]): PageItem[] {
    if (!LocalStore.pref) {
      return fallback;
    }
    const raw = LocalStore.pref.getSync(key, '') as string;
    if (raw === '') {
      return fallback;
    }
    try {
      return JSON.parse(raw) as PageItem[];
    } catch (e) {
      return fallback;
    }
  }

  private static writeList(key: string, list: PageItem[]): void {
    if (!LocalStore.pref) {
      return;
    }
    LocalStore.pref.putSync(key, JSON.stringify(list));
    LocalStore.pref.flush();
  }

  static bookmarks(): PageItem[] {
    return LocalStore.readList('bookmarks', DEFAULT_BOOKMARKS.slice());
  }

  /** 已收藏返回 false */
  static addBookmark(title: string, url: string): boolean {
    const list = LocalStore.bookmarks();
    if (list.some((b: PageItem) => b.url === url)) {
      return false;
    }
    list.push({ title: title, url: url, time: Date.now() });
    LocalStore.writeList('bookmarks', list);
    return true;
  }

  static removeBookmark(url: string): void {
    LocalStore.writeList('bookmarks', LocalStore.bookmarks().filter((b: PageItem) => b.url !== url));
  }

  /** 读取时也规整标题并去重，兼容旧版本存下的重复记录 */
  static history(): PageItem[] {
    const seen = new Set<string>();
    const out: PageItem[] = [];
    for (const h of LocalStore.readList('history', [])) {
      if (LocalStore.skipUrl(h.url)) {
        continue;
      }
      const title = LocalStore.normTitle(h.title, h.url);
      if (seen.has(title) || seen.has(h.url)) {
        continue;
      }
      seen.add(title);
      seen.add(h.url);
      out.push({ title: title, url: h.url, time: h.time });
    }
    return out;
  }

  /** 登录页、认证跳转页不进历史 */
  private static skipUrl(url: string): boolean {
    return url === '' || url.startsWith('about:') || url.indexOf('sso.cqu.edu.cn') >= 0 ||
      url.indexOf('/authserver/') >= 0;
  }

  private static normTitle(title: string, url: string): string {
    if (url.indexOf('/workspace/curriculum') >= 0) {
      return '我的课表';
    }
    if (url.indexOf('my.cqu.edu.cn') >= 0 && title.indexOf('智慧教务') >= 0) {
      return '智慧教务首页';
    }
    return title === '' ? url : title;
  }

  /**
   * 同一标题只留最新一条，最多 50 条。登录页和认证跳转页不记。
   * 教务站点是单页应用，各页标题都叫「智慧教务 - 重庆大学」，已知路径换成具体名字。
   */
  static addHistory(title: string, url: string): void {
    if (LocalStore.skipUrl(url)) {
      return;
    }
    title = LocalStore.normTitle(title, url);
    const list = LocalStore.history().filter((h: PageItem) => h.url !== url && h.title !== title);
    list.unshift({ title: title, url: url, time: Date.now() });
    LocalStore.writeList('history', list.slice(0, HISTORY_MAX));
  }

  static clearHistory(): void {
    LocalStore.writeList('history', []);
  }
}
