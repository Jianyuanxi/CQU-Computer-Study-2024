package wb.client;

import wb.common.Proto;

import javax.swing.JOptionPane;
import javax.swing.JPanel;
import java.awt.AlphaComposite;
import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Dimension;
import java.awt.Font;
import java.awt.FontMetrics;
import java.awt.Graphics;
import java.awt.Graphics2D;
import java.awt.Rectangle;
import java.awt.RenderingHints;
import java.awt.event.MouseAdapter;
import java.awt.event.MouseEvent;
import java.awt.image.BufferedImage;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Consumer;
import java.util.function.Predicate;

/**
 * 白板画布。所有方法只在界面线程（EDT）里调用。
 *
 * 渲染：服务器确认过的操作按 seq 存在 ops 里，并画到离屏图 layer 上。新来的普通笔画直接叠加；
 * 像素橡皮擦或整笔删除时按 ops 整体重画一次（见 render）。paint 时只贴图 + 画"待确认"和拖动预览。
 * 本地画完一笔先作为"待确认"半透明显示并发给服务器，收到带同一 cid 的回显后转为正式内容。
 *
 * 权限（服务器同样会检查）：发起共享的人是主持人，可以擦任何人的；其他人只能擦自己画的。
 *   笔画橡皮擦：碰到哪笔删哪笔（REMOVE 消息，按 seq 整笔删）。
 *   像素橡皮擦：只擦掉经过的像素，本身是一个 erase 操作；scope=own 时只影响作者自己之前的笔画。
 */
final class BoardCanvas extends JPanel {
    static final int W = 1200, H = 760;

    enum Tool { PEN, LINE, RECT, OVAL, TEXT, ERASE_STROKE, ERASE_PIXEL }

    private final BufferedImage layer = new BufferedImage(W, H, BufferedImage.TYPE_INT_RGB);
    /** 重画时临时放单个被擦过的笔画。 */
    private final BufferedImage tmp = new BufferedImage(W, H, BufferedImage.TYPE_INT_ARGB);
    private final List<Map<String, Object>> ops = new ArrayList<>();      // 已确认，按 seq 递增
    private final List<Map<String, Object>> pending = new ArrayList<>();
    private Consumer<Map<String, Object>> onLocalOp = op -> {};
    private Consumer<List<Object>> onRemove = seqs -> {};

    private boolean active;           // 是否有共享白板
    private String placeholder = "当前没有共享白板";
    private String me = "", owner = "";

    private Tool tool = Tool.PEN;
    private Color color = new Color(0x1F4E9C);
    private int strokeWidth = 3;
    private int cidCounter;

    // 拖动中的临时状态
    private Map<String, Object> drag;
    private List<Object> dragPts;

    // 笔画橡皮擦拖动中
    private boolean strokeErasing, eraseDenied;
    private final Set<Long> removing = new HashSet<>();
    private int lastX, lastY;

    // 像素橡皮擦预览：pvRest = 擦不到的内容，pvMine = 擦得到的内容（边拖边清成透明）。
    // 松手后保留到服务器回显这一擦（pvCid）为止，避免画面闪回。
    private BufferedImage pvRest, pvMine;
    private String pvCid;
    private long pvSince;

    // 别人正在用像素橡皮擦：把他还没松手的轨迹当成临时 erase 操作，按历史重画到 remoteView 上显示
    private final BufferedImage remoteView = new BufferedImage(W, H, BufferedImage.TYPE_INT_RGB);
    private boolean remoteDirty = true;

    // 鼠标位置（画橡皮擦圆圈）与短提示
    private int mx, my;
    private boolean mouseIn;
    private String toast;
    private long toastUntil;

    // ---- 实时笔迹与指针 ----
    /** 拖动中每 30 ms、悬停时每 50 ms 最多发一条 LIVE。 */
    private static final int LIVE_DRAG_MS = 30, LIVE_HOVER_MS = 50;
    private Consumer<Map<String, Object>> onLive = m -> {};
    private long lastLiveAt;
    private int sentPts;              // 画笔已经通过 LIVE 发出去的坐标个数

    /** 其他人的指针位置和正在画的那一笔（未松手，只用于显示）。 */
    private static final class Remote {
        int x, y;
        boolean cursor;
        Map<String, Object> stroke;
        long seen;
    }
    private final Map<String, Remote> remotes = new LinkedHashMap<>();

    BoardCanvas() {
        setPreferredSize(new Dimension(W, H));
        setBackground(new Color(0xE9ECEF));
        clearLayer();
        MouseAdapter ma = new MouseAdapter() {
            @Override public void mousePressed(MouseEvent e) { track(e); press(e); }
            @Override public void mouseDragged(MouseEvent e) { track(e); dragTo(e); }
            @Override public void mouseReleased(MouseEvent e) { track(e); release(e); }
            @Override public void mouseMoved(MouseEvent e) {
                track(e);
                if (isEraser()) repaint();
                sendLive(e.getX(), e.getY(), false);
            }
            @Override public void mouseExited(MouseEvent e) {
                mouseIn = false;
                if (isEraser()) repaint();
                if (canDraw() && drag == null && !strokeErasing) onLive.accept(liveMsg("gone", true));
            }
        };
        addMouseListener(ma);
        addMouseMotionListener(ma);
        // 4 秒没消息的远端指针 / 笔迹自动消失（对方切走了窗口、掉线等）；
        // 像素橡皮擦的回显 3 秒还没到（被拒或断线）就放弃预览，按已确认内容显示。
        new javax.swing.Timer(1000, e -> {
            long now = System.currentTimeMillis();
            boolean dirty = remotes.values().removeIf(r -> now - r.seen > 4000);
            if (dirty) remoteDirty = true;
            if (pvCid != null && now - pvSince > 3000) {
                dropPreview();
                dirty = true;
            }
            if (toast != null && now > toastUntil) {
                toast = null;
                dirty = true;
            }
            if (dirty) repaint();
        }).start();
    }

    void setOnLocalOp(Consumer<Map<String, Object>> c) { onLocalOp = c; }
    void setOnLive(Consumer<Map<String, Object>> c) { onLive = c; }
    void setOnRemove(Consumer<List<Object>> c) { onRemove = c; }

    /** 自己是谁、这块白板的主持人是谁（决定能擦哪些）。 */
    void setRoles(String me, String owner) {
        this.me = me == null ? "" : me;
        this.owner = owner == null ? "" : owner;
    }

    private boolean isHost() { return !me.isEmpty() && me.equals(owner); }

    /** 这一笔我能不能擦。 */
    private boolean mayErase(Map<String, Object> op) {
        return !Painter.isErase(op) && (isHost() || me.equals(op.get("author")));
    }

    private boolean isEraser() { return tool == Tool.ERASE_STROKE || tool == Tool.ERASE_PIXEL; }

    /** 橡皮擦直径：跟随线宽滑条，线宽 × 4，至少 8 px。 */
    int eraserSize() { return Math.max(8, Math.min(wb.common.Ops.MAX_ERASER, strokeWidth * 4)); }

    /** 供冒烟测试：某人正在画的那一笔目前有几个坐标（没有返回 -1）。 */
    int remoteStrokeSize(String name) {
        Remote r = remotes.get(name);
        if (r == null || r.stroke == null) return -1;
        Object p = r.stroke.get("pts");
        return p instanceof List ? ((List<?>) p).size() : 0;
    }

    /** 供冒烟测试：当前显示的提示文字（没有为 null）。 */
    String toastText() { return toast; }

    /** 供冒烟测试：画布上某点的颜色（RGB）。 */
    int pixel(int x, int y) { return layer.getRGB(x, y) & 0xFFFFFF; }

    /** 供冒烟测试：屏幕上实际显示的颜色（含别人正在擦的实时效果）。 */
    int shownPixel(int x, int y) {
        if (active && anyRemoteErasing()) {
            if (remoteDirty) renderRemoteView();
            return remoteView.getRGB(x, y) & 0xFFFFFF;
        }
        return pixel(x, y);
    }

    /** 收到别人的 LIVE：更新他的指针，追加或替换他正在画的那一笔。 */
    void applyLive(Map<String, Object> m) {
        String from = Proto.str(m, "from");
        if (from == null || !active) return;
        if (Boolean.TRUE.equals(m.get("gone"))) {
            if (remotes.remove(from) != null) {
                remoteDirty = true;
                repaint();
            }
            return;
        }
        Remote r = remotes.computeIfAbsent(from, k -> new Remote());
        if (isErasing(r) || isErasingMsg(m)) remoteDirty = true;
        r.x = (int) Proto.num(m, "x", 0);
        r.y = (int) Proto.num(m, "y", 0);
        r.cursor = true;
        r.seen = System.currentTimeMillis();
        Map<String, Object> st = Proto.obj(m, "stroke");
        if (st == null) {
            r.stroke = null;                       // 没在画（松手了或放弃了）
        } else if (r.stroke == null || !String.valueOf(st.get("cid")).equals(String.valueOf(r.stroke.get("cid")))) {
            Map<String, Object> copy = new LinkedHashMap<>(st);
            if (st.get("pts") != null) copy.put("pts", new ArrayList<>(Proto.list(st, "pts")));
            r.stroke = copy;                       // 新的一笔
        } else if (st.get("pts") != null) {
            @SuppressWarnings("unchecked")
            List<Object> pts = (List<Object>) r.stroke.get("pts");
            List<Object> add = Proto.list(st, "pts"); // 画笔/橡皮：只发新增的点，接到后面
            int n = pts.size();
            // 发送方每段会重叠上一段的最后一个点，相同就跳过
            if (n >= 2 && add.size() >= 2 && num(add.get(0)) == num(pts.get(n - 2)) && num(add.get(1)) == num(pts.get(n - 1))) {
                add = add.subList(2, add.size());
            }
            if (n + add.size() <= wb.common.Ops.MAX_POINTS) pts.addAll(add);
        } else {
            r.stroke.putAll(st);                   // 直线/矩形/圆：整体替换端点
        }
        repaint();
    }

    private static boolean isErasing(Remote r) {
        return r != null && r.stroke != null && Painter.isErase(r.stroke);
    }

    private static boolean isErasingMsg(Map<String, Object> m) {
        Map<String, Object> st = Proto.obj(m, "stroke");
        return st != null && Painter.isErase(st);
    }

    private static long num(Object o) {
        return o instanceof Number ? ((Number) o).longValue() : Long.MIN_VALUE;
    }

    /** 有人改名：历史笔画的作者和他的指针一起改（画面不变，只影响谁能擦哪笔）。 */
    void renameAuthor(String from, String to) {
        for (Map<String, Object> op : ops) if (from.equals(op.get("author"))) op.put("author", to);
        Remote r = remotes.remove(from);
        if (r != null) remotes.put(to, r);
        remoteDirty = true;
        repaint();
    }

    /** 在线列表变化时，去掉已经离开的人的指针。 */
    void keepUsers(Set<String> names) {
        if (remotes.keySet().retainAll(names)) {
            remoteDirty = true;
            repaint();
        }
    }

    private Map<String, Object> liveMsg(Object... kv) {
        Map<String, Object> m = new LinkedHashMap<>();
        for (int i = 0; i + 1 < kv.length; i += 2) m.put((String) kv[i], kv[i + 1]);
        return m;
    }

    /** 发自己的指针位置；正在拖动时带上这一笔的当前状态（画笔只带新增的点）。 */
    private void sendLive(int x, int y, boolean force) {
        if (!canDraw()) return;
        long now = System.currentTimeMillis();
        if (!force && now - lastLiveAt < (drag != null ? LIVE_DRAG_MS : LIVE_HOVER_MS)) return;
        lastLiveAt = now;
        Map<String, Object> m = liveMsg("x", x, "y", y);
        if (drag != null) {
            Map<String, Object> st = new LinkedHashMap<>(drag);
            if (dragPts != null) {
                // 从上次发过的最后一个点开始发（重叠一个点，保证每条都至少有一个点）
                int from = Math.max(0, sentPts - 2);
                st.put("pts", new ArrayList<>(dragPts.subList(from, dragPts.size())));
                sentPts = dragPts.size();
            }
            m.put("stroke", st);
        }
        onLive.accept(m);
    }

    void setTool(Tool t) { tool = t; repaint(); }
    void setColor(Color c) { color = c; }
    Color getColor() { return color; }
    void setStrokeWidth(int w) { strokeWidth = w; }
    boolean isActive() { return active; }

    /** 正式笔画数（不含像素橡皮擦操作）。 */
    int getOpCount() {
        int n = 0;
        for (Map<String, Object> op : ops) if (!Painter.isErase(op)) n++;
        return n;
    }

    /** 打开（或重连后恢复）一块白板：清空后按序重画全部历史操作。 */
    void openBoard(List<Object> list) {
        resetState();
        active = true;
        placeholder = null;
        for (Object o : list) if (o instanceof Map) ops.add(castMap(o));
        rebuild();
        repaint();
    }

    /** 关闭白板：立即清空并禁止继续画。 */
    void closeBoard(String text) {
        resetState();
        active = false;
        placeholder = text;
        clearLayer();
        repaint();
    }

    private void resetState() {
        ops.clear();
        pending.clear();
        remotes.clear();
        removing.clear();
        drag = null;
        strokeErasing = false;
        pvRest = pvMine = null;
        pvCid = null;
    }

    /** 掉线时保留画面但禁止绘制，避免画了却发不出去。 */
    void setPlaceholder(String text) {
        placeholder = text;
        repaint();
    }

    /** 服务器广播来的操作（包括自己那一笔的回显）。 */
    void applyRemote(Map<String, Object> op, boolean repaintNow) {
        String cid = Proto.str(op, "cid");
        if (cid != null) {
            for (Iterator<Map<String, Object>> it = pending.iterator(); it.hasNext(); ) {
                if (cid.equals(it.next().get("cid"))) {
                    it.remove();
                    break;
                }
            }
            // 别人松手后的正式笔画到了：去掉他那一笔的实时预览
            Remote r = remotes.get(Proto.str(op, "author"));
            if (r != null && r.stroke != null && cid.equals(r.stroke.get("cid"))) r.stroke = null;
        }
        ops.add(op);
        remoteDirty = true;
        if (Painter.isErase(op)) {
            if (cid != null && cid.equals(pvCid)) dropPreview();
            rebuild();
        } else {
            Graphics2D g = layer.createGraphics();
            smooth(g);
            Painter.draw(g, op);
            g.dispose();
            if (pvMine != null) { // 预览期间别人新画的直接叠在上面，回显到了会整体重画
                Graphics2D p = pvMine.createGraphics();
                smooth(p);
                Painter.draw(p, op);
                p.dispose();
            }
        }
        if (repaintNow) repaint();
    }

    /** 服务器广播的整笔删除。 */
    void removeOps(List<Object> seqs) {
        Set<Long> set = new HashSet<>();
        for (Object o : seqs) if (o instanceof Number) set.add(((Number) o).longValue());
        if (!ops.removeIf(op -> set.contains(Proto.num(op, "seq", -1)))) return;
        rebuild();
        if (pvMine != null) { // 正在等像素擦的回显：按新内容重做预览
            Map<String, Object> waiting = null;
            for (Map<String, Object> p : pending) if (pvCid != null && pvCid.equals(p.get("cid"))) waiting = p;
            buildPreview();
            if (waiting != null) eraseOnPreview(waiting);
        }
        repaint();
    }

    // ---------------- 渲染 ----------------

    /** 按 ops 从头重画 layer。 */
    private void rebuild() {
        clearLayer();
        Graphics2D g = layer.createGraphics();
        render(g, ops, op -> true);
        g.dispose();
        remoteDirty = true;
    }

    /** 有人正在用像素橡皮擦（还没松手）。 */
    private boolean anyRemoteErasing() {
        for (Remote r : remotes.values()) if (isErasing(r)) return true;
        return false;
    }

    /** 历史 + 别人正在擦的轨迹（按他的身份定 scope），重画到 remoteView。 */
    private void renderRemoteView() {
        List<Map<String, Object>> list = new ArrayList<>(ops);
        for (Map.Entry<String, Remote> en : remotes.entrySet()) {
            if (!isErasing(en.getValue())) continue;
            Map<String, Object> v = new LinkedHashMap<>(en.getValue().stroke);
            v.put("author", en.getKey());
            v.put("scope", en.getKey().equals(owner) ? "all" : "own");
            list.add(v);
        }
        Graphics2D g = remoteView.createGraphics();
        g.setColor(Color.WHITE);
        g.fillRect(0, 0, W, H);
        render(g, list, op -> true);
        g.dispose();
        remoteDirty = false;
    }

    /**
     * 按顺序画出 include 选中的笔画。某笔之后若有能作用到它的像素橡皮擦
     * （scope=all，或 scope=own 且作者相同），先把它单独画到 tmp，清掉被擦的像素再贴上来。
     */
    private void render(Graphics2D g, List<Map<String, Object>> ops, Predicate<Map<String, Object>> include) {
        smooth(g);
        for (int i = 0; i < ops.size(); i++) {
            Map<String, Object> op = ops.get(i);
            if (Painter.isErase(op) || !include.test(op)) continue;
            Rectangle box = Painter.bounds(op).intersection(new Rectangle(0, 0, W, H));
            List<Map<String, Object>> erasers = new ArrayList<>();
            for (int j = i + 1; j < ops.size(); j++) {
                Map<String, Object> e = ops.get(j);
                if (Painter.isErase(e) && affects(e, op) && Painter.bounds(e).intersects(box)) erasers.add(e);
            }
            if (erasers.isEmpty()) {
                Painter.draw(g, op);
                continue;
            }
            if (box.isEmpty()) continue;
            Graphics2D t = tmp.createGraphics();
            t.setComposite(AlphaComposite.Clear);
            t.fillRect(box.x, box.y, box.width, box.height);
            t.setComposite(AlphaComposite.SrcOver);
            smooth(t);
            Painter.draw(t, op);
            for (Map<String, Object> e : erasers) Painter.erase(t, e);
            t.dispose();
            g.drawImage(tmp.getSubimage(box.x, box.y, box.width, box.height), box.x, box.y, null);
        }
    }

    private static boolean affects(Map<String, Object> eraser, Map<String, Object> op) {
        return "all".equals(eraser.get("scope")) || String.valueOf(eraser.get("author")).equals(String.valueOf(op.get("author")));
    }

    /** 像素橡皮擦开始：把画面拆成"擦不到的"和"擦得到的"两层。 */
    private void buildPreview() {
        pvRest = new BufferedImage(W, H, BufferedImage.TYPE_INT_RGB);
        Graphics2D g = pvRest.createGraphics();
        g.setColor(Color.WHITE);
        g.fillRect(0, 0, W, H);
        render(g, ops, op -> !mayErase(op));
        g.dispose();
        pvMine = new BufferedImage(W, H, BufferedImage.TYPE_INT_ARGB);
        g = pvMine.createGraphics();
        render(g, ops, this::mayErase);
        g.dispose();
    }

    private void eraseOnPreview(Map<String, Object> eraseOp) {
        Graphics2D g = pvMine.createGraphics();
        smooth(g);
        Painter.erase(g, eraseOp);
        g.dispose();
    }

    private void dropPreview() {
        pvRest = pvMine = null;
        pvCid = null;
    }

    // ---------------- 鼠标 ----------------

    private void track(MouseEvent e) {
        mx = e.getX();
        my = e.getY();
        mouseIn = true;
    }

    private boolean canDraw() {
        return active && placeholder == null;
    }

    private void press(MouseEvent e) {
        if (!canDraw()) return;
        if (tool == Tool.TEXT) {
            String t = JOptionPane.showInputDialog(this, "输入文字：", "添加文字", JOptionPane.PLAIN_MESSAGE);
            if (t != null && !t.isBlank() && canDraw()) {
                Map<String, Object> op = newOp("text");
                op.put("text", t.trim().length() > 200 ? t.trim().substring(0, 200) : t.trim());
                op.put("x1", e.getX());
                op.put("y1", e.getY());
                commit(op);
            }
            return;
        }
        if (tool == Tool.ERASE_STROKE) {
            strokeErasing = true;
            eraseDenied = false;
            removing.clear();
            lastX = e.getX();
            lastY = e.getY();
            strokeEraseAlong(lastX, lastY, lastX, lastY);
            sendLive(lastX, lastY, true);
            repaint();
            return;
        }
        drag = newOp(kindOf(tool));
        if (tool == Tool.PEN || tool == Tool.ERASE_PIXEL) {
            dragPts = new ArrayList<>();
            dragPts.add(e.getX());
            dragPts.add(e.getY());
            drag.put("pts", dragPts);
        } else {
            dragPts = null;
            drag.put("x1", e.getX());
            drag.put("y1", e.getY());
            drag.put("x2", e.getX());
            drag.put("y2", e.getY());
        }
        if (tool == Tool.ERASE_PIXEL) {
            if (pvCid == null) buildPreview(); // 上一擦还在等回显就接着用那份预览
            pvCid = null;
            eraseOnPreview(drag);
        }
        sentPts = 0;
        sendLive(e.getX(), e.getY(), true);
        repaint();
    }

    private void dragTo(MouseEvent e) {
        if (strokeErasing) {
            if (!canDraw()) {
                strokeErasing = false;
                return;
            }
            int x = clampX(e.getX()), y = clampY(e.getY());
            strokeEraseAlong(lastX, lastY, x, y);
            lastX = x;
            lastY = y;
            sendLive(x, y, false);
            repaint();
            return;
        }
        if (drag == null) return;
        if (!canDraw()) { // 拖到一半白板被取消
            drag = null;
            dropPreview();
            repaint();
            return;
        }
        int x = clampX(e.getX()), y = clampY(e.getY());
        if (dragPts != null) {
            if (dragPts.size() < 3998) {
                int n = dragPts.size();
                Object px = dragPts.get(n - 2), py = dragPts.get(n - 1);
                dragPts.add(x);
                dragPts.add(y);
                if (tool == Tool.ERASE_PIXEL && pvMine != null) {
                    Map<String, Object> seg = new LinkedHashMap<>(drag);
                    seg.put("pts", List.of(px, py, x, y));
                    eraseOnPreview(seg);
                }
            }
        } else {
            if ((tool == Tool.OVAL || tool == Tool.RECT) && e.isShiftDown()) {
                // 按住 Shift 画正圆 / 正方形
                int x1 = ((Number) drag.get("x1")).intValue(), y1 = ((Number) drag.get("y1")).intValue();
                int d = Math.max(Math.abs(x - x1), Math.abs(y - y1));
                x = x1 + (x >= x1 ? d : -d);
                y = y1 + (y >= y1 ? d : -d);
            }
            drag.put("x2", x);
            drag.put("y2", y);
        }
        sendLive(x, y, false);
        repaint();
    }

    private void release(MouseEvent e) {
        if (strokeErasing) {
            dragTo(e);
            strokeErasing = false;
            if (eraseDenied && removing.isEmpty()) showToast("只有主持人能擦掉别人画的内容");
            removing.clear();
            sendLive(clampX(e.getX()), clampY(e.getY()), true);
            return;
        }
        if (drag == null) return;
        dragTo(e);
        Map<String, Object> op = drag;
        drag = null;
        if (op != null && canDraw()) {
            if (Painter.isErase(op)) {
                pvCid = Proto.str(op, "cid");
                pvSince = System.currentTimeMillis();
            }
            commit(op);
        } else {
            dropPreview();
        }
        sendLive(clampX(e.getX()), clampY(e.getY()), true); // 不带笔画 = 这一笔结束，别人那边去掉预览
        repaint();
    }

    /** 笔画橡皮擦从 (x0,y0) 拖到 (x1,y1)：沿途碰到的、有权删的笔画发 REMOVE。 */
    private void strokeEraseAlong(int x0, int y0, int x1, int y1) {
        double r = eraserSize() / 2.0;
        int steps = Math.max(1, (int) Math.ceil(Math.hypot(x1 - x0, y1 - y0) / Math.max(2, r / 2)));
        List<Object> batch = new ArrayList<>();
        Rectangle area = new Rectangle(Math.min(x0, x1), Math.min(y0, y1), Math.abs(x1 - x0), Math.abs(y1 - y0));
        area.grow((int) r + 1, (int) r + 1);
        for (Map<String, Object> op : ops) {
            if (Painter.isErase(op)) continue;
            long seq = Proto.num(op, "seq", -1);
            if (removing.contains(seq) || !Painter.bounds(op).intersects(area)) continue;
            boolean hit = false;
            for (int i = 0; i <= steps && !hit; i++) {
                double t = (double) i / steps;
                hit = Painter.hit(op, x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, r);
            }
            if (!hit) continue;
            if (mayErase(op)) {
                removing.add(seq);
                batch.add(seq);
            } else {
                eraseDenied = true;
            }
        }
        if (!batch.isEmpty()) onRemove.accept(batch);
    }

    private void showToast(String text) {
        toast = text;
        toastUntil = System.currentTimeMillis() + 2500;
        repaint();
    }

    private void commit(Map<String, Object> op) {
        pending.add(op);
        onLocalOp.accept(op);
        repaint();
    }

    private Map<String, Object> newOp(String kind) {
        Map<String, Object> op = new LinkedHashMap<>();
        op.put("kind", kind);
        op.put("color", color.getRGB() & 0xFFFFFF);
        op.put("width", "erase".equals(kind) ? eraserSize() : strokeWidth);
        op.put("cid", Long.toString(System.nanoTime(), 36) + "-" + (++cidCounter));
        return op;
    }

    private static String kindOf(Tool t) {
        switch (t) {
            case LINE: return "line";
            case RECT: return "rect";
            case OVAL: return "oval";
            case ERASE_PIXEL: return "erase";
            default: return "pen";
        }
    }

    // ---------------- 绘制 ----------------

    @Override
    protected void paintComponent(Graphics g0) {
        super.paintComponent(g0);
        Graphics2D g = (Graphics2D) g0.create();
        smooth(g);
        if (pvMine != null) {
            g.drawImage(pvRest, 0, 0, null);
            g.drawImage(pvMine, 0, 0, null);
        } else if (active && anyRemoteErasing()) {
            if (remoteDirty) renderRemoteView();
            g.drawImage(remoteView, 0, 0, null);
        } else {
            g.drawImage(layer, 0, 0, null);
        }
        Graphics2D p = (Graphics2D) g.create();
        p.setComposite(AlphaComposite.getInstance(AlphaComposite.SRC_OVER, 0.55f));
        for (Map<String, Object> op : pending) Painter.draw(p, op);
        p.dispose();
        if (drag != null) Painter.draw(g, drag);
        paintRemotes(g);

        if (canDraw() && isEraser() && mouseIn) { // 橡皮擦范围圈
            int d = eraserSize();
            g.setStroke(new BasicStroke(1.5f));
            g.setColor(new Color(255, 255, 255, 200));
            g.drawOval(mx - d / 2 - 1, my - d / 2 - 1, d + 2, d + 2);
            g.setColor(tool == Tool.ERASE_STROKE ? Theme.DANGER : new Color(0x495057));
            g.drawOval(mx - d / 2, my - d / 2, d, d);
        }

        if (!active || placeholder != null) {
            g.setColor(new Color(255, 255, 255, active ? 150 : 255));
            g.fillRect(0, 0, W, H);
            String text = placeholder == null ? "当前没有共享白板" : placeholder;
            g.setFont(Theme.font(Font.BOLD, 22));
            FontMetrics fm = g.getFontMetrics();
            g.setColor(new Color(0x495057));
            g.drawString(text, (W - fm.stringWidth(text)) / 2, H / 2 - 10);
            boolean noBoard = text.startsWith("当前没有") || text.contains("取消了共享");
            if (!active && noBoard) {
                g.setFont(Theme.font(Font.PLAIN, 15));
                fm = g.getFontMetrics();
                String hint = "点击右侧「发起共享」开始，所有在线成员会同时进入这块白板";
                g.setColor(new Color(0x868E96));
                g.drawString(hint, (W - fm.stringWidth(hint)) / 2, H / 2 + 24);
            }
        }
        if (toast != null) {
            g.setFont(Theme.font(Font.BOLD, 14));
            FontMetrics fm = g.getFontMetrics();
            int tw = fm.stringWidth(toast) + 32, th = 34, tx = (W - tw) / 2, ty = 18;
            g.setColor(new Color(33, 37, 41, 220));
            g.fillRoundRect(tx, ty, tw, th, th, th);
            g.setColor(Color.WHITE);
            g.drawString(toast, tx + 16, ty + (th - fm.getHeight()) / 2 + fm.getAscent());
        }
        g.setColor(new Color(0xCED4DA));
        g.setStroke(new BasicStroke(1));
        g.drawRect(0, 0, W - 1, H - 1);
        g.dispose();
    }

    /** 别人正在画的笔画（略透明）+ 指针箭头和名字标签（颜色与他的头像一致）。 */
    private void paintRemotes(Graphics2D g) {
        if (!active || placeholder != null) return;
        Graphics2D p = (Graphics2D) g.create();
        p.setComposite(AlphaComposite.getInstance(AlphaComposite.SRC_OVER, 0.8f));
        for (Remote r : remotes.values()) if (r.stroke != null) Painter.draw(p, r.stroke);
        p.dispose();
        g.setFont(Theme.font(Font.BOLD, 12));
        FontMetrics fm = g.getFontMetrics();
        for (Map.Entry<String, Remote> en : remotes.entrySet()) {
            Remote r = en.getValue();
            if (!r.cursor) continue;
            Color c = Theme.avatarColor(en.getKey());
            boolean erasing = r.stroke != null && Painter.isErase(r.stroke);
            if (erasing) { // 别人在用像素橡皮擦：在他指针处画出橡皮范围
                int d = (int) Proto.num(r.stroke, "width", 20);
                g.setStroke(new BasicStroke(1.5f, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND, 1, new float[]{4, 3}, 0));
                g.setColor(c);
                g.drawOval(r.x - d / 2, r.y - d / 2, d, d);
            }
            java.awt.Polygon arrow = new java.awt.Polygon(
                    new int[]{r.x, r.x, r.x + 4, r.x + 7, r.x + 9, r.x + 6, r.x + 11},
                    new int[]{r.y, r.y + 15, r.y + 11, r.y + 18, r.y + 17, r.y + 10, r.y + 10}, 7);
            g.setColor(c);
            g.fillPolygon(arrow);
            g.setColor(Color.WHITE);
            g.setStroke(new BasicStroke(1.2f));
            g.drawPolygon(arrow);
            String name = en.getKey() + (erasing ? " 正在擦" : r.stroke != null ? " 正在画" : "");
            int tw = fm.stringWidth(name) + 14, th = 20, tx = r.x + 12, ty = r.y + 16;
            g.setColor(c);
            g.fillRoundRect(tx, ty, tw, th, th, th);
            g.setColor(Color.WHITE);
            g.drawString(name, tx + 7, ty + (th - fm.getHeight()) / 2 + fm.getAscent());
        }
    }

    private void clearLayer() {
        Graphics2D g = layer.createGraphics();
        g.setColor(Color.WHITE);
        g.fillRect(0, 0, W, H);
        g.dispose();
    }

    private static void smooth(Graphics2D g) {
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL, RenderingHints.VALUE_STROKE_PURE);
    }

    private static int clampX(int x) { return Math.max(0, Math.min(W - 1, x)); }
    private static int clampY(int y) { return Math.max(0, Math.min(H - 1, y)); }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> castMap(Object o) {
        return (Map<String, Object>) o;
    }
}
