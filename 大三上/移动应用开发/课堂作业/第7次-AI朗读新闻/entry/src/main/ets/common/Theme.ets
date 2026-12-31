/** 视觉规范：纸白底、墨色正文，只用一个点缀色「印章红」 */
export class Theme {
  static readonly PAPER: string = '#FBFAF7';
  static readonly INK: string = '#1D1B18';
  static readonly INK2: string = '#5D5850';
  static readonly INK3: string = '#8F897E';
  static readonly RULE: string = '#E8E4DC';
  static readonly FILL: string = '#F1EEE8';
  static readonly SEAL: string = '#C8371F';
  static readonly SEAL_SOFT: string = '#FBE9E4';
  static readonly HIGHLIGHT: string = '#FFF1C9';
  static readonly OK: string = '#2F7D4F';
}

/** 新闻分类：生成时可选，首页按它筛选 */
export const ALL_CATEGORIES: string[] = ['科技', '财经', '体育', '国际', '社会', '娱乐', '健康'];
