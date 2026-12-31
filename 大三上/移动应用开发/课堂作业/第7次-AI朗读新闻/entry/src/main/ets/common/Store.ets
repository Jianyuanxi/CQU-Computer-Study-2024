import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { NewsItem } from './DeepSeek';
import { ALL_CATEGORIES } from './Theme';

const PREF_NAME = 'speaknews';

/**
 * 全局状态：设置项、今日新闻、收藏。
 * 所有改动都通过 save* 方法写回 preferences，下次打开还在。
 */
@ObservedV2
export class Store {
  @Trace apiKey: string = '';
  @Trace count: number = 8;
  @Trace cats: string[] = ['科技', '财经', '体育', '国际', '社会'];
  @Trace speed: number = 1.0;
  @Trace pitch: number = 1.0;
  @Trace autoNext: boolean = true;

  @Trace news: NewsItem[] = [];
  @Trace newsDate: string = '';
  @Trace favorites: NewsItem[] = [];

  /** 沉浸式窗口的状态栏、导航条高度（px），由 EntryAbility 写入 */
  @Trace topPx: number = 0;
  @Trace bottomPx: number = 0;

  @Trace loading: boolean = false;
  @Trace loadingText: string = '';

  private pref?: preferences.Preferences;
  private static inst?: Store;

  /** 懒加载单例：静态初始化早于 @ObservedV2 生效，不能写成 static readonly */
  static get(): Store {
    if (!Store.inst) {
      Store.inst = new Store();
    }
    return Store.inst;
  }

  async load(ctx: common.Context): Promise<void> {
    this.pref = await preferences.getPreferences(ctx, PREF_NAME);
    const p = this.pref;
    this.apiKey = p.getSync('apiKey', '') as string;
    this.count = p.getSync('count', 8) as number;
    this.speed = p.getSync('speed', 1.0) as number;
    this.pitch = p.getSync('pitch', 1.0) as number;
    this.autoNext = p.getSync('autoNext', true) as boolean;
    const cats = JSON.parse(p.getSync('cats', '[]') as string) as string[];
    if (cats.length > 0) {
      this.cats = cats.filter((c: string) => ALL_CATEGORIES.indexOf(c) >= 0);
    }
    this.news = JSON.parse(p.getSync('news', '[]') as string) as NewsItem[];
    this.newsDate = p.getSync('newsDate', '') as string;
    this.favorites = JSON.parse(p.getSync('favorites', '[]') as string) as NewsItem[];
  }

  saveSettings(): void {
    if (!this.pref) {
      return;
    }
    this.pref.putSync('apiKey', this.apiKey.trim());
    this.pref.putSync('count', this.count);
    this.pref.putSync('cats', JSON.stringify(this.cats));
    this.pref.putSync('speed', this.speed);
    this.pref.putSync('pitch', this.pitch);
    this.pref.putSync('autoNext', this.autoNext);
    this.pref.flush();
  }

  /** 新生成的新闻整体替换当天缓存，断网时也能看、能听 */
  saveNews(items: NewsItem[], date: string): void {
    this.news = items;
    this.newsDate = date;
    if (this.pref) {
      this.pref.putSync('news', JSON.stringify(items));
      this.pref.putSync('newsDate', date);
      this.pref.flush();
    }
  }

  /** 链接朗读得到的单条新闻插到最前面 */
  addNews(item: NewsItem): void {
    this.saveNews([item].concat(this.news), this.newsDate);
  }

  isFav(id: string): boolean {
    return this.favorites.some((n: NewsItem) => n.id === id);
  }

  toggleFav(item: NewsItem): boolean {
    if (this.isFav(item.id)) {
      this.favorites = this.favorites.filter((n: NewsItem) => n.id !== item.id);
    } else {
      this.favorites = [item].concat(this.favorites);
    }
    if (this.pref) {
      this.pref.putSync('favorites', JSON.stringify(this.favorites));
      this.pref.flush();
    }
    return this.isFav(item.id);
  }

  toggleCat(c: string): void {
    if (this.cats.indexOf(c) >= 0) {
      if (this.cats.length > 1) {
        this.cats = this.cats.filter((x: string) => x !== c);
      }
    } else {
      this.cats = this.cats.concat([c]);
    }
    this.saveSettings();
  }

  /** 按每分钟约 240 字估算朗读时长 */
  static minutes(items: NewsItem[], speed: number): number {
    let chars = 0;
    items.forEach((n: NewsItem) => chars += n.title.length + n.content.length);
    return Math.max(1, Math.round(chars / (240 * speed)));
  }
}
