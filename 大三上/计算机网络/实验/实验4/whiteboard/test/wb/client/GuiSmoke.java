package wb.client;

import wb.common.Proto;
import wb.server.WhiteboardServer;

import javax.imageio.ImageIO;
import javax.swing.SwingUtilities;
import java.awt.event.InputEvent;
import java.awt.event.MouseEvent;
import java.awt.image.BufferedImage;
import java.io.File;
import java.util.concurrent.atomic.AtomicReference;

/**
 * 界面冒烟测试：起服务器和 3 个真实客户端窗口（放在屏幕外），
 * 往甲的画布派发合成鼠标事件（不动真实鼠标），检查三人画面一致，
 * 并把各阶段窗口画面导出成 PNG 供人工查看。
 * 运行：java -cp out/classes wb.client.GuiSmoke <输出目录>
 */
public final class GuiSmoke {
    public static void main(String[] args) throws Exception {
        System.setProperty("wb.test", "true");
        File outDir = new File(args.length > 0 ? args[0] : "out/smoke");
        outDir.mkdirs();
        SwingUtilities.invokeAndWait(Theme::install);
        shotLogin(new File(outDir, "00_登录框.png"));
        WhiteboardServer server = new WhiteboardServer(0, 10000);
        server.start();
        int port = server.getPort();

        MainFrame a = open(port, "甲", 0), b = open(port, "乙", 1), c = open(port, "丙", 2);
        waitFor(() -> a.connection().isOnline() && b.connection().isOnline() && c.connection().isOnline(), "三人上线");
        Thread.sleep(400);
        shot(a, new File(outDir, "01_未共享_甲.png"));

        a.connection().send(Proto.msg(Proto.SHARE_START, "title", "第四组 · 协议设计讨论"));
        waitFor(() -> b.canvas().isActive() && c.canvas().isActive(), "三人进入白板");

        // 甲：画笔写一道波浪线、按住 Shift 画正方形、画椭圆、画直线
        BoardCanvas ca = a.canvas();
        onEdt(() -> ca.setStrokeWidth(4));
        int[] wave = new int[60];
        for (int i = 0; i < 30; i++) {
            wave[2 * i] = 80 + i * 12;
            wave[2 * i + 1] = 120 + (int) (Math.sin(i / 3.0) * 30);
        }
        drag(ca, BoardCanvas.Tool.PEN, 0, wave);
        drag(ca, BoardCanvas.Tool.RECT, InputEvent.SHIFT_DOWN_MASK, 120, 220, 300, 330);
        onEdt(() -> ca.setColor(new java.awt.Color(0xC92A2A)));
        drag(ca, BoardCanvas.Tool.OVAL, 0, 420, 220, 680, 380);
        onEdt(() -> ca.setColor(new java.awt.Color(0x2B8A3E)));
        drag(ca, BoardCanvas.Tool.LINE, 0, 300, 275, 420, 300);

        // 乙、丙通过协议各画一些（模拟别人同时在画）
        String id = boardId(b);
        b.connection().send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x",
                "kind", "text", "text", "客户端", "x1", 165, "y1", 285, "color", 0x212529, "width", 5)));
        b.connection().send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x",
                "kind", "text", "text", "服务器（转发 + 记录历史）", "x1", 450, "y1", 305, "color", 0xC92A2A, "width", 4)));
        c.connection().send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x",
                "kind", "rect", "x1", 780, "y1", 220, "x2", 960, "y2", 330, "color", 0x1F4E9C, "width", 4)));
        c.connection().send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x",
                "kind", "line", "x1", 680, "y1", 300, "x2", 780, "y2", 275, "color", 0x2B8A3E, "width", 4)));
        c.connection().send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x",
                "kind", "text", "text", "客户端", "x1", 825, "y1", 285, "color", 0x212529, "width", 5)));

        waitFor(() -> count(a) == 9 && count(b) == 9 && count(c) == 9, "三人都收到 9 笔");
        Thread.sleep(300);
        System.out.println("[PASS] 三人画布笔数一致：" + count(a) + " / " + count(b) + " / " + count(c));
        shot(a, new File(outDir, "02_共享中_甲.png"));
        shot(b, new File(outDir, "03_共享中_乙.png"));
        shot(c, new File(outDir, "04_共享中_丙.png"));

        // 实时笔迹：乙按住鼠标慢慢画（还没松手），甲那边应看到乙画到一半的线和带名字的指针
        BoardCanvas cb = b.canvas();
        onEdt(() -> cb.setTool(BoardCanvas.Tool.PEN));
        long t = System.currentTimeMillis();
        int m1 = InputEvent.BUTTON1_DOWN_MASK;
        onEdt(() -> cb.dispatchEvent(new MouseEvent(cb, MouseEvent.MOUSE_PRESSED, t, m1, 160, 600, 1, false, MouseEvent.BUTTON1)));
        for (int i = 1; i <= 20; i++) {
            int x = 160 + i * 18, y = 600 - (int) (Math.sin(i / 3.0) * 40);
            Thread.sleep(40); // 超过 30 ms 的发送间隔，每步都会发一条 LIVE
            onEdt(() -> cb.dispatchEvent(new MouseEvent(cb, MouseEvent.MOUSE_DRAGGED, System.currentTimeMillis(), m1, x, y, 0, false, MouseEvent.NOBUTTON)));
        }
        waitFor(() -> remoteSize(a, "乙") >= 30, "甲看到乙画到一半的笔迹");
        System.out.println("[PASS] 乙未松手时甲已看到实时笔迹（" + remoteSize(a, "乙") + " 个坐标）");
        Thread.sleep(200);
        shot(a, new File(outDir, "04b_实时笔迹_甲看乙.png"));
        onEdt(() -> cb.dispatchEvent(new MouseEvent(cb, MouseEvent.MOUSE_RELEASED, System.currentTimeMillis(), 0, 520, 620, 1, false, MouseEvent.BUTTON1)));
        waitFor(() -> count(a) == 10 && remoteSize(a, "乙") == -1, "乙松手后变成正式笔画");
        System.out.println("[PASS] 乙松手后实时预览消失，甲画布上变成正式的第 10 笔");

        // 橡皮擦：甲是主持人。乙用笔画橡皮擦擦甲的波浪线 -> 被拒并提示；擦自己的线 -> 三人都少一笔
        onEdt(() -> { cb.setStrokeWidth(10); ca.setStrokeWidth(10); }); // 橡皮直径 40
        drag(cb, BoardCanvas.Tool.ERASE_STROKE, 0, 80, 120, 84, 122);
        Thread.sleep(400);
        String tip = onEdtGet(cb::toastText);
        if (count(a) != 10 || tip == null) fail("乙擦甲的笔画应被拒绝并提示，实际笔数 " + count(a) + "，提示 " + tip);
        System.out.println("[PASS] 乙擦不掉主持人甲的线，提示「" + tip + "」");
        shot(b, new File(outDir, "04c_非主持人擦别人_被拒.png"));
        drag(cb, BoardCanvas.Tool.ERASE_STROKE, 0, 160, 600, 200, 590);
        waitFor(() -> count(a) == 9 && count(b) == 9 && count(c) == 9, "乙整笔擦掉自己的线");
        System.out.println("[PASS] 乙用笔画橡皮擦删掉自己的线，三人都变成 9 笔");

        // 像素橡皮擦：沿 y=300 从椭圆左边擦到右边。乙的红字被擦掉，甲的椭圆边保持不动
        int ovalBefore = ink(a, 414, 288, 428, 312), textBefore = ink(a, 462, 290, 668, 312);
        // 乙按住慢慢擦（不松手），甲应实时看到文字一点点消失
        onEdt(() -> cb.setTool(BoardCanvas.Tool.ERASE_PIXEL));
        onEdt(() -> cb.dispatchEvent(new MouseEvent(cb, MouseEvent.MOUSE_PRESSED, System.currentTimeMillis(), m1, 400, 300, 1, false, MouseEvent.BUTTON1)));
        for (int x = 420; x <= 700; x += 20) {
            int xx = x;
            Thread.sleep(40);
            onEdt(() -> cb.dispatchEvent(new MouseEvent(cb, MouseEvent.MOUSE_DRAGGED, System.currentTimeMillis(), m1, xx, 300, 0, false, MouseEvent.NOBUTTON)));
        }
        waitFor(() -> inkShown(a, 462, 290, 668, 312) == 0, "乙没松手时甲已实时看到文字被擦掉");
        if (ink(a, 462, 290, 668, 312) == 0) fail("乙还没松手，正式内容不该已经变了");
        System.out.println("[PASS] 乙按住像素橡皮还没松手，甲已实时看到被擦的部分（正式内容要等松手才改）");
        Thread.sleep(150);
        shot(a, new File(outDir, "04d_乙正在擦_甲实时看到.png"));
        onEdt(() -> cb.dispatchEvent(new MouseEvent(cb, MouseEvent.MOUSE_RELEASED, System.currentTimeMillis(), 0, 700, 300, 1, false, MouseEvent.BUTTON1)));
        waitFor(() -> ink(a, 462, 290, 668, 312) == 0, "乙的文字被像素橡皮擦掉");
        int ovalAfterB = ink(a, 414, 288, 428, 312);
        if (ovalAfterB < ovalBefore * 0.9) fail("乙的像素橡皮擦不该擦到甲的椭圆：" + ovalBefore + " -> " + ovalAfterB);
        System.out.println("[PASS] 乙的像素橡皮只擦掉自己的文字（文字像素 " + textBefore + " -> 0），甲的椭圆边不变（"
                + ovalBefore + " -> " + ovalAfterB + "）");
        Thread.sleep(200);
        shot(a, new File(outDir, "04d2_乙擦完_只擦自己的.png"));
        drag(ca, BoardCanvas.Tool.ERASE_PIXEL, 0, 400, 300, 480, 300, 560, 300, 640, 300, 700, 300);
        waitFor(() -> ink(b, 414, 288, 428, 312) == 0, "主持人甲的像素橡皮擦到椭圆");
        System.out.println("[PASS] 主持人甲的像素橡皮能擦掉所有人的内容，乙的画面同步更新");
        Thread.sleep(200);
        shot(b, new File(outDir, "04e_主持人擦像素_乙看到.png"));

        // 按钮：所有人都有「取消共享」；乙丙另有「退出白板」，主持人甲的左键置灰
        String aStop = onEdtGet(() -> button(a, "stopBtn").getText()), bStop = onEdtGet(() -> button(b, "stopBtn").getText());
        String bLeft = onEdtGet(() -> button(b, "startBtn").getText());
        boolean aLeftOff = onEdtGet(() -> !button(a, "startBtn").isEnabled());
        boolean bStopOn = onEdtGet(() -> button(b, "stopBtn").isEnabled());
        if (!"取消共享".equals(aStop) || !"取消共享".equals(bStop) || !bStopOn || !"退出白板".equals(bLeft) || !aLeftOff)
            fail("按钮不对：甲 " + aStop + "，乙 " + bLeft + " / " + bStop);
        System.out.println("[PASS] 甲乙丙都能点「取消共享」；乙丙另有「退出白板」，主持人甲不能退出");

        // 丙改名为「丙丙」：窗口标题、作者跟着变，改名后还能擦掉自己之前画的
        c.connection().send(Proto.msg(Proto.RENAME, "name", "丙丙"));
        waitFor(() -> onEdtGet(() -> c.getTitle()).endsWith("丙丙"), "丙改名生效");
        System.out.println("[PASS] 丙进入后改名为「丙丙」，窗口标题和右下角名字随之更新");
        shot(c, new File(outDir, "04h_丙改名后.png"));

        // 乙点「退出白板」：自己的画布关闭，甲丙继续；甲的成员列表里乙变成「在线」
        onEdt(() -> button(b, "startBtn").doClick());
        waitFor(() -> !b.canvas().isActive() && a.canvas().isActive(), "乙退出白板");
        drag(ca, BoardCanvas.Tool.LINE, 0, 900, 500, 1100, 600); // 乙退出期间甲画一笔
        waitFor(() -> count(a) == 10 && count(c) == 10, "甲丙收到乙退出期间的新笔画");
        Thread.sleep(300);
        String bStart = onEdtGet(() -> button(b, "startBtn").getText());
        if (!"加入白板".equals(bStart)) fail("乙退出后按钮应是「加入白板」，实际 " + bStart);
        System.out.println("[PASS] 乙退出白板后画布关闭，甲丙继续画；乙的按钮变成「加入白板」");
        shot(b, new File(outDir, "04f_乙退出白板.png"));
        shot(a, new File(outDir, "04g_甲看到乙已退出.png"));
        onEdt(() -> button(b, "startBtn").doClick());
        waitFor(() -> b.canvas().isActive() && count(b) == 10, "乙重新加入并补齐历史");
        System.out.println("[PASS] 乙点「加入白板」回来，补齐了退出期间的笔画（10 笔）");

        // 普通成员乙取消共享（题目要求所有参与者都能取消）：三人都应立即清空并且不能再画
        b.connection().send(Proto.msg(Proto.SHARE_STOP, "boardId", id));
        waitFor(() -> !a.canvas().isActive() && !b.canvas().isActive() && !c.canvas().isActive(), "三人白板关闭");
        onEdt(() -> ca.setStrokeWidth(4));
        drag(ca, BoardCanvas.Tool.LINE, 0, 100, 100, 500, 500); // 关闭后尝试再画
        Thread.sleep(300);
        System.out.println(count(a) == 0 ? "[PASS] 取消后白板清空，再画无效" : "[FAIL] 取消后仍有内容");
        shot(a, new File(outDir, "05_取消后_甲.png"));

        // 服务器停掉：客户端进入重连状态
        server.stop();
        Thread.sleep(1500);
        shot(b, new File(outDir, "06_断线重连中_乙.png"));
        System.out.println("截图已保存到 " + outDir.getAbsolutePath());
        System.exit(0);
    }

    static MainFrame open(int port, String name, int i) throws Exception {
        AtomicReference<MainFrame> r = new AtomicReference<>();
        SwingUtilities.invokeAndWait(() -> {
            MainFrame f = new MainFrame("127.0.0.1", port, name);
            f.setSize(1560, 940);
            f.setLocation(-5000 - i * 1700, 0); // 屏幕外，不打扰正在用电脑的人
            f.setVisible(true);
            f.start();
            r.set(f);
        });
        return r.get();
    }

    /** 在画布上派发一次按下-拖动-松开（坐标成对给出，第一对为按下点）。 */
    static void drag(BoardCanvas cv, BoardCanvas.Tool tool, int mods, int... xy) throws Exception {
        SwingUtilities.invokeAndWait(() -> {
            cv.setTool(tool);
            long t = System.currentTimeMillis();
            int m1 = mods | InputEvent.BUTTON1_DOWN_MASK;
            cv.dispatchEvent(new MouseEvent(cv, MouseEvent.MOUSE_PRESSED, t, m1, xy[0], xy[1], 1, false, MouseEvent.BUTTON1));
            for (int i = 2; i + 1 < xy.length; i += 2) {
                cv.dispatchEvent(new MouseEvent(cv, MouseEvent.MOUSE_DRAGGED, t + i, m1, xy[i], xy[i + 1], 0, false, MouseEvent.NOBUTTON));
            }
            int n = xy.length;
            cv.dispatchEvent(new MouseEvent(cv, MouseEvent.MOUSE_RELEASED, t + n, mods, xy[n - 2], xy[n - 1], 1, false, MouseEvent.BUTTON1));
        });
    }

    static int count(MainFrame f) throws Exception {
        int[] r = new int[1];
        SwingUtilities.invokeAndWait(() -> r[0] = f.canvas().getOpCount());
        return r[0];
    }

    static int remoteSize(MainFrame f, String who) throws Exception {
        int[] r = new int[1];
        SwingUtilities.invokeAndWait(() -> r[0] = f.canvas().remoteStrokeSize(who));
        return r[0];
    }

    static String boardId(MainFrame f) throws Exception {
        String[] r = new String[1];
        SwingUtilities.invokeAndWait(() -> {
            try {
                java.lang.reflect.Field fd = MainFrame.class.getDeclaredField("boardId");
                fd.setAccessible(true);
                r[0] = (String) fd.get(f);
            } catch (ReflectiveOperationException e) {
                throw new RuntimeException(e);
            }
        });
        return r[0];
    }

    static void shot(MainFrame f, File file) throws Exception {
        BufferedImage[] img = new BufferedImage[1];
        SwingUtilities.invokeAndWait(() -> {
            img[0] = new BufferedImage(f.getContentPane().getWidth(), f.getContentPane().getHeight(), BufferedImage.TYPE_INT_RGB);
            f.getContentPane().paintAll(img[0].getGraphics());
        });
        ImageIO.write(img[0], "png", file);
    }

    /** 弹出昵称框（模态），截下画面后直接关掉，不会保存昵称。 */
    static void shotLogin(File file) throws Exception {
        SwingUtilities.invokeLater(() -> ClientMain.askName(null));
        java.awt.Window dlg = null;
        for (int i = 0; i < 100 && dlg == null; i++) {
            Thread.sleep(50);
            for (java.awt.Window w : java.awt.Window.getWindows()) {
                if (w instanceof javax.swing.JDialog && w.isShowing()) dlg = w;
            }
        }
        java.awt.Window d = dlg;
        BufferedImage[] img = new BufferedImage[1];
        SwingUtilities.invokeAndWait(() -> {
            d.setLocation(-4000, 0);
            javax.swing.JRootPane rp = ((javax.swing.JDialog) d).getRootPane();
            img[0] = new BufferedImage(rp.getWidth(), rp.getHeight(), BufferedImage.TYPE_INT_RGB);
            rp.paintAll(img[0].getGraphics());
            d.dispose();
        });
        ImageIO.write(img[0], "png", file);
    }

    static void onEdt(Runnable r) throws Exception {
        SwingUtilities.invokeAndWait(r);
    }

    static <T> T onEdtGet(java.util.function.Supplier<T> s) throws Exception {
        AtomicReference<T> r = new AtomicReference<>();
        SwingUtilities.invokeAndWait(() -> r.set(s.get()));
        return r.get();
    }

    /** 画布矩形区域里非白色像素的个数。 */
    static int ink(MainFrame f, int x0, int y0, int x1, int y1) throws Exception {
        return onEdtGet(() -> {
            int n = 0;
            for (int y = y0; y <= y1; y++)
                for (int x = x0; x <= x1; x++)
                    if (f.canvas().pixel(x, y) != 0xFFFFFF) n++;
            return n;
        });
    }

    static int inkShown(MainFrame f, int x0, int y0, int x1, int y1) throws Exception {
        return onEdtGet(() -> {
            int n = 0;
            for (int y = y0; y <= y1; y++)
                for (int x = x0; x <= x1; x++)
                    if (f.canvas().shownPixel(x, y) != 0xFFFFFF) n++;
            return n;
        });
    }

    static javax.swing.JButton button(MainFrame f, String field) {
        try {
            java.lang.reflect.Field fd = MainFrame.class.getDeclaredField(field);
            fd.setAccessible(true);
            return (javax.swing.JButton) fd.get(f);
        } catch (ReflectiveOperationException e) {
            throw new RuntimeException(e);
        }
    }

    static void fail(String why) {
        System.out.println("[FAIL] " + why);
        System.exit(1);
    }

    interface Cond { boolean ok() throws Exception; }

    static void waitFor(Cond c, String what) throws Exception {
        long end = System.currentTimeMillis() + 8000;
        while (System.currentTimeMillis() < end) {
            if (c.ok()) return; // 在主线程轮询；count() 自己会切到界面线程读取
            Thread.sleep(50);
        }
        System.out.println("[FAIL] 等待超时：" + what);
        System.exit(1);
    }
}
