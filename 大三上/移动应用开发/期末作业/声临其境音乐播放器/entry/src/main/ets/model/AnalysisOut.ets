/** 后台分析的结果（单独成文件：@Concurrent 函数只能使用 import 进来的类） */
export class AnalysisOut {
  // 分析是否成功；失败时原因在 error
  ok: boolean = false;
  error: string = '';
  // 解码得到的实际时长（毫秒）
  durMs: number = 0;
  // 检测到的每分钟节拍数，0 表示没检测出
  bpm: number = 0;
  // 整首歌 14 段能量指纹（0~1），列表里的小柱图和「节拍相近」推荐都用它
  finger: number[] = [];
  // 本次分析耗时（毫秒），仅用于日志和性能对比
  ms: number = 0;
}
