// 课程数据模型与界面常量

export interface Course {
  id: number;
  name: string;
  teacher: string;
  location: string;
  weekday: number;      // 1-7，周一为 1
  startSection: number; // 开始节次 1-11
  endSection: number;   // 结束节次
  startWeek: number;    // 起始周
  endWeek: number;      // 结束周
  color: number;        // 荧光笔颜色下标
}

export function newCourse(): Course {
  const c: Course = {
    id: 0, name: '', teacher: '', location: '', weekday: 1, startSection: 1, endSection: 2,
    startWeek: 1, endWeek: 16, color: 0
  };
  return c;
}

export function copyCourse(src: Course): Course {
  const c: Course = {
    id: src.id, name: src.name, teacher: src.teacher, location: src.location, weekday: src.weekday,
    startSection: src.startSection, endSection: src.endSection, startWeek: src.startWeek,
    endWeek: src.endWeek, color: src.color
  };
  return c;
}

// 每节课开始/结束时间（可在设置页查看）
export const SECTION_START: string[] =
  ['08:30', '09:25', '10:30', '11:25', '14:30', '15:25', '16:25', '17:20', '19:00', '19:55', '20:50'];
export const SECTION_END: string[] =
  ['09:15', '10:10', '11:15', '12:10', '15:15', '16:10', '17:10', '18:05', '19:45', '20:40', '21:35'];
export const SECTION_COUNT: number = 11;

export const WEEKDAY_NAMES: string[] = ['一', '二', '三', '四', '五', '六', '日'];

// 7 支荧光笔
export const HIGHLIGHTS: string[] = ['#FFE45C', '#7CE0B5', '#FF9EC4', '#8EC5FF', '#FFB86B', '#C9B3FF', '#7FE3E6'];

export class Palette {
  static readonly INK: string = '#22252B';
  static readonly INK2: string = '#4A4E57';
  static readonly MUTE: string = '#80848C';
  static readonly SOFT: string = '#E7E7E3';
  static readonly PAPER: string = '#FFFFFF';
  static readonly BAD: string = '#D93B30';
  static readonly YELLOW: string = '#FFE45C';
  static readonly PINK: string = '#FF9EC4';
}

export function sectionHours(c: Course): number {
  return c.endSection - c.startSection + 1;
}

export function shortName(name: string): string {
  return name.replace(/[（(].*[)）]/g, '');
}
