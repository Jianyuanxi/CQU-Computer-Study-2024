package wb.server;

import wb.common.Ops;
import wb.common.Proto;

import java.io.IOException;
import java.net.ServerSocket;
import java.net.Socket;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * 共享白板服务器。
 *
 * 状态（全部由 this 锁保护，保证所有客户端看到一致的顺序）：
 *   online : token -> 会话，在线用户表
 *   board  : 当前共享的白板（同一时刻最多一块），null 表示没有共享
 * 每个绘图操作在锁内分配全局序号 seq 并追加到 board.ops，再广播给所有人，
 * 因此所有客户端按同一顺序画出同样的内容；断线重连时把 board.ops 整体补发即可恢复。
 */
public final class WhiteboardServer {
    private static final DateTimeFormatter TF = DateTimeFormatter.ofPattern("HH:mm:ss");
    private static final int MAX_OPS = 20000;

    private final int port;
    private final int deadTimeoutMs;
    private final Map<String, Session> online = new LinkedHashMap<>();
    private Board board;
    private int boardCounter;
    private volatile ServerSocket serverSocket;

    /** 当前白板。 */
    private static final class Board {
        final String id;
        final String title;
        String owner; // 主持人；离线后交给白板里的下一个人
        final long startedAt = System.currentTimeMillis();
        final List<Map<String, Object>> ops = new ArrayList<>();
        long nextSeq = 1;

        Board(String id, String title, String owner) {
            this.id = id;
            this.title = title;
            this.owner = owner;
        }
    }

    public WhiteboardServer(int port, int deadTimeoutMs) {
        this.port = port;
        this.deadTimeoutMs = deadTimeoutMs;
    }

    /** 启动监听和心跳检查，立即返回。 */
    public void start() throws IOException {
        serverSocket = new ServerSocket(port);
        log("服务器启动，监听端口 " + serverSocket.getLocalPort() + "，心跳超时 " + deadTimeoutMs + " ms");
        Thread acceptor = new Thread(this::acceptLoop, "acceptor");
        Thread watchdog = new Thread(this::watchdogLoop, "watchdog");
        acceptor.setDaemon(true);
        watchdog.setDaemon(true);
        acceptor.start();
        watchdog.start();
    }

    public int getPort() {
        return serverSocket.getLocalPort();
    }

    public void stop() throws IOException {
        serverSocket.close();
        List<Session> all;
        synchronized (this) {
            all = new ArrayList<>(online.values());
        }
        for (Session s : all) s.close("服务器关闭");
    }

    private void acceptLoop() {
        while (!serverSocket.isClosed()) {
            try {
                Socket s = serverSocket.accept();
                s.setTcpNoDelay(true);      // 绘图消息小而频繁，关掉 Nagle 降低延迟
                s.setKeepAlive(true);
                s.setSoTimeout(deadTimeoutMs); // 超时没收到任何帧（含未登录的空连接）就断开
                Session session = new Session(s, this);
                log("新连接 " + session.addr);
                session.start();
            } catch (IOException e) {
                if (!serverSocket.isClosed()) log("accept 出错: " + e.getMessage());
            }
        }
    }

    /** 心跳检查：断网或进程被直接杀掉时 TCP 未必能收到 FIN，靠超时把人踢掉。 */
    private void watchdogLoop() {
        while (!serverSocket.isClosed()) {
            try {
                Thread.sleep(1000);
            } catch (InterruptedException e) {
                return;
            }
            long now = System.currentTimeMillis();
            List<Session> dead = new ArrayList<>();
            synchronized (this) {
                for (Session s : online.values()) {
                    if (now - s.lastSeen > deadTimeoutMs) dead.add(s);
                }
            }
            for (Session s : dead) s.close("心跳超时");
        }
    }

    // ================= 请求处理 =================

    synchronized void handle(Session s, Map<String, Object> m) {
        String type = Proto.str(m, "type");
        if (Proto.HELLO.equals(type)) {
            onHello(s, m);
            return;
        }
        if (s.name == null) {
            s.send(err(Proto.E_NOT_LOGGED_IN, "请先登录"));
            return;
        }
        switch (type) {
            case Proto.PING:
                s.send(Proto.msg(Proto.PONG, "t", m.get("t")));
                break;
            case Proto.SHARE_START:
                onShareStart(s, m);
                break;
            case Proto.SHARE_STOP:
                onShareStop(s, m);
                break;
            case Proto.LEAVE:
                onLeave(s, m);
                break;
            case Proto.JOIN:
                onJoin(s);
                break;
            case Proto.DRAW:
                onDraw(s, m);
                break;
            case Proto.LIVE:
                onLive(s, m);
                break;
            case Proto.REMOVE:
                onRemove(s, m);
                break;
            case Proto.RENAME:
                onRename(s, m);
                break;
            default:
                s.send(err(Proto.E_BAD_REQUEST, "未知消息类型: " + type));
        }
    }

    private void onHello(Session s, Map<String, Object> m) {
        if (s.name != null) {
            s.send(err(Proto.E_BAD_REQUEST, "已经登录"));
            return;
        }
        String name = Proto.str(m, "name");
        name = name == null ? "" : name.replaceAll("[\\p{Cntrl}]", "").trim();
        if (name.isEmpty() || name.length() > 16) {
            s.sendAndClose(err(Proto.E_BAD_REQUEST, "昵称需为 1～16 个字符"));
            return;
        }
        String token = Proto.str(m, "token");
        boolean reconnect = false;
        // 同名的在线用户：token 相同说明是自己断线重连（旧连接可能还没超时），顶掉旧连接；
        // token 不同就是别人占用了这个昵称。
        for (Session o : new ArrayList<>(online.values())) {
            if (o.name.equals(name)) {
                if (token != null && token.equals(o.token)) {
                    online.remove(o.token);
                    o.close("被新连接替换");
                    reconnect = true;
                } else {
                    s.sendAndClose(err(Proto.E_NAME_TAKEN, "昵称「" + name + "」已被在线用户使用"));
                    return;
                }
            }
        }
        if (token == null || token.length() > 64) token = UUID.randomUUID().toString();
        else if (!reconnect) reconnect = true; // 带着旧 token 回来，旧连接已超时移除
        s.name = name;
        s.token = token;
        s.inBoard = board != null; // 有白板时登录（含重连）直接进入
        online.put(token, s);
        String newHost = ensureHost();
        s.send(Proto.msg(Proto.WELCOME,
                "token", token,
                "name", name,
                "users", userList(),
                "board", boardFull(),
                "serverTime", System.currentTimeMillis()));
        log((reconnect ? "重连 " : "登录 ") + name + " " + s.addr + "，在线 " + online.size() + " 人");
        broadcastUsers();
        broadcastExcept(s, Proto.msg(Proto.NOTICE, "text", name + (reconnect ? " 重新连上了" : " 加入了")));
        if (newHost != null) broadcast(Proto.msg(Proto.NOTICE, "text", "原主持人不在线，" + newHost + " 成为主持人"));
    }

    /**
     * 主持人不在线时（掉线超时、退出程序）把主持人交给白板里最早上线的人，
     * 保证总有人能取消共享。返回新主持人的名字，没变化返回 null。
     */
    private String ensureHost() {
        if (board == null || online.isEmpty()) return null;
        for (Session o : online.values()) if (o.name.equals(board.owner)) return null;
        Session next = null;
        for (Session o : online.values()) if (o.inBoard) { next = o; break; }
        if (next == null) next = online.values().iterator().next();
        log("主持人 " + board.owner + " 不在线，交给 " + next.name);
        board.owner = next.name;
        if (!next.inBoard) { // 主持人必须在白板里：之前退出了就把他拉回来
            next.inBoard = true;
            next.send(Proto.msg(Proto.BOARD_STARTED, "board", boardFull()));
        }
        return next.name;
    }

    private void onShareStart(Session s, Map<String, Object> m) {
        if (board != null) {
            s.send(err(Proto.E_BOARD_EXISTS, board.owner + " 已经发起了共享白板"));
            return;
        }
        String title = Proto.str(m, "title");
        if (title == null || title.isBlank()) title = s.name + " 的白板";
        title = title.trim();
        if (title.length() > 30) title = title.substring(0, 30);
        board = new Board("B" + (++boardCounter) + "-" + Long.toString(System.currentTimeMillis() % 100000, 36),
                title, s.name);
        for (Session o : online.values()) o.inBoard = true; // 发起时所有在线成员都进入
        log(s.name + " 发起共享 " + board.id + "「" + title + "」");
        broadcast(Proto.msg(Proto.BOARD_STARTED, "board", boardFull()));
        broadcastUsers();
        broadcast(Proto.msg(Proto.NOTICE, "text", s.name + " 发起了共享白板「" + title + "」"));
    }

    private void onShareStop(Session s, Map<String, Object> m) {
        String id = Proto.str(m, "boardId");
        if (board == null || !board.id.equals(id)) {
            s.send(err(Proto.E_NO_BOARD, "这块白板已经不在共享了"));
            return;
        }
        // 题目要求：所有参与者都可以取消已有的共享（已退出的人也算参与者）
        String stopped = board.id;
        log(s.name + " 取消共享 " + stopped + "（共 " + board.ops.size() + " 笔）");
        board = null;
        for (Session o : online.values()) o.inBoard = false;
        // 先广播 BOARD_STOPPED 再处理后续请求：此后到达的 DRAW 都会因 board==null 被拒绝
        broadcast(Proto.msg(Proto.BOARD_STOPPED, "boardId", stopped, "by", s.name));
        broadcastUsers();
        broadcast(Proto.msg(Proto.NOTICE, "text", s.name + " 取消了共享白板"));
    }

    /**
     * 改昵称：token 不变，历史笔画的作者、主持人身份跟着改，所以改名后仍能擦自己以前画的。
     * 服务器串行处理，RENAMED 之前发出的 OP 用旧名、之后的用新名，各客户端顺序一致。
     */
    private void onRename(Session s, Map<String, Object> m) {
        String to = Proto.str(m, "name");
        to = to == null ? "" : to.replaceAll("[\\p{Cntrl}]", "").trim();
        if (to.isEmpty() || to.length() > 16) {
            s.send(err(Proto.E_BAD_REQUEST, "昵称需为 1～16 个字符"));
            return;
        }
        String from = s.name;
        if (to.equals(from)) return;
        for (Session o : online.values()) {
            if (o != s && o.name.equals(to)) {
                s.send(err(Proto.E_BAD_REQUEST, "昵称「" + to + "」已被在线用户使用"));
                return;
            }
        }
        s.name = to;
        if (board != null) {
            if (board.owner.equals(from)) board.owner = to;
            for (Map<String, Object> op : board.ops) if (from.equals(op.get("author"))) op.put("author", to);
        }
        log(from + " 改名为 " + to);
        broadcast(Proto.msg(Proto.RENAMED, "from", from, "to", to));
        broadcastUsers();
        broadcast(Proto.msg(Proto.NOTICE, "text", from + " 改名为 " + to));
    }

    /** 普通成员退出白板：白板继续，他不再收到笔画；主持人只能取消共享。 */
    private void onLeave(Session s, Map<String, Object> m) {
        String id = Proto.str(m, "boardId");
        if (board == null || !board.id.equals(id) || !s.inBoard) {
            s.send(err(Proto.E_NO_BOARD, "你不在这块白板里"));
            return;
        }
        if (isHost(s)) {
            s.send(err(Proto.E_FORBIDDEN, "主持人不能退出，请用取消共享结束白板"));
            return;
        }
        s.inBoard = false;
        log(s.name + " 退出白板 " + board.id);
        broadcastUsers();
        broadcast(Proto.msg(Proto.NOTICE, "text", s.name + " 退出了白板"));
    }

    /** 重新加入当前白板：回 BOARD_STARTED（含全部历史），客户端据此重画。 */
    private void onJoin(Session s) {
        if (board == null) {
            s.send(err(Proto.E_NO_BOARD, "当前没有共享白板"));
            return;
        }
        if (s.inBoard) return;
        s.inBoard = true;
        s.send(Proto.msg(Proto.BOARD_STARTED, "board", boardFull()));
        broadcastUsers();
        broadcast(Proto.msg(Proto.NOTICE, "text", s.name + " 回到了白板"));
    }

    private void onDraw(Session s, Map<String, Object> m) {
        String id = Proto.str(m, "boardId");
        if (board == null || !board.id.equals(id) || !s.inBoard) {
            // 白板已取消（或已换成新白板、自己已退出）：拒绝，保证取消后谁也画不上去
            s.send(err(Proto.E_NO_BOARD, "白板已取消共享（或你已退出），不能再画"));
            return;
        }
        Map<String, Object> op = Ops.sanitize(Proto.obj(m, "op"));
        if (op == null) {
            s.send(err(Proto.E_BAD_REQUEST, "绘图数据不合法"));
            return;
        }
        if (board.ops.size() >= MAX_OPS) {
            s.send(err(Proto.E_BAD_REQUEST, "白板内容已达上限 " + MAX_OPS + " 笔"));
            return;
        }
        op.put("seq", board.nextSeq++);
        op.put("author", s.name);
        // 像素橡皮擦的作用范围由服务器按身份决定，客户端填的一律不认
        if ("erase".equals(op.get("kind"))) op.put("scope", isHost(s) ? "all" : "own");
        board.ops.add(op);
        broadcastBoard(Proto.msg(Proto.OP, "boardId", board.id, "op", op));
    }

    private boolean isHost(Session s) {
        return board != null && board.owner.equals(s.name);
    }

    /**
     * 笔画橡皮擦：按 seq 整笔删除。主持人可删任何人的，其他人只能删自己的；
     * 别人已经删掉的 seq 直接忽略。删成功的部分广播 REMOVED，越权的部分回 FORBIDDEN。
     */
    private void onRemove(Session s, Map<String, Object> m) {
        String id = Proto.str(m, "boardId");
        if (board == null || !board.id.equals(id) || !s.inBoard) {
            s.send(err(Proto.E_NO_BOARD, "白板已取消共享（或你已退出）"));
            return;
        }
        List<Object> raw = Proto.list(m, "seqs");
        if (raw.isEmpty() || raw.size() > 500) {
            s.send(err(Proto.E_BAD_REQUEST, "seqs 需为 1～500 个序号"));
            return;
        }
        java.util.Set<Long> want = new java.util.HashSet<>();
        for (Object o : raw) {
            if (!(o instanceof Number)) {
                s.send(err(Proto.E_BAD_REQUEST, "seqs 只能是数字"));
                return;
            }
            want.add(((Number) o).longValue());
        }
        boolean host = isHost(s), forbidden = false;
        List<Object> removed = new ArrayList<>();
        for (java.util.Iterator<Map<String, Object>> it = board.ops.iterator(); it.hasNext(); ) {
            Map<String, Object> op = it.next();
            long seq = Proto.num(op, "seq", -1);
            if (!want.contains(seq)) continue;
            if (host || s.name.equals(op.get("author"))) {
                it.remove();
                removed.add(seq);
            } else {
                forbidden = true;
            }
        }
        if (!removed.isEmpty()) {
            broadcastBoard(Proto.msg(Proto.REMOVED, "boardId", board.id, "seqs", removed, "by", s.name));
        }
        if (forbidden) s.send(err(Proto.E_FORBIDDEN, "只有主持人能擦掉别人画的内容"));
    }

    /**
     * 实时笔迹和指针：校验后转发给其他人，不分配 seq、不进历史（松手后的 DRAW 才是正式内容）。
     * 白板已取消或 id 不对就静默丢弃；同一用户 10 ms 内的多条只转发第一条。
     */
    private void onLive(Session s, Map<String, Object> m) {
        String id = Proto.str(m, "boardId");
        if (board == null || !board.id.equals(id) || !s.inBoard) return;
        long now = System.currentTimeMillis();
        boolean gone = Boolean.TRUE.equals(m.get("gone"));
        if (!gone && now - s.lastLiveAt < 10) return;
        s.lastLiveAt = now;
        Map<String, Object> out = Proto.msg(Proto.LIVE, "boardId", board.id, "from", s.name);
        if (gone) {
            out.put("gone", true);
        } else {
            out.put("x", Math.max(-Ops.MAX_COORD, Math.min(Ops.MAX_COORD, Proto.num(m, "x", 0))));
            out.put("y", Math.max(-Ops.MAX_COORD, Math.min(Ops.MAX_COORD, Proto.num(m, "y", 0))));
            Map<String, Object> st = Ops.sanitize(Proto.obj(m, "stroke"));
            if (st != null && !"text".equals(st.get("kind"))) out.put("stroke", st);
        }
        for (Session o : online.values()) if (o != s && o.inBoard) o.sendDroppable(out);
    }

    /** 连接关闭（主动退出、断网超时、进程被杀、异常）后从在线表移除并通知所有人。 */
    synchronized void onClosed(Session s, String reason) {
        if (s.token == null || online.get(s.token) != s) {
            log("连接断开 " + s.addr + "（" + reason + "）");
            return;
        }
        online.remove(s.token);
        log("下线 " + s.name + " " + s.addr + "（" + reason + "），在线 " + online.size() + " 人");
        String newHost = ensureHost();
        broadcastUsers();
        broadcast(Proto.msg(Proto.NOTICE, "text", s.name + " 离开了（" + reason + "）"));
        if (newHost != null) broadcast(Proto.msg(Proto.NOTICE, "text", "主持人离开了，" + newHost + " 成为新主持人"));
    }

    // ================= 工具 =================

    private List<Object> userList() {
        List<Object> l = new ArrayList<>();
        for (Session o : online.values()) {
            Map<String, Object> u = new LinkedHashMap<>();
            u.put("name", o.name);
            u.put("since", o.connectedAt);
            u.put("owner", board != null && board.owner.equals(o.name));
            u.put("inBoard", board != null && o.inBoard);
            l.add(u);
        }
        return l;
    }

    private Map<String, Object> boardSummary() {
        if (board == null) return null;
        Map<String, Object> b = new LinkedHashMap<>();
        b.put("id", board.id);
        b.put("title", board.title);
        b.put("owner", board.owner);
        b.put("startedAt", board.startedAt);
        b.put("opCount", board.ops.size());
        return b;
    }

    private Map<String, Object> boardFull() {
        Map<String, Object> b = boardSummary();
        if (b != null) b.put("ops", new ArrayList<>(board.ops));
        return b;
    }

    private void broadcastUsers() {
        broadcast(Proto.msg(Proto.USERS, "users", userList(), "board", boardSummary()));
    }

    private void broadcast(Map<String, Object> m) {
        for (Session o : online.values()) o.send(m);
    }

    /** 只发给白板里的人（绘图、删除）。 */
    private void broadcastBoard(Map<String, Object> m) {
        for (Session o : online.values()) if (o.inBoard) o.send(m);
    }

    private void broadcastExcept(Session ex, Map<String, Object> m) {
        for (Session o : online.values()) if (o != ex) o.send(m);
    }

    private static Map<String, Object> err(String code, String text) {
        return Proto.msg(Proto.ERROR, "code", code, "text", text);
    }

    static void log(String s) {
        System.out.println("[" + LocalTime.now().format(TF) + "] " + s);
    }
}
