export interface AnalyzeResult {
  error: string;
  mime: string;
  sampleRate: number;
  channels: number;
  durationMs: number;
  samples: number;
  decodeMs: number;
  analyzeMs: number;
  bands: number;
  fps: number;
  /** frames × bands 的 0~255 频谱 */
  spectrum: ArrayBuffer;
  /** 节拍时间（秒） */
  beats: number[];
}

export const analyze: (fd: number, offset: number, length: number) => AnalyzeResult;
