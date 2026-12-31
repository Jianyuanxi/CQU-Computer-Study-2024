package wb.test;

import wb.common.Proto;
import wb.server.WhiteboardServer;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.net.Socket;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.function.Predicate;

/**
 * 协议级自动测试：在本进程里起服务器，用裸 Socket 模拟多个客户端，
 * 逐条验证实验要求（转发同步、取消后不能再画、断线剔除、重连恢复、状态一致）。
 * 运行：java -cp out/classes wb.test.ProtocolTest
 */
public final class ProtocolTest {
    static final int TIMEOUT = 2000; // 测试里把心跳超时调短到 2 秒
    static int pass, fail;

    public static void main(String[] args) throws Exception {
        WhiteboardServer server = new WhiteboardServer(0, TIMEOUT);
        server.start();
        int port = server.getPort();

        TC a = TC.login(port, "甲", null);
        TC b = TC.login(port, "乙", null);
        TC c = TC.login(port, "丙", null);
        check("1 三人登录后每人收到的在线列表都是 3 人",
                a.await(Proto.USERS, x -> usersOf(x) == 3) != null
                        && b.await(Proto.USERS, x -> usersOf(x) == 3) != null
                        && c.await(Proto.USERS, x -> usersOf(x) == 3) != null);

        TC dup = TC.connect(port);
        dup.send(Proto.msg(Proto.HELLO, "name", "甲"));
        Map<String, Object> e = dup.await(Proto.ERROR, x -> true);
        check("2 昵称被占用时拒绝登录", e != null && Proto.E_NAME_TAKEN.equals(e.get("code")));
        dup.close();

        a.send(Proto.msg(Proto.SHARE_START, "title", "测试白板"));
        String id = boardIdOf(a.await(Proto.BOARD_STARTED, x -> true));
        check("3 发起共享后三人收到同一块白板",
                id != null && id.equals(boardIdOf(b.await(Proto.BOARD_STARTED, x -> true)))
                        && id.equals(boardIdOf(c.await(Proto.BOARD_STARTED, x -> true))));

        b.send(Proto.msg(Proto.SHARE_START, "title", "第二块"));
        Map<String, Object> e2 = b.await(Proto.ERROR, x -> true);
        check("4 已有共享时再发起被拒绝", e2 != null && Proto.E_BOARD_EXISTS.equals(e2.get("code")));

        // 5 甲乙并发各画 100 笔
        CountDownLatch go = new CountDownLatch(1);
        Thread ta = drawer(a, id, 100, go), tb = drawer(b, id, 100, go);
        go.countDown();
        ta.join();
        tb.join();
        boolean all = a.waitCount(Proto.OP, 200) && b.waitCount(Proto.OP, 200) && c.waitCount(Proto.OP, 200);
        List<Long> sa = seqs(a), sb = seqs(b), sc = seqs(c);
        boolean consecutive = sa.size() == 200;
        for (int i = 0; i < sa.size() && consecutive; i++) consecutive = sa.get(i) == i + 1;
        check("5 两人并发画 200 笔，三人收到的顺序完全相同且序号连续",
                all && consecutive && sa.equals(sb) && sa.equals(sc));

        a.send(Proto.msg(Proto.DRAW, "boardId", id, "op", Proto.msg("x", "kind", "star")));
        Map<String, Object> e3 = a.await(Proto.ERROR, x -> Proto.E_BAD_REQUEST.equals(x.get("code")));
        check("6 非法绘图数据被拒绝", e3 != null);

        // 7 丙直接断开（模拟进程被杀），其间甲再画 5 笔，丙用旧令牌重连后历史完整
        String tokenC = c.token;
        int m7 = a.mark();
        c.close();
        Map<String, Object> u7 = a.await(Proto.USERS, x -> usersOf(x) == 2, 3000, m7);
        for (int i = 0; i < 5; i++) a.send(draw(id, i));
        a.waitCount(Proto.OP, 205);
        TC c2 = TC.login(port, "丙", tokenC);
        Map<String, Object> wb = Proto.obj(c2.welcome, "board");
        check("7a 进程被杀后其他人立即看到他下线", u7 != null);
        check("7b 断线重连后白板历史全部恢复（205 笔）",
                wb != null && id.equals(wb.get("id")) && Proto.list(wb, "ops").size() == 205);

        // 8 静默客户端：TCP 连接还在但不再发心跳（模拟拔网线），超时后被剔除
        int m8 = a.mark();
        TC silent = TC.login(port, "丁", null);
        a.await(Proto.USERS, x -> usersOf(x) == 4, 3000, m8);
        int m8b = a.mark();
        silent.stopPing();
        long t0 = System.currentTimeMillis();
        Map<String, Object> u8 = a.await(Proto.USERS, x -> usersOf(x) == 3, TIMEOUT + 3000, m8b);
        long dt = System.currentTimeMillis() - t0;
        check("8 断网（不再发心跳）的用户在超时后被自动剔除（用时 " + dt + " ms，超时设定 "
                + TIMEOUT + " ms）", u8 != null && dt >= TIMEOUT - 600);
        silent.close();

        // 9 半开连接：旧连接还在时用同一令牌登录，旧连接被顶掉，列表里不重复
        int m9 = a.mark();
        TC b2 = TC.login(port, "乙", b.token);
        Map<String, Object> u9 = a.await(Proto.USERS, x -> usersOf(x) == 3 && countName(x, "乙") == 1, 3000, m9);
        check("9 同一用户重连时顶掉旧连接，列表不重复", u9 != null && b.waitClosed(3000));

        // 10 取消共享与并发绘图竞争：取消之后任何人都收不到这块白板的新笔画
        Thread tr = drawer(b2, id, 2000, new CountDownLatch(0)); // 足够多，保证取消时还有笔画在路上
        Thread.sleep(5);
        a.send(Proto.msg(Proto.SHARE_STOP, "boardId", id)); // 甲是这块白板的主持人
        tr.join();
        a.await(Proto.BOARD_STOPPED, x -> true);
        Thread.sleep(500);
        check("10 取消共享后三人都收到关闭通知，且之后没有任何该白板的笔画",
                noOpAfterStop(a, id) && noOpAfterStop(b2, id) && noOpAfterStop(c2, id)
                        && b2.find(Proto.ERROR, x -> Proto.E_NO_BOARD.equals(x.get("code"))) != null);

        a.send(draw(id, 1));
        Map<String, Object> e11 = a.await(Proto.ERROR, x -> Proto.E_NO_BOARD.equals(x.get("code")));
        check("11 取消后用旧白板 id 绘图被拒绝", e11 != null);

        // 12 不合法帧不影响服务器
        TC bad = TC.connect(port);
        bad.out.writeInt(-5);
        bad.out.flush();
        boolean closed = bad.waitClosed(3000);
        a.send(Proto.msg(Proto.SHARE_START, "title", "再开一块"));
        check("12 收到非法帧只断开该连接，服务器继续正常工作",
                closed && a.await(Proto.BOARD_STARTED, x -> !id.equals(boardIdOf(x))) != null);

        // 13 实时笔迹：转发给其他人（带 from），不回给自己，不进历史；取消共享后不再转发
        String id2 = boardIdOf(a.last(Proto.BOARD_STARTED));
        int ma = a.mark(), mb = b2.mark(), mc = c2.mark();
        b2.send(Proto.msg(Proto.LIVE, "boardId", id2, "x", 20, "y", 20, "stroke",
                Proto.msg("x", "kind", "pen", "cid", "L1", "color", 0xFF0000, "width", 3, "pts", List.of(10, 10, 20, 20))));
        Map<String, Object> la = a.await(Proto.LIVE, x -> true, 3000, ma);
        Map<String, Object> lc = c2.await(Proto.LIVE, x -> true, 3000, mc);
        Thread.sleep(300);
        boolean liveOk = la != null && lc != null && "乙".equals(la.get("from"))
                && Proto.list(Proto.obj(la, "stroke"), "pts").size() == 4
                && b2.await(Proto.LIVE, x -> true, 10, mb) == null;
        TC e5 = TC.login(port, "戊", null);
        boolean notStored = Proto.list(Proto.obj(e5.welcome, "board"), "ops").isEmpty();
        a.send(Proto.msg(Proto.SHARE_STOP, "boardId", id2));
        b2.await(Proto.BOARD_STOPPED, x -> id2.equals(x.get("boardId")));
        int ma2 = a.mark();
        b2.send(Proto.msg(Proto.LIVE, "boardId", id2, "x", 30, "y", 30));
        Thread.sleep(300);
        check("13 实时笔迹转发给其他人、不回给自己、不进历史，取消共享后不再转发",
                liveOk && notStored && a.await(Proto.LIVE, x -> true, 10, ma2) == null);

        // 14 橡皮擦权限：乙发起（主持人）。甲只能删自己的，删乙的被拒；乙能删甲的
        int m14 = a.mark();
        b2.send(Proto.msg(Proto.SHARE_START, "title", "橡皮擦测试"));
        String id3 = boardIdOf(a.await(Proto.BOARD_STARTED, x -> true, 3000, m14));
        a.send(draw(id3, 1));
        long seqA = Proto.num(Proto.obj(a.await(Proto.OP, x -> id3.equals(x.get("boardId")), 3000, m14), "op"), "seq", -1);
        int m14b = a.mark();
        b2.send(draw(id3, 2));
        long seqB = Proto.num(Proto.obj(a.await(Proto.OP, x -> id3.equals(x.get("boardId")), 3000, m14b), "op"), "seq", -1);
        int ma3 = a.mark(), mc3 = c2.mark();
        a.send(Proto.msg(Proto.REMOVE, "boardId", id3, "seqs", List.of(seqB)));
        Map<String, Object> forb = a.await(Proto.ERROR, x -> Proto.E_FORBIDDEN.equals(x.get("code")), 3000, ma3);
        boolean notRemoved = c2.await(Proto.REMOVED, x -> true, 300, mc3) == null;
        a.send(Proto.msg(Proto.REMOVE, "boardId", id3, "seqs", List.of(seqA)));
        Map<String, Object> rmOwn = c2.await(Proto.REMOVED, x -> Proto.list(x, "seqs").contains(seqA), 3000, mc3);
        int mc4 = c2.mark();
        a.send(draw(id3, 3));
        long seqA2 = Proto.num(Proto.obj(c2.await(Proto.OP, x -> true, 3000, mc4), "op"), "seq", -1);
        b2.send(Proto.msg(Proto.REMOVE, "boardId", id3, "seqs", List.of(seqA2)));
        Map<String, Object> rmHost = c2.await(Proto.REMOVED, x -> Proto.list(x, "seqs").contains(seqA2), 3000, mc4);
        check("14 笔画橡皮擦：普通成员删别人的被拒（FORBIDDEN）、能删自己的，主持人能删别人的",
                forb != null && notRemoved && rmOwn != null && rmHost != null && "乙".equals(rmHost.get("by")));

        // 15 像素橡皮擦：作用范围由服务器按身份定，客户端自己填 scope=all 无效；历史里只剩没删的
        int mc5 = c2.mark();
        a.send(Proto.msg(Proto.DRAW, "boardId", id3, "op", Proto.msg("x", "kind", "erase", "width", 40,
                "scope", "all", "pts", List.of(0, 0, 50, 50))));
        Map<String, Object> eA = Proto.obj(c2.await(Proto.OP, x -> true, 3000, mc5), "op");
        int mc6 = c2.mark();
        b2.send(Proto.msg(Proto.DRAW, "boardId", id3, "op", Proto.msg("x", "kind", "erase", "width", 40,
                "pts", List.of(0, 0, 50, 50))));
        Map<String, Object> eB = Proto.obj(c2.await(Proto.OP, x -> true, 3000, mc6), "op");
        TC f = TC.login(port, "己", null);
        List<Object> left = Proto.list(Proto.obj(f.welcome, "board"), "ops");
        List<Long> leftSeqs = new ArrayList<>();
        for (Object o : left) leftSeqs.add(Proto.num(castMap(o), "seq", -1));
        check("15 像素橡皮擦：普通成员 scope=own、主持人 scope=all，新登录者只收到未被删的笔画",
                eA != null && "own".equals(eA.get("scope")) && eB != null && "all".equals(eB.get("scope"))
                        && leftSeqs.size() == 3 && leftSeqs.contains(seqB) && !leftSeqs.contains(seqA) && !leftSeqs.contains(seqA2));

        // 16 普通成员丙可以退出、再加入；主持人不能退出
        int ma7 = a.mark();
        c2.send(Proto.msg(Proto.LEAVE, "boardId", id3));
        Map<String, Object> uLeft = a.await(Proto.USERS, x -> Boolean.FALSE.equals(userField(x, "丙", "inBoard")), 3000, ma7);
        int mc8 = c2.mark(), mf8 = f.mark();
        a.send(draw(id3, 7));
        boolean fGot = f.await(Proto.OP, x -> true, 3000, mf8) != null;
        Thread.sleep(200);
        boolean cNoOp = c2.await(Proto.OP, x -> true, 10, mc8) == null;
        c2.send(draw(id3, 8));
        boolean cDrawRejected = c2.await(Proto.ERROR, x -> Proto.E_NO_BOARD.equals(x.get("code")), 3000, mc8) != null;
        c2.send(Proto.msg(Proto.JOIN));
        Map<String, Object> rejoin = c2.await(Proto.BOARD_STARTED, x -> true, 3000, mc8);
        int mc9 = c2.mark();
        a.send(draw(id3, 9));
        boolean cGotAgain = c2.await(Proto.OP, x -> true, 3000, mc9) != null;
        int mb9 = b2.mark();
        b2.send(Proto.msg(Proto.LEAVE, "boardId", id3));
        boolean hostCantLeave = b2.await(Proto.ERROR, x -> Proto.E_FORBIDDEN.equals(x.get("code")), 3000, mb9) != null;
        check("16 普通成员退出后收不到笔画、不能画，重新加入后收到全部历史；主持人不能退出",
                uLeft != null && fGot && cNoOp && cDrawRejected && rejoin != null
                        && Proto.list(Proto.obj(rejoin, "board"), "ops").size() == 4 && cGotAgain && hostCantLeave);

        // 17 主持人掉线：主持人交给白板里最早上线的人（甲）
        int ma10 = a.mark();
        b2.close();
        Map<String, Object> handover = a.await(Proto.USERS, x -> Proto.obj(x, "board") != null
                && "甲".equals(Proto.str(Proto.obj(x, "board"), "owner")), 3000, ma10);
        check("17 主持人离线后自动交给下一个人", handover != null);

        // 18 改名：主持人身份、历史笔画作者跟着改，改名后仍能擦自己以前画的；和别人重名被拒
        int mc11 = c2.mark();
        c2.send(draw(id3, 11));
        long seqC = Proto.num(Proto.obj(c2.await(Proto.OP, x -> true, 3000, mc11), "op"), "seq", -1);
        int mf11 = f.mark();
        a.send(Proto.msg(Proto.RENAME, "name", "甲甲"));
        c2.send(Proto.msg(Proto.RENAME, "name", "丙丙"));
        Map<String, Object> rn = f.await(Proto.RENAMED, x -> "丙".equals(x.get("from")), 3000, mf11);
        Map<String, Object> uRen = f.await(Proto.USERS, x -> userField(x, "丙丙", "name") != null
                && Proto.obj(x, "board") != null && "甲甲".equals(Proto.str(Proto.obj(x, "board"), "owner")), 3000, mf11);
        int mc12 = c2.mark();
        c2.send(Proto.msg(Proto.REMOVE, "boardId", id3, "seqs", List.of(seqC)));
        Map<String, Object> rmAfter = f.await(Proto.REMOVED, x -> Proto.list(x, "seqs").contains(seqC), 3000, mf11);
        c2.send(Proto.msg(Proto.RENAME, "name", "甲甲"));
        boolean dupRejected = c2.await(Proto.ERROR, x -> Proto.E_BAD_REQUEST.equals(x.get("code")), 3000, mc12) != null;
        TC g = TC.login(port, "丙", null); // 旧名字空出来了，别人可以用
        check("18 改名后主持人身份和笔画作者跟着改，仍能擦自己以前画的；重名被拒，旧名可被别人使用",
                rn != null && "丙丙".equals(rn.get("to")) && uRen != null && rmAfter != null && dupRejected && g.welcome != null);

        // 19 题目要求：所有参与者都可以取消共享——普通成员丙丙取消，所有人收到关闭
        c2.send(Proto.msg(Proto.SHARE_STOP, "boardId", id3));
        Map<String, Object> stopped = f.await(Proto.BOARD_STOPPED, x -> id3.equals(x.get("boardId")), 3000, 0);
        check("19 普通成员也能取消共享，所有人收到关闭通知",
                stopped != null && "丙丙".equals(stopped.get("by")) && a.await(Proto.BOARD_STOPPED, x -> id3.equals(x.get("boardId")), 3000, 0) != null);

        server.stop();
        System.out.println();
        System.out.println("通过 " + pass + " 项，失败 " + fail + " 项");
        System.exit(fail == 0 ? 0 : 1);
    }

    // ================= 工具 =================

    static void check(String name, boolean ok) {
        System.out.println((ok ? "[PASS] " : "[FAIL] ") + name);
        if (ok) pass++; else fail++;
    }

    /** USERS 消息里某人的某个字段。 */
    static Object userField(Map<String, Object> m, String name, String field) {
        for (Object o : Proto.list(m, "users")) {
            Map<String, Object> u = castMap(o);
            if (name.equals(u.get("name"))) return u.get(field);
        }
        return null;
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> castMap(Object o) {
        return (Map<String, Object>) o;
    }

    static Map<String, Object> draw(String id, int i) {
        return Proto.msg(Proto.DRAW, "boardId", id, "op",
                Proto.msg("x", "kind", "line", "x1", i, "y1", i, "x2", i + 50, "y2", i + 20, "color", 0x123456, "width", 2));
    }

    static Thread drawer(TC c, String id, int n, CountDownLatch go) {
        Thread t = new Thread(() -> {
            try {
                go.await();
            } catch (InterruptedException ignored) {
            }
            for (int i = 0; i < n; i++) c.send(draw(id, i));
        });
        t.start();
        return t;
    }

    static int usersOf(Map<String, Object> m) {
        return m == null ? -1 : Proto.list(m, "users").size();
    }

    @SuppressWarnings("unchecked")
    static int countName(Map<String, Object> m, String n) {
        int k = 0;
        for (Object o : Proto.list(m, "users")) if (n.equals(((Map<String, Object>) o).get("name"))) k++;
        return k;
    }

    static String boardIdOf(Map<String, Object> m) {
        if (m == null) return null;
        Map<String, Object> b = Proto.obj(m, "board");
        return b == null ? null : Proto.str(b, "id");
    }

    static List<Long> seqs(TC c) {
        List<Long> l = new ArrayList<>();
        for (Map<String, Object> m : c.snapshot()) {
            if (Proto.OP.equals(m.get("type"))) l.add(Proto.num(Proto.obj(m, "op"), "seq", -1));
        }
        return l;
    }

    static boolean noOpAfterStop(TC c, String id) {
        boolean stopped = false;
        for (Map<String, Object> m : c.snapshot()) {
            if (Proto.BOARD_STOPPED.equals(m.get("type")) && id.equals(m.get("boardId"))) stopped = true;
            else if (stopped && Proto.OP.equals(m.get("type")) && id.equals(m.get("boardId"))) return false;
        }
        return stopped;
    }

    /** 测试客户端：后台线程收消息存起来，另一线程按 TIMEOUT/4 发心跳。 */
    static final class TC {
        final Socket s;
        final DataOutputStream out;
        final List<Map<String, Object>> msgs = Collections.synchronizedList(new ArrayList<>());
        volatile boolean closed, pinging = true;
        Map<String, Object> welcome;
        String token;

        TC(Socket s) throws IOException {
            this.s = s;
            out = new DataOutputStream(new BufferedOutputStream(s.getOutputStream()));
            DataInputStream in = new DataInputStream(new BufferedInputStream(s.getInputStream()));
            Thread r = new Thread(() -> {
                try {
                    while (true) {
                        Map<String, Object> m = Proto.read(in);
                        synchronized (msgs) {
                            msgs.add(m);
                            msgs.notifyAll();
                        }
                    }
                } catch (IOException e) {
                    closed = true;
                }
            });
            r.setDaemon(true);
            r.start();
            Thread p = new Thread(() -> {
                while (!closed) {
                    try {
                        Thread.sleep(TIMEOUT / 4);
                    } catch (InterruptedException e) {
                        return;
                    }
                    if (pinging && !closed) send(Proto.msg(Proto.PING, "t", System.currentTimeMillis()));
                }
            });
            p.setDaemon(true);
            p.start();
        }

        static TC connect(int port) throws IOException {
            return new TC(new Socket("127.0.0.1", port));
        }

        static TC login(int port, String name, String token) throws IOException {
            TC c = connect(port);
            c.send(Proto.msg(Proto.HELLO, "name", name, "token", token));
            c.welcome = c.await(Proto.WELCOME, x -> true);
            if (c.welcome == null) throw new IOException(name + " 登录失败");
            c.token = Proto.str(c.welcome, "token");
            return c;
        }

        synchronized void send(Map<String, Object> m) {
            try {
                Proto.write(out, m);
            } catch (IOException ignored) {
            }
        }

        void stopPing() { pinging = false; }

        void close() throws IOException {
            pinging = false;
            s.close();
        }

        List<Map<String, Object>> snapshot() {
            synchronized (msgs) {
                return new ArrayList<>(msgs);
            }
        }

        Map<String, Object> find(String type, Predicate<Map<String, Object>> p) {
            for (Map<String, Object> m : snapshot()) if (type.equals(m.get("type")) && p.test(m)) return m;
            return null;
        }

        Map<String, Object> last(String type) {
            Map<String, Object> r = null;
            for (Map<String, Object> m : snapshot()) if (type.equals(m.get("type"))) r = m;
            return r;
        }

        Map<String, Object> await(String type, Predicate<Map<String, Object>> p) {
            return await(type, p, 3000);
        }

        int mark() {
            return snapshot().size();
        }

        Map<String, Object> await(String type, Predicate<Map<String, Object>> p, long ms) {
            return await(type, p, ms, 0);
        }

        /** 只在下标 from 之后收到的消息里找（避免匹配到操作之前的旧消息）。 */
        Map<String, Object> await(String type, Predicate<Map<String, Object>> p, long ms, int from) {
            long end = System.currentTimeMillis() + ms;
            synchronized (msgs) {
                while (true) {
                    for (int i = from; i < msgs.size(); i++) {
                        Map<String, Object> m = msgs.get(i);
                        if (type.equals(m.get("type")) && p.test(m)) return m;
                    }
                    long left = end - System.currentTimeMillis();
                    if (left <= 0) return null;
                    try {
                        msgs.wait(left);
                    } catch (InterruptedException e) {
                        return null;
                    }
                }
            }
        }

        boolean waitCount(String type, int n) {
            long end = System.currentTimeMillis() + 5000;
            while (System.currentTimeMillis() < end) {
                int k = 0;
                for (Map<String, Object> m : snapshot()) if (type.equals(m.get("type"))) k++;
                if (k >= n) return true;
                try {
                    Thread.sleep(20);
                } catch (InterruptedException e) {
                    return false;
                }
            }
            return false;
        }

        boolean waitClosed(long ms) {
            long end = System.currentTimeMillis() + ms;
            while (!closed && System.currentTimeMillis() < end) {
                try {
                    Thread.sleep(20);
                } catch (InterruptedException e) {
                    return false;
                }
            }
            return closed;
        }
    }
}
