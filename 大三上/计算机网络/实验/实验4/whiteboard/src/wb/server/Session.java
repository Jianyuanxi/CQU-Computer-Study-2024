package wb.server;

import wb.common.Proto;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.net.Socket;
import java.util.Map;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * 服务器端的一条客户端连接。
 * 每条连接两个线程：读线程解析请求交给服务器处理；写线程从发送队列取消息写出。
 * 发送走队列，所以广播时某个客户端网速慢也不会卡住服务器和其他人。
 */
final class Session {
    private static final int MAX_QUEUE = 5000;

    final Socket socket;
    final String addr;
    private final WhiteboardServer server;
    private final LinkedBlockingQueue<Map<String, Object>> outQ = new LinkedBlockingQueue<>();
    private final AtomicBoolean closed = new AtomicBoolean(false);

    /** 登录后才有值；都只在服务器锁内修改。 */
    String name;
    String token;
    /** 是否在当前白板里（发起时所有在线成员自动进入；普通成员可以退出、再加入）。 */
    boolean inBoard;
    final long connectedAt = System.currentTimeMillis();
    volatile long lastSeen = System.currentTimeMillis();

    Session(Socket socket, WhiteboardServer server) {
        this.socket = socket;
        this.server = server;
        this.addr = socket.getRemoteSocketAddress().toString();
    }

    void start() {
        Thread r = new Thread(this::readLoop, "read-" + addr);
        Thread w = new Thread(this::writeLoop, "write-" + addr);
        r.setDaemon(true);
        w.setDaemon(true);
        r.start();
        w.start();
    }

    private void readLoop() {
        String reason = "连接关闭";
        try (DataInputStream in = new DataInputStream(new BufferedInputStream(socket.getInputStream()))) {
            while (!closed.get()) {
                Map<String, Object> m = Proto.read(in);
                lastSeen = System.currentTimeMillis();
                if (Proto.BYE.equals(m.get("type"))) {
                    reason = "主动退出";
                    break;
                }
                server.handle(this, m);
            }
        } catch (IOException e) {
            if (!closed.get()) reason = Proto.isEof(e) ? "连接关闭" : "连接异常(" + e.getMessage() + ")";
        } catch (RuntimeException e) {
            reason = "处理出错(" + e + ")";
        }
        close(reason);
    }

    private void writeLoop() {
        try (DataOutputStream out = new DataOutputStream(new BufferedOutputStream(socket.getOutputStream()))) {
            while (!closed.get()) {
                Map<String, Object> m = outQ.poll(1, TimeUnit.SECONDS);
                if (m == null) continue;
                boolean last = m.remove("__closeAfter") != null;
                Proto.write(out, m);
                if (last) break;
            }
        } catch (IOException | InterruptedException e) {
            // 写失败交给 close 统一处理
        }
        close("发送失败");
    }

    /** 入队发送；队列积压过多说明对方已经收不动了，直接断开。 */
    void send(Map<String, Object> m) {
        if (closed.get()) return;
        if (outQ.size() >= MAX_QUEUE) {
            close("发送积压过多");
            return;
        }
        outQ.offer(m);
    }

    /** 可丢弃的消息（实时笔迹、指针）：对方积压超过 200 条就不发了，不影响正式笔画。 */
    void sendDroppable(Map<String, Object> m) {
        if (!closed.get() && outQ.size() < 200) outQ.offer(m);
    }

    /** 上一次转发实时消息的时刻，用于限速（只在服务器锁内读写）。 */
    long lastLiveAt;

    /** 发完这条错误就断开（用于昵称冲突等无法继续的情况）。 */
    void sendAndClose(Map<String, Object> m) {
        m.put("__closeAfter", true);
        outQ.offer(m);
    }

    boolean isClosed() {
        return closed.get();
    }

    /** 幂等关闭：只有第一次调用会通知服务器移除。 */
    void close(String reason) {
        if (!closed.compareAndSet(false, true)) return;
        try {
            socket.close();
        } catch (IOException ignored) {
        }
        server.onClosed(this, reason);
    }
}
