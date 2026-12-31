package wb.common;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * 绘图操作（op）的校验与规范化，服务器和客户端共用。
 *
 * op 字段：
 *   kind   : pen | line | rect | oval | text | erase（像素橡皮擦，轨迹用 pts）
 *   color  : 0xRRGGBB 整数
 *   width  : 线宽 1..30（erase 为橡皮直径 1..120）
 *   x1,y1,x2,y2 : line/rect/oval 的两个端点；text 用 x1,y1 作左下角
 *   pts    : pen 的点序列 [x0,y0,x1,y1,...]
 *   text   : text 的内容
 *   cid    : 客户端生成的操作 id（用于确认回显）
 * 服务器追加：seq（全局序号）、author（作者昵称）；erase 另加 scope：
 *   all = 主持人擦的，擦掉它之前所有人的像素；own = 只擦掉作者自己之前画的像素。
 */
public final class Ops {
    private Ops() {}

    public static final Set<String> KINDS = Set.of("pen", "line", "rect", "oval", "text", "erase");
    public static final int MAX_ERASER = 120;
    public static final int MAX_COORD = 4000;
    public static final int MAX_POINTS = 4000; // pen 最多 2000 个点
    public static final int MAX_TEXT = 200;

    /** 校验并返回只含合法字段的新 op；不合法返回 null。 */
    public static Map<String, Object> sanitize(Map<String, Object> op) {
        if (op == null) return null;
        String kind = Proto.str(op, "kind");
        if (kind == null || !KINDS.contains(kind)) return null;
        Map<String, Object> r = new LinkedHashMap<>();
        r.put("kind", kind);
        r.put("color", clamp(Proto.num(op, "color", 0), 0, 0xFFFFFF));
        r.put("width", clamp(Proto.num(op, "width", 2), 1, "erase".equals(kind) ? MAX_ERASER : 30));
        String cid = Proto.str(op, "cid");
        if (cid != null && cid.length() <= 64) r.put("cid", cid);

        switch (kind) {
            case "pen":
            case "erase": {
                List<Object> pts = Proto.list(op, "pts");
                if (pts.size() < 2 || pts.size() > MAX_POINTS || pts.size() % 2 != 0) return null;
                List<Object> clean = new ArrayList<>(pts.size());
                for (Object p : pts) {
                    if (!(p instanceof Number)) return null;
                    clean.add(clamp(((Number) p).longValue(), -MAX_COORD, MAX_COORD));
                }
                r.put("pts", clean);
                break;
            }
            case "text": {
                String t = Proto.str(op, "text");
                if (t == null) return null;
                t = t.replaceAll("[\\p{Cntrl}]", " ").trim();
                if (t.isEmpty() || t.length() > MAX_TEXT) return null;
                r.put("text", t);
                if (!coord(op, r, "x1") || !coord(op, r, "y1")) return null;
                break;
            }
            default:
                for (String k : new String[]{"x1", "y1", "x2", "y2"}) {
                    if (!coord(op, r, k)) return null;
                }
        }
        return r;
    }

    private static boolean coord(Map<String, Object> src, Map<String, Object> dst, String k) {
        Object v = src.get(k);
        if (!(v instanceof Number)) return false;
        dst.put(k, clamp(((Number) v).longValue(), -MAX_COORD, MAX_COORD));
        return true;
    }

    private static long clamp(long v, long lo, long hi) {
        return Math.max(lo, Math.min(hi, v));
    }
}
