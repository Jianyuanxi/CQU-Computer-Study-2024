// 数据持久化：倒计时事件、历史记录，以及给服务卡片用的最近倒计时
import { preferences } from '@kit.ArkData';
import { formBindingData, formProvider } from '@kit.FormKit';
import { DateUtil } from './DateUtil';

const STORE_NAME: string = 'date_helper';
const KEY_EVENTS: string = 'events';
const KEY_HISTORY: string = 'history';
const KEY_FORMS: string = 'form_ids';
const MAX_HISTORY: number = 50;

// type: 0 倒计时（目标日），1 纪念日（从某天起累计），2 每年重复（生日/节日）
export class DateEvent {
  id: number = 0;
  title: string = '';
  date: string = '';
  type: number = 0;
  startDate: string = ''; // 倒计时的起点，用于显示进度环
}

export class HistoryItem {
  time: string = '';
  kind: string = '';
  content: string = '';
}

// 卡片展示数据
export class CardData {
  title: string = '还没有倒计时';
  days: string = '--';
  date: string = '';
}

export class Store {
  static prefs(ctx: Context): preferences.Preferences {
    return preferences.getPreferencesSync(ctx, { name: STORE_NAME } as preferences.Options);
  }

  static loadEvents(ctx: Context): DateEvent[] {
    const s: string = Store.prefs(ctx).getSync(KEY_EVENTS, '[]') as string;
    return JSON.parse(s) as DateEvent[];
  }

  static saveEvents(ctx: Context, list: DateEvent[]): void {
    const p: preferences.Preferences = Store.prefs(ctx);
    p.putSync(KEY_EVENTS, JSON.stringify(list));
    p.flushSync();
    Store.refreshForms(ctx);
  }

  static loadHistory(ctx: Context): HistoryItem[] {
    const s: string = Store.prefs(ctx).getSync(KEY_HISTORY, '[]') as string;
    return JSON.parse(s) as HistoryItem[];
  }

  static addHistory(ctx: Context, kind: string, content: string): HistoryItem[] {
    const list: HistoryItem[] = Store.loadHistory(ctx);
    const item: HistoryItem = new HistoryItem();
    const now: Date = new Date();
    item.time = `${DateUtil.format(now)} ${now.getHours().toString().padStart(2, '0')}:` +
      `${now.getMinutes().toString().padStart(2, '0')}`;
    item.kind = kind;
    item.content = content;
    list.unshift(item);
    if (list.length > MAX_HISTORY) {
      list.splice(MAX_HISTORY);
    }
    const p: preferences.Preferences = Store.prefs(ctx);
    p.putSync(KEY_HISTORY, JSON.stringify(list));
    p.flushSync();
    return list;
  }

  static clearHistory(ctx: Context): void {
    const p: preferences.Preferences = Store.prefs(ctx);
    p.putSync(KEY_HISTORY, '[]');
    p.flushSync();
  }

  // 事件到目标日还差几天（纪念日返回已过天数的相反数，不参与“最近”排序）
  static targetOf(e: DateEvent): string {
    return e.type === 2 ? DateUtil.nextYearly(e.date) : e.date;
  }

  // 最近一个未到期的倒计时
  static nearest(ctx: Context): CardData {
    return Store.nearestOf(Store.loadEvents(ctx));
  }

  static nearestOf(list: DateEvent[]): CardData {
    const today: string = DateUtil.today();
    const card: CardData = new CardData();
    let best: number = -1;
    list.forEach((e: DateEvent) => {
      if (e.type === 1) {
        return;
      }
      const left: number = DateUtil.diffDays(today, Store.targetOf(e));
      if (left >= 0 && (best < 0 || left < best)) {
        best = left;
        card.title = e.title;
        card.days = left.toString();
        card.date = Store.targetOf(e);
      }
    });
    return card;
  }

  static addFormId(ctx: Context, id: string): void {
    const p: preferences.Preferences = Store.prefs(ctx);
    const ids: string[] = JSON.parse(p.getSync(KEY_FORMS, '[]') as string) as string[];
    if (ids.indexOf(id) < 0) {
      ids.push(id);
    }
    p.putSync(KEY_FORMS, JSON.stringify(ids));
    p.flushSync();
  }

  static removeFormId(ctx: Context, id: string): void {
    const p: preferences.Preferences = Store.prefs(ctx);
    const ids: string[] = JSON.parse(p.getSync(KEY_FORMS, '[]') as string) as string[];
    p.putSync(KEY_FORMS, JSON.stringify(ids.filter((x: string) => x !== id)));
    p.flushSync();
  }

  static cardBinding(ctx: Context): formBindingData.FormBindingData {
    return formBindingData.createFormBindingData(Store.nearest(ctx));
  }

  // 数据变化后推送到所有已添加的桌面卡片
  static refreshForms(ctx: Context): void {
    const ids: string[] = JSON.parse(Store.prefs(ctx).getSync(KEY_FORMS, '[]') as string) as string[];
    ids.forEach((id: string) => {
      formProvider.updateForm(id, Store.cardBinding(ctx)).catch(() => {
        Store.removeFormId(ctx, id);
      });
    });
  }
}

