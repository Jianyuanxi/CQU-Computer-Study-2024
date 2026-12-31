/**
 * 桌面卡片同步：
 * - 卡片扩展（EntryFormAbility，独立进程）添加/删除卡片时把卡片 id 记进 files/forms.json；
 * - 主进程在换歌、播放/暂停时把当前状态写进 files/card.json，并逐个 updateForm 刷新卡片；
 * - 新加的卡片由扩展读 card.json 直接显示当前歌曲（两个进程共用应用沙箱里的 files 目录）。
 * 封面通过 formImages 传文件描述符，卡片里用 memory://<key> 显示；key 带歌曲 id，换歌时卡片才会换图。
 */
import { formBindingData, formProvider } from '@kit.FormKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** 写进 card.json 的当前播放状态 */
export class CardState {
  title: string = '声临其境';
  artist: string = '点一首歌开始播放';
  playing: boolean = false;
  cover: string = '';        // 封面文件路径，空则卡片显示主题色渐变
  coverKey: string = '';     // 卡片里图片的 key（随歌曲变化）
  accent: string = '#F5C27A';
  deep: string = '#2A1E10';
}

/** 交给卡片的数据（字段名和卡片页面里的 @LocalStorageProp 对应） */
class CardData {
  title: string = '';
  artist: string = '';
  playing: boolean = false;
  img: string = '';
  accent: string = '';
  deep: string = '';
  formImages: Record<string, number> = {};
}

/** 卡片同步的静态工具集：卡片 id 记录、状态读写、卡片数据构造、刷新推送 */
export class CardSync {
  /** 读写记录的目录：files */
  static dir: string = '';

  /** 读取已添加的卡片 id 列表（forms.json），文件不存在或损坏返回空数组 */
  static readIds(): string[] {
    const f: string = `${CardSync.dir}/forms.json`;
    try {
      return fs.accessSync(f) ? JSON.parse(fs.readTextSync(f)) as string[] : [];
    } catch (e) {
      return [];
    }
  }

  /** 覆盖写卡片 id 列表 */
  static writeIds(ids: string[]): void {
    CardSync.writeText(`${CardSync.dir}/forms.json`, JSON.stringify(ids));
  }

  /** 记下新卡片：先去重再追加，避免同一卡片重复刷新 */
  static add(id: string): void {
    const ids: string[] = CardSync.readIds().filter((x: string): boolean => x !== id);
    ids.push(id);
    CardSync.writeIds(ids);
  }

  /** 卡片被删除时从记录里去掉 */
  static remove(id: string): void {
    CardSync.writeIds(CardSync.readIds().filter((x: string): boolean => x !== id));
  }

  /** 读取 card.json 里的播放状态；旧文件缺字段时用默认值补齐 */
  static readState(): CardState {
    const f: string = `${CardSync.dir}/card.json`;
    try {
      if (fs.accessSync(f)) {
        const o: CardState = JSON.parse(fs.readTextSync(f)) as CardState;
        const s: CardState = new CardState();
        s.title = o.title ?? s.title;
        s.artist = o.artist ?? s.artist;
        s.playing = o.playing ?? false;
        s.cover = o.cover ?? '';
        s.coverKey = o.coverKey ?? '';
        s.accent = o.accent ?? s.accent;
        s.deep = o.deep ?? s.deep;
        return s;
      }
    } catch (e) {
      hilog.warn(0, 'Card', 'read state fail');
    }
    return new CardState();
  }

  /** 把状态做成卡片数据；有封面就打开文件描述符，调用方用完要 close */
  static build(s: CardState, fds: number[]): Object {
    const d: CardData = new CardData();
    d.title = s.title;
    d.artist = s.artist;
    d.playing = s.playing;
    d.accent = s.accent;
    d.deep = s.deep;
    // 有封面才传图：打开文件拿到 fd，由 formImages 交给系统，卡片里用 memory://key 引用
    if (s.cover && fs.accessSync(s.cover)) {
      const f: fs.File = fs.openSync(s.cover, fs.OpenMode.READ_ONLY);
      fds.push(f.fd);
      // key 里带歌曲 id，换歌时 key 变化卡片才会重新取图
      d.formImages[s.coverKey] = f.fd;
      d.img = `memory://${s.coverKey}`;
    }
    return d;
  }

  /** 主进程调用：保存状态并刷新所有已添加的卡片 */
  static push(s: CardState): void {
    // 目录还没设置（应用刚启动）时不推送
    if (!CardSync.dir) {
      return;
    }
    // 先落盘：之后新加的卡片由扩展进程读这份文件显示当前歌曲
    CardSync.writeText(`${CardSync.dir}/card.json`, JSON.stringify(s));
    for (const id of CardSync.readIds()) {
      const fds: number[] = [];
      const data: formBindingData.FormBindingData = formBindingData.createFormBindingData(CardSync.build(s, fds));
      // 逐个更新已添加的卡片；fd 要等更新完成后才能关闭，所以放在 finally 里
      formProvider.updateForm(id, data)
        .catch((e: Error) => {
          hilog.warn(0, 'Card', 'update %{public}s fail %{public}s', id, e.message);
          // 卡片已被删掉（桌面上移除时扩展进程可能没来得及记录），从列表里去掉
          if (e.message.includes('not exist')) {
            CardSync.remove(id);
          }
        })
        .finally(() => fds.forEach((fd: number) => fs.closeSync(fd)));
    }
  }

  /** 写文本文件（创建/覆盖），失败只记日志不抛出 */
  private static writeText(path: string, txt: string): void {
    try {
      const f: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, txt);
      fs.closeSync(f);
    } catch (e) {
      hilog.warn(0, 'Card', 'write fail %{public}s', path);
    }
  }
}
