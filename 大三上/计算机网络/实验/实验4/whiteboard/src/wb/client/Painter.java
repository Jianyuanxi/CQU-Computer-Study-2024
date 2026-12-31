package wb.client;

import wb.common.Proto;

import java.awt.AlphaComposite;
import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Font;
import java.awt.Graphics2D;
import java.awt.Rectangle;
import java.awt.Shape;
import java.awt.font.FontRenderContext;
import java.awt.geom.Ellipse2D;
import java.awt.geom.Line2D;
import java.awt.geom.Path2D;
import java.awt.geom.Rectangle2D;
import java.util.List;
import java.util.Map;

/** 把一个绘图操作画到 Graphics2D 上。本地预览、回显、历史恢复都用它，保证人人画出来一样。 */
final class Painter {
    private Painter() {}

    private static final FontRenderContext FRC = new FontRenderContext(null, true, true);

    static boolean isErase(Map<String, Object> op) {
        return "erase".equals(op.get("kind"));
    }

    static void draw(Graphics2D g, Map<String, Object> op) {
        String kind = Proto.str(op, "kind");
        if (kind == null || "erase".equals(kind)) return; // 橡皮擦轨迹不直接画，见 erase()
        int w = (int) Proto.num(op, "width", 2);
        g.setColor(new Color((int) Proto.num(op, "color", 0)));
        g.setStroke(round(w));
        if ("text".equals(kind)) {
            g.setFont(font(op));
            g.drawString(Proto.str(op, "text"), (int) Proto.num(op, "x1", 0), (int) Proto.num(op, "y1", 0));
            return;
        }
        Shape s = geometry(op);
        if (s != null) g.draw(s);
    }

    /** 像素橡皮擦：把轨迹经过的像素清成透明（只用在 ARGB 图上）。 */
    static void erase(Graphics2D g, Map<String, Object> op) {
        Shape s = geometry(op);
        if (s == null) return;
        Graphics2D e = (Graphics2D) g.create();
        e.setComposite(AlphaComposite.Clear);
        e.setStroke(round((int) Proto.num(op, "width", 20)));
        e.draw(s);
        e.dispose();
    }

    /** 线条类操作的几何形状（未加线宽）；文字返回 null。 */
    static Shape geometry(Map<String, Object> op) {
        String kind = Proto.str(op, "kind");
        if (kind == null) return null;
        int x1 = (int) Proto.num(op, "x1", 0), y1 = (int) Proto.num(op, "y1", 0);
        int x2 = (int) Proto.num(op, "x2", 0), y2 = (int) Proto.num(op, "y2", 0);
        switch (kind) {
            case "pen":
            case "erase": {
                List<Object> p = Proto.list(op, "pts");
                if (p.size() < 2) return null;
                Path2D path = new Path2D.Float();
                path.moveTo(n(p, 0), n(p, 1));
                if (p.size() == 2) path.lineTo(n(p, 0), n(p, 1)); // 单点也要留下痕迹
                for (int i = 2; i + 1 < p.size(); i += 2) path.lineTo(n(p, i), n(p, i + 1));
                return path;
            }
            case "line": return new Line2D.Float(x1, y1, x2, y2);
            case "rect": return new Rectangle2D.Float(Math.min(x1, x2), Math.min(y1, y2), Math.abs(x2 - x1), Math.abs(y2 - y1));
            case "oval": return new Ellipse2D.Float(Math.min(x1, x2), Math.min(y1, y2), Math.abs(x2 - x1), Math.abs(y2 - y1));
            default: return null;
        }
    }

    /** 文字的外框（按基线位置算）。 */
    private static Rectangle2D textBox(Map<String, Object> op) {
        String t = Proto.str(op, "text");
        if (t == null) return null;
        Rectangle2D r = font(op).getStringBounds(t, FRC);
        r.setRect(r.getX() + Proto.num(op, "x1", 0), r.getY() + Proto.num(op, "y1", 0), r.getWidth(), r.getHeight());
        return r;
    }

    /** 画出来实际占的范围（含线宽），用于判断橡皮擦是否碰到。 */
    static Rectangle bounds(Map<String, Object> op) {
        if ("text".equals(op.get("kind"))) {
            Rectangle2D r = textBox(op);
            return r == null ? new Rectangle() : r.getBounds();
        }
        Shape s = geometry(op);
        if (s == null) return new Rectangle();
        Rectangle r = s.getBounds();
        int pad = (int) Proto.num(op, "width", 2) / 2 + 2;
        r.grow(pad, pad);
        return r;
    }

    /** 笔画橡皮擦：以 (x,y) 为圆心、半径 r 的橡皮是否碰到这一笔。 */
    static boolean hit(Map<String, Object> op, double x, double y, double r) {
        if ("text".equals(op.get("kind"))) {
            Rectangle2D b = textBox(op);
            return b != null && b.intersects(x - r, y - r, 2 * r, 2 * r);
        }
        Shape s = geometry(op);
        if (s == null) return false;
        float w = Proto.num(op, "width", 2) + 2 * (float) r;
        return round(w).createStrokedShape(s).contains(x, y);
    }

    private static BasicStroke round(float w) {
        return new BasicStroke(w, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND);
    }

    private static Font font(Map<String, Object> op) {
        return Theme.font(Font.PLAIN, 12 + (int) Proto.num(op, "width", 2) * 2);
    }

    private static float n(List<Object> p, int i) {
        return ((Number) p.get(i)).floatValue();
    }
}
