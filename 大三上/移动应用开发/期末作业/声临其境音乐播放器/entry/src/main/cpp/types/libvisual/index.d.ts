/** 八个频段 0~1，playing 为 false 时画面放慢 */
export const setBands: (bands: number[], playing: boolean) => void;
/** 一次节拍冲击，强度 0~1 */
export const beat: (strength: number) => void;
/** 主题色：[主色 rgb, 副色 rgb, 底色 rgb] 共 9 个 0~1 */
export const setPalette: (rgb9: number[]) => void;
/** 拖动转动场景（像素） */
export const drag: (dx: number, dy: number) => void;
/** 视觉：0 地形 1 星球 2 丝绸 3 封面粒子 */
export const setMode: (mode: number) => void;
/** 封面像素 96×96 RGBA（36864 字节），传空 ArrayBuffer 表示没有封面 */
export const setCover: (rgba: ArrayBuffer) => void;
/** 场景歌词蒙版：单通道 w×h 字节；cur = [u0,u1,v0,v1] 当前句在图中的范围；空 ArrayBuffer 表示隐藏 */
export const setLyric: (alpha: ArrayBuffer, w: number, h: number, cur: number[]) => void;
/** 当前句演唱进度 0~1 */
export const setLyricProgress: (p: number) => void;
/** 画面流动、自转速度倍率（按歌曲 BPM，1 = 100 BPM） */
export const setTempo: (speed: number) => void;
