/** 配色与字号：深墨底 + 主题色跟随当前歌曲封面 */
export class C {
  // 深墨色底，应用的基础背景色（窗口背景同值）
  static readonly INK: string = '#0B0A0F';
  // 卡片/分割线：白色低透明度叠加，在深色底上形成层次
  static readonly CARD: string = 'rgba(255,255,255,0.05)';
  static readonly CARD2: string = 'rgba(255,255,255,0.09)';
  static readonly LINE: string = 'rgba(255,255,255,0.07)';
  // 文字三级：主文字 -> 66% 次要 -> 42% 弱化，都是暖白色
  static readonly TEXT: string = '#F3ECE0';
  static readonly TEXT2: string = 'rgba(243,236,224,0.66)';
  static readonly TEXT3: string = 'rgba(243,236,224,0.42)';
  // 没有封面主题色时的默认强调色（暖金）
  static readonly DEFAULT_ACCENT: string = '#E3A35C';
}
