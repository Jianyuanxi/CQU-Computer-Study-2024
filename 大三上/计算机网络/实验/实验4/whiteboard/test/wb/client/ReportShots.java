package wb.client;

import wb.common.Proto;

import javax.swing.SwingUtilities;
import java.awt.event.InputEvent;
import java.awt.event.MouseEvent;
import java.io.File;
import java.util.concurrent.atomic.AtomicReference;

import static wb.client.GuiSmoke.*;

/**
 * 报告截图：4 个真实客户端窗口（屏幕外）连公网服务器，按验收项依次操作并导出截图。
 * 运行：java -cp out/classes;<测试类> wb.client.ReportShots <输出目录> [服务器地址]
 */
public final class ReportShots {
    static File dir;

    public static void main(String[] args) throws Exception {
        System.setProperty("wb.test", "true");
        dir = new File(args[0]);
        dir.mkdirs();
        String host = args.length > 1 ? args[1] : ClientMain.DEFAULT_HOST;
        SwingUtilities.invokeAndWait(Theme::install);
        shotLogin(new File(dir, "01_登录框.png"));

        MainFrame a = open(host, "甲", 0), b = open(host, "乙", 1), c = open(host, "丙", 2), d = open(host, "丁", 3);
        waitFor(() -> online(a) && online(b) && online(c) && online(d), "四人上线");
        Thread.sleep(800);
        if (a.canvas().isActive()) { // 上次没跑完留下的白板，先关掉
            a.connection().send(Proto.msg(Proto.SHARE_STOP, "boardId", boardId(a)));
            waitFor(() -> !a.canvas().isActive(), "清掉旧白板");
        }
        Thread.sleep(3500); // 等一次心跳，底部显示延迟
        snap(a, "02_四人在线_未共享_甲");
        snap(d, "02_四人在线_未共享_丁");

        // 甲发起共享，四人分别用不同工具画
        a.connection().send(Proto.msg(Proto.SHARE_START, "title", "第四组 · 网络拓扑讨论"));
        waitFor(() -> b.canvas().isActive() && c.canvas().isActive() && d.canvas().isActive(), "四人进入白板");
        Thread.sleep(300);
        snap(b, "03_发起共享后_乙自动进入");
        BoardCanvas ca = a.canvas(), cb = b.canvas(), cc = c.canvas(), cd = d.canvas();
        onEdt(() -> { for (BoardCanvas x : new BoardCanvas[]{ca, cb, cc, cd}) x.setStrokeWidth(4); });
        int[] wave = new int[60];
        for (int i = 0; i < 30; i++) {
            wave[2 * i] = 80 + i * 12;
            wave[2 * i + 1] = 110 + (int) (Math.sin(i / 3.0) * 28);
        }
        drag(ca, BoardCanvas.Tool.PEN, 0, wave);                                       // 甲：画笔
        String id = boardId(a);
        a.connection().send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x", "kind", "text",
                "text", "共享白板验收：四人同时作图", "x1", 470, "y1", 120, "color", 0x1F2937, "width", 6)));
        drag(cb, BoardCanvas.Tool.RECT, 0, 120, 260, 320, 380);                         // 乙：矩形
        drag(cc, BoardCanvas.Tool.OVAL, 0, 480, 250, 720, 400);                         // 丙：圆形
        drag(cd, BoardCanvas.Tool.RECT, 0, 880, 260, 1080, 380);                        // 丁：矩形
        drag(cd, BoardCanvas.Tool.LINE, 0, 320, 320, 480, 325);                         // 丁：直线
        drag(cb, BoardCanvas.Tool.LINE, 0, 720, 325, 880, 320);                         // 乙：直线
        b.connection().send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x", "kind", "text",
                "text", "客户端 乙", "x1", 170, "y1", 325, "color", 0x1F2937, "width", 5)));
        c.connection().send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x", "kind", "text",
                "text", "服务器", "x1", 565, "y1", 330, "color", 0x1F2937, "width", 6)));
        d.connection().send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x", "kind", "text",
                "text", "客户端 丁", "x1", 930, "y1", 325, "color", 0x1F2937, "width", 5)));
        waitFor(() -> same(a, b, c, d, 10), "四人都收到 10 笔");
        Thread.sleep(400);
        for (MainFrame f : new MainFrame[]{a, b, c, d}) snap(f, "04_四人画面一致_" + f.getTitle().replace("共享白板 - ", ""));
        System.out.println("[OK] 四人画面一致：" + count(a) + " 笔");

        // 实时笔迹：丙按住鼠标画到一半，甲看到线和「丙 正在画」
        onEdt(() -> cc.setTool(BoardCanvas.Tool.PEN));
        int m1 = InputEvent.BUTTON1_DOWN_MASK;
        press(cc, MouseEvent.MOUSE_PRESSED, m1, 200, 560);
        for (int i = 1; i <= 22; i++) {
            Thread.sleep(40);
            press(cc, MouseEvent.MOUSE_DRAGGED, m1, 200 + i * 20, 560 - (int) (Math.sin(i / 3.0) * 45));
        }
        waitFor(() -> remoteSize(a, "丙") >= 30, "甲看到丙画到一半");
        Thread.sleep(300);
        snap(a, "05_实时笔迹_甲看到丙正在画");
        press(cc, MouseEvent.MOUSE_RELEASED, 0, 640, 560);
        waitFor(() -> same(a, b, c, d, 11), "丙那笔变成正式笔画");

        // 已有白板时丁再发起：被拒，消息记录里有提示（弹框关掉）
        d.connection().send(Proto.msg(Proto.SHARE_START, "title", "丁的白板"));
        Thread.sleep(1200);
        closeDialogs();
        snap(d, "06_已有共享时再发起被拒_丁");

        // 橡皮擦：乙擦甲的波浪线被拒；乙像素擦自己的矩形，擦到一半甲实时看到
        onEdt(() -> cb.setStrokeWidth(8));
        drag(cb, BoardCanvas.Tool.ERASE_STROKE, 0, 80, 110, 86, 112);
        Thread.sleep(500);
        snap(b, "07_乙擦主持人的线_被拒");
        onEdt(() -> cb.setTool(BoardCanvas.Tool.ERASE_PIXEL));
        press(cb, MouseEvent.MOUSE_PRESSED, m1, 100, 320);
        for (int x = 110; x <= 340; x += 15) {
            Thread.sleep(40);
            press(cb, MouseEvent.MOUSE_DRAGGED, m1, x, 320);
        }
        Thread.sleep(600);
        snap(a, "08_乙正在像素擦_甲实时看到");
        press(cb, MouseEvent.MOUSE_RELEASED, 0, 340, 320);
        Thread.sleep(800);

        // 丁断网：丁的连接被切断且连不上服务器；其他人列表去掉丁，继续画；丁恢复后补齐
        int before = count(a);
        cut(d, true);
        waitFor(() -> !online(d), "丁掉线");
        Thread.sleep(1500);
        snap(a, "09_丁断网后_甲的列表只剩3人");
        drag(ca, BoardCanvas.Tool.OVAL, 0, 760, 500, 1000, 680);   // 丁不在时甲又画了一个圆
        waitFor(() -> count(b) == before + 1, "乙收到丁断网期间的新笔画");
        Thread.sleep(300);
        snap(d, "10_丁断网_正在重连");
        cut(d, false);
        waitFor(() -> online(d) && count(d) == count(a), "丁重连并补齐历史");
        Thread.sleep(3500);
        snap(d, "11_丁重连后_历史全部恢复");
        System.out.println("[OK] 丁重连后补齐：" + count(d) + " 笔");

        // 丙改名
        c.connection().send(Proto.msg(Proto.RENAME, "name", "丙同学"));
        waitFor(() -> onEdtGet(c::getTitle).endsWith("丙同学"), "丙改名");
        Thread.sleep(400);
        snap(c, "12_丙进入后改名");

        // 乙退出白板，再加入
        onEdt(() -> button(b, "startBtn").doClick());
        waitFor(() -> !b.canvas().isActive(), "乙退出");
        Thread.sleep(500);
        snap(b, "13_乙退出白板");
        onEdt(() -> button(b, "startBtn").doClick());
        waitFor(() -> b.canvas().isActive() && count(b) == count(a), "乙加入");
        Thread.sleep(300);

        // 普通成员丁取消共享：所有人立即清空，再画无效
        d.connection().send(Proto.msg(Proto.SHARE_STOP, "boardId", id));
        waitFor(() -> !a.canvas().isActive() && !b.canvas().isActive() && !c.canvas().isActive() && !d.canvas().isActive(), "四人白板关闭");
        drag(ca, BoardCanvas.Tool.LINE, 0, 100, 100, 500, 500);
        Thread.sleep(600);
        for (MainFrame f : new MainFrame[]{a, b, c, d}) snap(f, "14_丁取消共享后_" + f.getTitle().replace("共享白板 - ", ""));
        System.out.println(count(a) == 0 ? "[OK] 取消后清空且画不上" : "[FAIL] 取消后仍有内容");

        // 丁直接关掉程序（相当于结束进程）：其他人列表立刻去掉丁
        cut(d, true);
        Thread.sleep(1500);
        snap(a, "15_丁关闭程序后_列表剔除");
        for (MainFrame f : new MainFrame[]{a, b, c}) f.connection().close();
        System.out.println("截图已保存到 " + dir.getAbsolutePath());
        System.exit(0);
    }

    static MainFrame open(String host, String name, int i) throws Exception {
        AtomicReference<MainFrame> r = new AtomicReference<>();
        SwingUtilities.invokeAndWait(() -> {
            MainFrame f = new MainFrame(host, Proto.DEFAULT_PORT, name);
            f.setSize(1560, 940);
            f.setLocation(-5000 - i * 1700, 0);
            f.setVisible(true);
            f.start();
            r.set(f);
        });
        return r.get();
    }

    static boolean online(MainFrame f) { return f.connection().isOnline(); }

    static boolean same(MainFrame a, MainFrame b, MainFrame c, MainFrame d, int n) throws Exception {
        return count(a) == n && count(b) == n && count(c) == n && count(d) == n;
    }

    static void snap(MainFrame f, String name) throws Exception {
        shot(f, new File(dir, name + ".png"));
    }

    static void press(BoardCanvas cv, int id, int mods, int x, int y) throws Exception {
        onEdt(() -> cv.dispatchEvent(new MouseEvent(cv, id, System.currentTimeMillis(), mods, x, y,
                id == MouseEvent.MOUSE_DRAGGED ? 0 : 1, false,
                id == MouseEvent.MOUSE_DRAGGED ? MouseEvent.NOBUTTON : MouseEvent.BUTTON1)));
    }

    static void closeDialogs() throws Exception {
        onEdt(() -> {
            for (java.awt.Window w : java.awt.Window.getWindows())
                if (w instanceof javax.swing.JDialog && w.isShowing()) w.dispose();
        });
    }

    /** 模拟断网：把服务器地址换成连不上的本机地址并切断当前连接；恢复时换回原地址。 */
    static String realHost;

    static void cut(MainFrame f, boolean down) throws Exception {
        Connection cn = f.connection();
        java.lang.reflect.Field h = Connection.class.getDeclaredField("host");
        h.setAccessible(true);
        if (down) {
            if (realHost == null) realHost = (String) h.get(cn);
            h.set(cn, "127.0.0.1");
            java.lang.reflect.Method drop = Connection.class.getDeclaredMethod("dropSocket");
            drop.setAccessible(true);
            drop.invoke(cn);
        } else {
            h.set(cn, realHost);
        }
    }
}
