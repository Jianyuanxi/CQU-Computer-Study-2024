import { http } from '@kit.NetworkKit';

/** 一条新闻。字段名和让 DeepSeek 输出的 JSON 一一对应 */
export interface NewsItem {
  id: string;
  title: string;
  category: string;
  summary: string;
  content: string;
  source: string;
  url: string;
  time: string;
}

/** DeepSeek 原始返回里本程序用到的部分 */
interface UrlCitation {
  url: string;
  title: string;
}

interface Annotation {
  type: string;
  url_citation?: UrlCitation;
}

interface ChatMessage {
  content: string;
  annotations?: Annotation[];
}

interface ChatChoice {
  message: ChatMessage;
  finish_reason: string;
}

interface ChatResponse {
  choices?: ChatChoice[];
  error?: ErrorBody;
}

interface ErrorBody {
  message: string;
}

/** 请求体 */
interface ToolSpec {
  type: string;
}

interface Thinking {
  type: string;
}

interface ReqMessage {
  role: string;
  content: string;
}

interface ChatRequest {
  model: string;
  thinking: Thinking;
  tools?: ToolSpec[];
  max_tokens?: number;
  messages: ReqMessage[];
  stream: boolean;
}

/** 模型直接输出的字段，id 和 time 由本地补 */
interface RawNews {
  title?: string;
  category?: string;
  summary?: string;
  content?: string;
  source?: string;
  url?: string;
}

const API_URL = 'https://api.deepseek.com/chat/completions';
// 带联网工具的模型（2026-11-13 起 deepseek-flash 支持 deepseek_web_search / deepseek_read_url）
const MODEL = 'deepseek-flash';

const FORMAT_RULE = '只输出一个 JSON 数组，不要 Markdown 代码块，不要任何解释。数组每个元素字段：' +
  'title（标题，不超过 26 字），category（分类，只能从给定分类里选），summary（一句话摘要，40 字以内），' +
  'content（正文，300～450 字，口语化、适合朗读，分 3～5 句话以上，用中文全角标点，不出现网址和括号注释；' +
  '每条独立成篇，开头直接讲事件，不要用「接下来」「再来看」「来关注」这类串场词），' +
  'source（来源媒体名），url（来源原文链接）。';

export class DeepSeek {
  /**
   * 联网搜索当天热点，整理成可朗读的新闻稿。
   * @param key DeepSeek API Key
   * @param count 条数
   * @param cats 关注的分类
   */
  static async fetchHotNews(key: string, count: number, cats: string[]): Promise<NewsItem[]> {
    const today = DeepSeek.today();
    const prompt = `今天是 ${today}。请先联网搜索今天（最近 24 小时内）的真实热点新闻，` +
      `覆盖这些分类：${cats.join('、')}，共 ${count} 条，每条必须来自真实报道，不要编造。` +
      `然后整理成新闻播报稿。${FORMAT_RULE}`;
    const msg = await DeepSeek.chat(key, prompt, true);
    const items = DeepSeek.parseList(msg.content, cats);
    DeepSeek.fillUrlFromCitations(items, msg.annotations);
    return items;
  }

  /** 读取用户粘贴的新闻链接，整理成一条可朗读的新闻稿 */
  static async readLink(key: string, link: string, cats: string[]): Promise<NewsItem> {
    const prompt = `请读取这个网页：${link}\n把它整理成 1 条新闻播报稿，url 字段填这个链接。${FORMAT_RULE}`;
    const msg = await DeepSeek.chat(key, prompt, false);
    const items = DeepSeek.parseList(msg.content, cats);
    if (items.length === 0) {
      throw new Error('没能从这个链接读出新闻内容');
    }
    items[0].url = items[0].url || link;
    return items[0];
  }

  /** 用一次极短的请求检查 Key 是否可用，不带联网工具，不产生搜索费用 */
  static async ping(key: string): Promise<void> {
    const body: ChatRequest = {
      model: MODEL,
      thinking: { type: 'disabled' },
      max_tokens: 8,
      messages: [{ role: 'user', content: '回复 OK' }],
      stream: false
    };
    await DeepSeek.post(key, JSON.stringify(body), 20000);
  }

  private static async chat(key: string, prompt: string, search: boolean): Promise<ChatMessage> {
    const tool: ToolSpec = { type: search ? 'deepseek_web_search' : 'deepseek_read_url' };
    const body: ChatRequest = {
      model: MODEL,
      // 关闭深度思考：模型按需搜索并带引用作答，速度快、调用次数少
      thinking: { type: 'disabled' },
      tools: [tool],
      messages: [
        { role: 'system', content: '你是新闻编辑，负责把真实新闻改写成适合语音播报的稿件。' },
        { role: 'user', content: prompt }
      ],
      stream: false
    };
    const res = await DeepSeek.post(key, JSON.stringify(body), 180000);
    if (!res.choices || res.choices.length === 0) {
      throw new Error('DeepSeek 没有返回内容');
    }
    const choice = res.choices[0];
    if (choice.finish_reason === 'content_filter') {
      throw new Error('内容被审核拦截，换个分类再试');
    }
    return choice.message;
  }

  private static async post(key: string, body: string, timeoutMs: number): Promise<ChatResponse> {
    const req = http.createHttp();
    try {
      const resp = await req.request(API_URL, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json', 'Authorization': `Bearer ${key}` },
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: timeoutMs
      });
      const text = resp.result as string;
      let parsed: ChatResponse = {};
      try {
        parsed = JSON.parse(text) as ChatResponse;
      } catch (e) {
        parsed = {};
      }
      if (resp.responseCode === 401) {
        throw new Error('API Key 无效，请到设置里检查');
      }
      if (resp.responseCode === 402) {
        throw new Error('DeepSeek 账户余额不足');
      }
      if (resp.responseCode !== 200) {
        const detail = parsed.error ? parsed.error.message : text.substring(0, 120);
        throw new Error(`请求失败（${resp.responseCode}）：${detail}`);
      }
      return parsed;
    } finally {
      req.destroy();
    }
  }

  /** 从模型输出里截出 JSON 数组并校验字段，坏条目直接丢弃 */
  static parseList(text: string, cats: string[]): NewsItem[] {
    const start = text.indexOf('[');
    const end = text.lastIndexOf(']');
    if (start < 0 || end <= start) {
      throw new Error('返回格式不对，请重试');
    }
    const raws = JSON.parse(text.substring(start, end + 1)) as RawNews[];
    const now = new Date();
    const time = `${now.getMonth() + 1}月${now.getDate()}日 ${DeepSeek.pad(now.getHours())}:${DeepSeek.pad(now.getMinutes())}`;
    const out: NewsItem[] = [];
    raws.forEach((r: RawNews, i: number) => {
      if (!r.title || !r.content) {
        return;
      }
      out.push({
        id: `${now.getTime()}_${i}`,
        title: r.title,
        category: r.category && cats.indexOf(r.category) >= 0 ? r.category : (cats[0] ?? '社会'),
        summary: r.summary ?? r.content.substring(0, 40),
        content: r.content,
        source: r.source ?? '',
        url: r.url ?? '',
        time: time
      });
    });
    return out;
  }

  /** 模型没填 url 时，用联网引用里标题最接近的那条补上 */
  private static fillUrlFromCitations(items: NewsItem[], anns?: Annotation[]): void {
    if (!anns) {
      return;
    }
    const cites: UrlCitation[] = [];
    anns.forEach((a: Annotation) => {
      if (a.type === 'url_citation' && a.url_citation) {
        cites.push(a.url_citation);
      }
    });
    items.forEach((it: NewsItem, i: number) => {
      if (!it.url && cites.length > 0) {
        const hit = cites.find((c: UrlCitation) => c.title && it.title.indexOf(c.title.substring(0, 6)) >= 0);
        it.url = hit ? hit.url : cites[Math.min(i, cites.length - 1)].url;
      }
    });
  }

  static today(): string {
    const d = new Date();
    return `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`;
  }

  private static pad(n: number): string {
    return n < 10 ? `0${n}` : `${n}`;
  }
}
