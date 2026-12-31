import { textToSpeech } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { NewsItem } from './DeepSeek';
import { Store } from './Store';

const TAG = 'SpeakNews';

/**
 * 朗读器：把一条新闻切成句子，一句一句交给系统 TTS 引擎。
 * 逐句朗读的好处：能知道读到哪一句（界面高亮）、暂停后从这一句接着读、可以上一句/下一句。
 * 一条读完后按设置自动读队列里的下一条（「全部收听」）。
 */
@ObservedV2
export class Speaker {
  @Trace queue: NewsItem[] = [];
  @Trace index: number = -1;          // 队列中正在读的新闻
  @Trace sentences: string[] = [];    // 当前新闻切好的句子，第 0 句是标题
  @Trace sIndex: number = 0;          // 正在读的句子
  @Trace playing: boolean = false;
  @Trace error: string = '';

  private engine?: textToSpeech.TextToSpeechEngine;
  private reqSeq: number = 0;
  private curReq: string = '';
  private static inst?: Speaker;

  static get(): Speaker {
    if (!Speaker.inst) {
      Speaker.inst = new Speaker();
    }
    return Speaker.inst;
  }

  get current(): NewsItem | undefined {
    return this.index >= 0 && this.index < this.queue.length ? this.queue[this.index] : undefined;
  }

  get progress(): number {
    return this.sentences.length === 0 ? 0 : this.sIndex / this.sentences.length;
  }

  isPlaying(id: string): boolean {
    const c = this.current;
    return this.playing && c !== undefined && c.id === id;
  }

  /** 从队列第 start 条开始读 */
  async play(queue: NewsItem[], start: number): Promise<void> {
    await this.ensureEngine();
    this.queue = queue;
    this.openItem(start);
    this.speakCurrent();
  }

  /** 播放/暂停切换：暂停就是停掉引擎、记住句子位置 */
  toggle(): void {
    if (!this.current) {
      return;
    }
    if (this.playing) {
      this.pause();
    } else {
      this.speakCurrent();
    }
  }

  pause(): void {
    this.playing = false;
    this.curReq = '';           // 让 onStop 回调认不出这次请求，不会自动跳句
    this.engine?.stop();
  }

  prevSentence(): void {
    this.jump(Math.max(0, this.sIndex - 1));
  }

  nextSentence(): void {
    if (this.sIndex + 1 < this.sentences.length) {
      this.jump(this.sIndex + 1);
    } else {
      this.nextItem();
    }
  }

  /** 从第 i 句开始读（详情页点某一句也走这里） */
  jump(i: number): void {
    this.pause();
    this.sIndex = i;
    this.speakCurrent();
  }

  /** 重读整条 */
  replay(): void {
    this.jump(0);
  }

  nextItem(): void {
    if (this.index + 1 < this.queue.length) {
      this.pause();
      this.openItem(this.index + 1);
      this.speakCurrent();
    } else {
      this.finish();
    }
  }

  /** 试听一句，用于设置页调语速 */
  async preview(text: string): Promise<void> {
    await this.ensureEngine();
    this.pause();
    this.queue = [];
    this.index = -1;
    this.sentences = [];
    this.speakRaw(text, 'preview');
  }

  private finish(): void {
    this.playing = false;
    this.sIndex = 0;
  }

  private openItem(i: number): void {
    this.index = i;
    const item = this.queue[i];
    this.sentences = [item.title + '。'].concat(Speaker.split(item.content));
    this.sIndex = 0;
  }

  private speakCurrent(): void {
    if (this.sIndex >= this.sentences.length) {
      return;
    }
    this.playing = true;
    this.error = '';
    this.speakRaw(this.sentences[this.sIndex], 'news');
  }

  private speakRaw(text: string, kind: string): void {
    if (!this.engine) {
      this.error = '朗读引擎未就绪';
      return;
    }
    const store = Store.get();
    this.reqSeq++;
    this.curReq = `${kind}${this.reqSeq}`;
    this.engine.speak(text, {
      requestId: this.curReq,
      extraParams: {
        'speed': store.speed,      // 语速 0.5～2
        'pitch': store.pitch,      // 音调 0.5～2
        'volume': 1.5,
        'queueMode': 0,            // 0：打断上一句，立即读这一句
        'audioType': 'pcm',
        'playType': 1              // 1：合成并播放
      }
    });
  }

  /** 句子读完：读下一句；整条读完：按设置读下一条 */
  private onSentenceDone(requestId: string): void {
    if (requestId !== this.curReq || !requestId.startsWith('news')) {
      return;
    }
    if (this.sIndex + 1 < this.sentences.length) {
      this.sIndex++;
      this.speakCurrent();
    } else if (Store.get().autoNext && this.index + 1 < this.queue.length) {
      this.openItem(this.index + 1);
      this.speakCurrent();
    } else {
      this.finish();
    }
  }

  private async ensureEngine(): Promise<void> {
    if (this.engine) {
      return;
    }
    try {
      this.engine = await textToSpeech.createEngine({
        language: 'zh-CN',
        person: 0,             // 0：聆小珊女声
        online: 1,
        extraParams: { 'style': 'interaction-broadcast', 'locate': 'CN', 'name': 'SpeakNews', 'isBackStage': true }
      });
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(0, TAG, 'createEngine failed %{public}d %{public}s', err.code, err.message);
      this.error = `朗读引擎创建失败（${err.code}）`;
      throw new Error(this.error);
    }
    this.engine.setListener({
      onStart: (): void => {
      },
      onComplete: (requestId: string, resp: textToSpeech.CompleteResponse): void => {
        // type 1 表示播放完成（0 是合成完成），播放完才算这句读完
        if (resp.type === 1) {
          this.onSentenceDone(requestId);
        }
      },
      onStop: (): void => {
      },
      onError: (requestId: string, code: number, msg: string): void => {
        hilog.error(0, TAG, 'tts error %{public}s %{public}d %{public}s', requestId, code, msg);
        if (requestId === this.curReq) {
          this.playing = false;
          this.error = `朗读出错（${code}）`;
        }
      }
    });
  }

  /** 按中文句末标点切句；太短的碎句并到前一句，避免一字一顿 */
  static split(text: string): string[] {
    const out: string[] = [];
    let buf = '';
    const ends = '。！？；!?\n';
    for (const ch of text) {
      if (ch !== '\n') {
        buf += ch;
      }
      if (ends.indexOf(ch) >= 0) {
        const s = buf.trim();
        if (s.length > 0) {
          if (s.length < 6 && out.length > 0) {
            out[out.length - 1] += s;
          } else {
            out.push(s);
          }
        }
        buf = '';
      }
    }
    if (buf.trim().length > 0) {
      out.push(buf.trim());
    }
    return out;
  }
}
