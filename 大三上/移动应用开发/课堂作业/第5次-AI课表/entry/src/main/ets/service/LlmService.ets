// 大模型服务：调用 OpenAI 兼容接口识别课表图片，并对两个模型的结果做交叉验证
import { http } from '@kit.NetworkKit';
import { Course, newCourse, HIGHLIGHTS } from '../model/Course';
import { AppSettings } from '../common/CourseStore';

const ZHIPU_URL: string = 'https://open.bigmodel.cn/api/paas/v4/chat/completions';
const MODELSCOPE_URL: string = 'https://api-inference.modelscope.cn/v1/chat/completions';

export const RECOGNIZE_PROMPT: string = '识别这张大学课表图片，只输出 JSON 数组，不要任何解释。每个元素字段：' +
  'name(课程名), teacher(教师), location(教室), weekday(1-7,周一为1), startSection(开始节), ' +
  'endSection(结束节), startWeek(起始周), endWeek(结束周)。同一门课在不同星期上课要拆成多条。';

interface ImageUrl {
  url: string;
}

interface ContentPart {
  type: string;
  text?: string;
  image_url?: ImageUrl;
}

interface ChatMessage {
  role: string;
  content: string | ContentPart[];
}

interface ChatBody {
  model: string;
  temperature: number;
  messages: ChatMessage[];
  enable_thinking?: boolean;
}

interface ChatChoiceMsg {
  content: string;
}

interface ChatChoice {
  message: ChatChoiceMsg;
}

interface ChatError {
  message: string;
}

interface ChatResp {
  choices?: ChatChoice[];
  error?: ChatError;
}

// 模型返回的原始字段可能是字符串也可能是数字
interface RawCourse {
  name?: string;
  teacher?: string;
  location?: string;
  weekday?: number | string;
  startSection?: number | string;
  endSection?: number | string;
  startWeek?: number | string;
  endWeek?: number | string;
}

export class ModelEndpoint {
  label: string = '';
  url: string = '';
  key: string = '';
  model: string = '';
  thinkingOff: boolean = false;
}

export function endpointA(s: AppSettings): ModelEndpoint {
  const e = new ModelEndpoint();
  e.label = '智谱 ' + s.modelA;
  e.url = ZHIPU_URL;
  e.key = s.keyA;
  e.model = s.modelA;
  return e;
}

export function endpointB(s: AppSettings): ModelEndpoint {
  const e = new ModelEndpoint();
  if (s.providerB === 'modelscope') {
    e.label = '魔搭 ' + s.modelB;
    e.url = MODELSCOPE_URL;
    e.key = s.keyB;
    e.model = s.modelB;
    e.thinkingOff = true;
  } else {
    e.label = '智谱 glm-4.1v-thinking-flash';
    e.url = ZHIPU_URL;
    e.key = s.keyA;
    e.model = 'glm-4.1v-thinking-flash';
  }
  return e;
}

// 发起一次对话请求，返回模型文本
export async function chat(ep: ModelEndpoint, messages: ChatMessage[]): Promise<string> {
  if (!ep.key) {
    throw new Error('未填写 API Key，请到设置页填写');
  }
  const body: ChatBody = { model: ep.model, temperature: 0.1, messages: messages };
  if (ep.thinkingOff) {
    body.enable_thinking = false;
  }
  const req = http.createHttp();
  try {
    const header: Record<string, string> = { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + ep.key };
    const resp = await req.request(ep.url, {
      method: http.RequestMethod.POST,
      header: header,
      extraData: JSON.stringify(body),
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 30000,
      readTimeout: 180000
    });
    const data = JSON.parse(resp.result as string) as ChatResp;
    if (resp.responseCode !== 200) {
      const msg = data.error ? data.error.message : ('HTTP ' + resp.responseCode);
      throw new Error(msg);
    }
    if (!data.choices || data.choices.length === 0) {
      throw new Error('模型没有返回内容');
    }
    return data.choices[0].message.content;
  } finally {
    req.destroy();
  }
}

function toNum(v: number | string | undefined, def: number): number {
  if (v === undefined) {
    return def;
  }
  const n = Number(v);
  return isNaN(n) ? def : Math.round(n);
}

// 从模型文本中取出 JSON 数组（去掉思考过程、代码块标记）
export function parseCourses(text: string): Course[] {
  let t = text;
  const thinkEnd = t.lastIndexOf('</think>');
  if (thinkEnd >= 0) {
    t = t.substring(thinkEnd + 8);
  }
  const s = t.indexOf('[');
  const e = t.lastIndexOf(']');
  if (s < 0 || e <= s) {
    throw new Error('返回内容里没有课程 JSON');
  }
  const raw = JSON.parse(t.substring(s, e + 1)) as RawCourse[];
  const list: Course[] = [];
  for (const r of raw) {
    const c = newCourse();
    c.name = (r.name ?? '').trim();
    c.teacher = (r.teacher ?? '').trim();
    c.location = (r.location ?? '').trim();
    c.weekday = toNum(r.weekday, 1);
    c.startSection = toNum(r.startSection, 1);
    c.endSection = toNum(r.endSection, c.startSection);
    c.startWeek = toNum(r.startWeek, 1);
    c.endWeek = toNum(r.endWeek, 16);
    if (c.name && c.weekday >= 1 && c.weekday <= 7 && c.endSection >= c.startSection) {
      list.push(c);
    }
  }
  return list;
}

export async function recognize(ep: ModelEndpoint, base64Png: string, mime: string): Promise<Course[]> {
  const parts: ContentPart[] = [
    { type: 'image_url', image_url: { url: 'data:' + mime + ';base64,' + base64Png } },
    { type: 'text', text: RECOGNIZE_PROMPT }
  ];
  const msg: ChatMessage = { role: 'user', content: parts };
  const text = await chat(ep, [msg]);
  return parseCourses(text);
}

// ---------- 交叉验证 ----------
export const ST_SAME: string = 'same';
export const ST_CONFLICT: string = 'conflict';
export const ST_ONLY_A: string = 'onlyA';
export const ST_ONLY_B: string = 'onlyB';

export class CompareItem {
  status: string = ST_SAME;
  a: Course | null = null;
  b: Course | null = null;
  diffs: string[] = [];
  choice: number = 0; // 0 取 A，1 取 B，2 丢弃
}

function norm(s: string): string {
  return s.replace(/[\s（）()·\-]/g, '').toUpperCase();
}

function overlap(x: Course, y: Course): boolean {
  return x.startSection <= y.endSection && y.startSection <= x.endSection;
}

function diffFields(a: Course, b: Course): string[] {
  const d: string[] = [];
  if (a.weekday !== b.weekday) {
    d.push('星期');
  }
  if (norm(a.name) !== norm(b.name)) {
    d.push('课程名');
  }
  if (a.startSection !== b.startSection || a.endSection !== b.endSection) {
    d.push('节次');
  }
  if (norm(a.location) !== norm(b.location)) {
    d.push('教室');
  }
  if (norm(a.teacher) !== norm(b.teacher)) {
    d.push('教师');
  }
  if (a.startWeek !== b.startWeek || a.endWeek !== b.endWeek) {
    d.push('周次');
  }
  return d;
}

/**
 * 交叉验证规则：
 * 1. 同一星期、节次有重叠的两条视为同一门课：字段全一致为“一致”，否则为“冲突”；
 * 2. 剩下的按“课程名+节次相同”再配一次（多半是星期识别错），记为“冲突”；
 * 3. 仍配不上的为“只有 A / 只有 B”，默认保留，由用户决定。
 */
export function crossValidate(listA: Course[], listB: Course[]): CompareItem[] {
  const usedB: boolean[] = listB.map(() => false);
  const items: CompareItem[] = [];
  const restA: Course[] = [];
  for (const a of listA) {
    let hit = -1;
    for (let j = 0; j < listB.length; j++) {
      if (!usedB[j] && listB[j].weekday === a.weekday && overlap(a, listB[j])) {
        hit = j;
        break;
      }
    }
    if (hit < 0) {
      restA.push(a);
      continue;
    }
    usedB[hit] = true;
    const it = new CompareItem();
    it.a = a;
    it.b = listB[hit];
    it.diffs = diffFields(a, listB[hit]);
    it.status = it.diffs.length === 0 ? ST_SAME : ST_CONFLICT;
    items.push(it);
  }
  for (const a of restA) {
    let hit = -1;
    for (let j = 0; j < listB.length; j++) {
      const b = listB[j];
      if (!usedB[j] && norm(b.name) === norm(a.name) && b.startSection === a.startSection && b.endSection === a.endSection) {
        hit = j;
        break;
      }
    }
    const it = new CompareItem();
    it.a = a;
    if (hit >= 0) {
      usedB[hit] = true;
      it.b = listB[hit];
      it.diffs = diffFields(a, listB[hit]);
      it.status = ST_CONFLICT;
    } else {
      it.status = ST_ONLY_A;
    }
    items.push(it);
  }
  for (let j = 0; j < listB.length; j++) {
    if (!usedB[j]) {
      const it = new CompareItem();
      it.b = listB[j];
      it.status = ST_ONLY_B;
      it.choice = 1;
      items.push(it);
    }
  }
  // 冲突排最前，便于用户先处理
  const rank = (s: string): number => s === ST_CONFLICT ? 0 : (s === ST_SAME ? 2 : 1);
  items.sort((x: CompareItem, y: CompareItem) => rank(x.status) - rank(y.status));
  return items;
}

// 按用户选择生成最终课程，并按课程名分配荧光笔颜色
export function finalize(items: CompareItem[]): Course[] {
  const out: Course[] = [];
  const colorOf: Map<string, number> = new Map<string, number>();
  for (const it of items) {
    let c: Course | null = null;
    if (it.choice === 0) {
      c = it.a ?? it.b;
    } else if (it.choice === 1) {
      c = it.b ?? it.a;
    }
    if (!c) {
      continue;
    }
    const key = norm(c.name);
    if (!colorOf.has(key)) {
      colorOf.set(key, colorOf.size % HIGHLIGHTS.length);
    }
    c.color = colorOf.get(key) as number;
    out.push(c);
  }
  return out;
}

export function makeTextMessages(system: string, user: string): ChatMessage[] {
  const m1: ChatMessage = { role: 'system', content: system };
  const m2: ChatMessage = { role: 'user', content: user };
  return [m1, m2];
}
