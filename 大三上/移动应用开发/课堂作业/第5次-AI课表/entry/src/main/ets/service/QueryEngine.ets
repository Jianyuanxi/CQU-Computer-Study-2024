// 自然语言查询：先用本地规则解析时间词直接查库，解析不了再交给大模型
import { Course, SECTION_START, WEEKDAY_NAMES, sectionHours, shortName } from '../model/Course';
import { AppSettings } from '../common/CourseStore';
import { chat, endpointA, makeTextMessages } from './LlmService';

export class TermClock {
  week: number = 1;    // 当前教学周
  weekday: number = 1; // 今天星期几 1-7
  minutes: number = 0; // 当前时刻（分钟）

  static now(termStart: string): TermClock {
    const t = new TermClock();
    const d = new Date();
    const p = termStart.split('-');
    const start = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
    const today = new Date(d.getFullYear(), d.getMonth(), d.getDate());
    const days = Math.floor((today.getTime() - start.getTime()) / 86400000);
    t.week = Math.floor(days / 7) + 1;
    t.weekday = (d.getDay() + 6) % 7 + 1;
    t.minutes = d.getHours() * 60 + d.getMinutes();
    return t;
  }
}

export function toMin(hhmm: string): number {
  const p = hhmm.split(':');
  return Number(p[0]) * 60 + Number(p[1]);
}

export function inWeek(c: Course, week: number): boolean {
  return week >= c.startWeek && week <= c.endWeek;
}

export function dateOf(termStart: string, week: number, weekday: number): Date {
  const p = termStart.split('-');
  return new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]) + (week - 1) * 7 + weekday - 1);
}

export function dayCourses(all: Course[], week: number, weekday: number): Course[] {
  return all.filter((c: Course) => c.weekday === weekday && inWeek(c, week))
    .sort((x: Course, y: Course) => x.startSection - y.startSection);
}

export class Answer {
  text: string = '';
  source: string = '本地解析';
  courses: Course[] = [];
}

function line(c: Course): string {
  return `${c.name}  ${c.startSection}-${c.endSection}节 ${SECTION_START[c.startSection - 1]}，${c.location}`;
}

export function localAnswer(q: string, all: Course[], clk: TermClock): Answer | null {
  const a = new Answer();
  let week = clk.week;
  let day = 0;
  let label = '';
  if (q.includes('下周')) {
    week += 1;
  }
  if (q.includes('今天') || q.includes('今日')) {
    day = clk.weekday; label = '今天';
  } else if (q.includes('明天')) {
    day = clk.weekday + 1; label = '明天';
  } else if (q.includes('后天')) {
    day = clk.weekday + 2; label = '后天';
  }
  if (day > 7) {
    day -= 7; week += 1;
  }
  const m = q.match(/(周|星期|礼拜)([一二三四五六日天1-7])/);
  if (m) {
    const ch = m[2] === '天' ? '日' : m[2];
    const idx = WEEKDAY_NAMES.indexOf(ch);
    day = idx >= 0 ? idx + 1 : Number(ch);
    label = (q.includes('下周') ? '下周' : '') + '周' + WEEKDAY_NAMES[day - 1];
  }
  const wm = q.match(/第\s*(\d+)\s*周/);
  if (wm) {
    week = Number(wm[1]);
    label = `第${week}周` + (day ? '周' + WEEKDAY_NAMES[day - 1] : '');
  }
  if (day > 0) {
    let list = dayCourses(all, week, day);
    let part = '';
    if (q.includes('上午')) {
      list = list.filter((c: Course) => c.startSection <= 4); part = '上午';
    } else if (q.includes('下午')) {
      list = list.filter((c: Course) => c.startSection >= 5 && c.startSection <= 8); part = '下午';
    } else if (q.includes('晚上')) {
      list = list.filter((c: Course) => c.startSection >= 9); part = '晚上';
    }
    a.courses = list;
    a.text = list.length === 0 ? `${label}${part}没有课。` :
      `${label}${part}有 ${list.length} 门课：\n` + list.map((c: Course) => line(c)).join('\n');
    return a;
  }
  if (q.includes('还剩') || q.includes('剩下') || q.includes('剩几')) {
    const now = clk.minutes;
    const list = all.filter((c: Course) => inWeek(c, clk.week) &&
      (c.weekday > clk.weekday || (c.weekday === clk.weekday && toMin(SECTION_START[c.startSection - 1]) > now)))
      .sort((x: Course, y: Course) => x.weekday - y.weekday || x.startSection - y.startSection);
    const n = list.reduce((s: number, c: Course) => s + sectionHours(c), 0);
    a.courses = list.slice(0, 1);
    a.text = list.length === 0 ? '本周的课已经全部上完了。' :
      `本周还剩 ${n} 节课，共 ${list.length} 次。下一次是周${WEEKDAY_NAMES[list[0].weekday - 1]}：\n${line(list[0])}`;
    return a;
  }
  // 问某门课在哪/什么时候
  for (const c of all) {
    const key = shortName(c.name);
    if (key.length >= 2 && q.includes(key)) {
      const same = all.filter((x: Course) => shortName(x.name) === key);
      a.courses = [c];
      a.text = `${c.name}，${c.teacher}老师，第 ${c.startWeek}-${c.endWeek} 周：\n` +
        same.map((x: Course) => `周${WEEKDAY_NAMES[x.weekday - 1]} ${x.startSection}-${x.endSection}节，${x.location}`).join('\n');
      return a;
    }
  }
  return null;
}

// 本地规则解析不了时，把课表和当前日期交给大模型回答
export async function llmAnswer(q: string, all: Course[], clk: TermClock, s: AppSettings): Promise<Answer> {
  const table = all.map((c: Course) =>
  `${c.name}|${c.teacher}|${c.location}|周${WEEKDAY_NAMES[c.weekday - 1]}|${c.startSection}-${c.endSection}节|第${c.startWeek}-${c.endWeek}周`)
    .join('\n');
  // 小模型自己数节次常出错，先把每天的节数算好一起给它
  const dayStat: string[] = [];
  for (let d = 1; d <= 7; d++) {
    let wk = 0;
    let term = 0;
    for (const c of all) {
      if (c.weekday !== d) {
        continue;
      }
      const n = c.endSection - c.startSection + 1;
      term += n * (c.endWeek - c.startWeek + 1);
      if (inWeek(c, clk.week)) {
        wk += n;
      }
    }
    dayStat.push(`周${WEEKDAY_NAMES[d - 1]}：本周${wk}节，整学期${term}节`);
  }
  const sys = `你是课表助手。每天节数（已算好，直接引用）：${dayStat.join('；')}。`;
  const sys2 = `今天是第${clk.week}周周${WEEKDAY_NAMES[clk.weekday - 1]}。节次开始时间：` +
    SECTION_START.map((t: string, i: number) => `${i + 1}节${t}`).join('，') +
    `。用户课表（课程|教师|教室|星期|节次|周次）：\n${table}\n只根据课表简洁回答，不要编造。`;
  const ep = endpointA(s);
  ep.model = 'glm-4-flash';
  const a = new Answer();
  a.text = await chat(ep, makeTextMessages(sys + sys2, q));
  a.source = '大模型 · glm-4-flash';
  return a;
}
