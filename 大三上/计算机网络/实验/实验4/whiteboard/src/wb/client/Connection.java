package wb.client;

import wb.common.Proto;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

/**
 * 客户端网络层：连接、登录、心跳、断线自动重连。
 *
 * 线程模型（界面线程 EDT 从不做网络 IO，所以网络再慢界面也不会卡）：
 *   net-loop  : 连接 -> 发 HELLO -> 循环读帧 -> 回调 listener；断开后退避重连
 *   net-write : 单线程执行器，按顺序写出所有请求
 *   heartbeat : 每 3 秒发一次 PING
 * listener 的回调发生在 net-loop 线程，界面层自己切回 EDT。
 */
public final class Connection {

    public enum State { CONNECTING, ONLINE, RECONNECTING, CLOSED }

    public interface Listener {
        void onMessage(Map<String, Object> msg);
        /** info：给用户看的说明（如"第 3 次重连"、失败原因）。 */
        void onState(State state, String info);
    }

    private final String host;
    private final int port;
    private volatile String name;   // 改名成功后更新，重连时用新名字
    private final Listener listener;

    private final ExecutorService writer = Executors.newSingleThreadExecutor(r -> daemon(r, "net-write"));
    private final ScheduledExecutorService heartbeat = Executors.newSingleThreadScheduledExecutor(r -> daemon(r, "heartbeat"));

    private volatile Socket socket;
    private volatile DataOutputStream out;
    private volatile boolean online;
    private volatile boolean stopped;
    /** 服务器分配的会话令牌，重连时带上，服务器据此认出是同一个人。 */
    private volatile String token;

    public Connection(String host, int port, String name, Listener listener) {
        this.host = host;
        this.port = port;
        this.name = name;
        this.listener = listener;
    }

    public void start() {
        Thread t = new Thread(this::loop, "net-loop");
        t.setDaemon(true);
        t.start();
        heartbeat.scheduleAtFixedRate(() -> {
            if (online) send(Proto.msg(Proto.PING, "t", System.currentTimeMillis()));
        }, Proto.PING_INTERVAL_MS, Proto.PING_INTERVAL_MS, TimeUnit.MILLISECONDS);
    }

    public boolean isOnline() {
        return online;
    }

    public String getName() {
        return name;
    }

    void setName(String n) {
        name = n;
    }

    /** 异步发送；不在线时直接丢弃并返回 false（调用方据此提示用户）。 */
    public boolean send(Map<String, Object> m) {
        if (!online || stopped) return false;
        DataOutputStream o = out;
        writer.execute(() -> {
            try {
                Proto.write(o, m);
            } catch (IOException e) {
                dropSocket(); // 读线程会随之报错并进入重连
            }
        });
        return true;
    }

    /** 用户退出：告诉服务器再断开，不再重连。 */
    public void close() {
        if (stopped) return;
        if (online) {
            DataOutputStream o = out;
            writer.execute(() -> {
                try {
                    Proto.write(o, Proto.msg(Proto.BYE));
                } catch (IOException ignored) {
                }
            });
        }
        stopped = true;
        writer.shutdown();
        try {
            writer.awaitTermination(500, TimeUnit.MILLISECONDS);
        } catch (InterruptedException ignored) {
        }
        heartbeat.shutdownNow();
        dropSocket();
    }

    private void loop() {
        int attempt = 0;
        while (!stopped) {
            listener.onState(attempt == 0 ? State.CONNECTING : State.RECONNECTING,
                    attempt == 0 ? "正在连接 " + host + ":" + port : "第 " + attempt + " 次重连");
            String why;
            try {
                Socket s = new Socket();
                s.connect(new InetSocketAddress(host, port), 5000);
                s.setTcpNoDelay(true);
                s.setKeepAlive(true);
                // 10 秒收不到任何帧（服务器每 3 秒回一次 PONG）就认为网络断了
                s.setSoTimeout(Proto.DEAD_TIMEOUT_MS);
                socket = s;
                out = new DataOutputStream(new BufferedOutputStream(s.getOutputStream()));
                DataInputStream in = new DataInputStream(new BufferedInputStream(s.getInputStream()));
                Proto.write(out, Proto.msg(Proto.HELLO, "name", name, "token", token, "version", Proto.VERSION));

                while (!stopped) {
                    Map<String, Object> m = Proto.read(in);
                    String type = Proto.str(m, "type");
                    if (Proto.WELCOME.equals(type)) {
                        token = Proto.str(m, "token");
                        online = true;
                        attempt = 0;
                        listener.onState(State.ONLINE, "已连接 " + host + ":" + port);
                    } else if (Proto.ERROR.equals(type) && Proto.E_NAME_TAKEN.equals(m.get("code")) && !online) {
                        // 昵称被占用不能靠重连解决
                        listener.onMessage(m);
                        stopped = true;
                        break;
                    }
                    listener.onMessage(m);
                }
                why = "已断开";
            } catch (SocketTimeoutException e) {
                why = "超过 " + Proto.DEAD_TIMEOUT_MS / 1000 + " 秒没有收到服务器数据";
            } catch (java.io.EOFException e) {
                why = "服务器关闭了连接";
            } catch (java.net.ConnectException e) {
                why = "连不上服务器（服务器没启动或端口未放行）";
            } catch (java.net.UnknownHostException e) {
                why = "找不到服务器地址 " + host;
            } catch (IOException e) {
                why = "网络异常（" + (e.getMessage() == null ? e.getClass().getSimpleName() : e.getMessage()) + "）";
            }
            online = false;
            dropSocket();
            if (stopped) break;
            attempt++;
            listener.onState(State.RECONNECTING, "连接中断：" + why + "，即将重连");
            sleep(Math.min(5000, 1000L * attempt)); // 1s,2s,...最长 5s
        }
        online = false;
        listener.onState(State.CLOSED, "已断开");
    }

    private void dropSocket() {
        Socket s = socket;
        if (s != null) {
            try {
                s.close();
            } catch (IOException ignored) {
            }
        }
    }

    private static void sleep(long ms) {
        try {
            Thread.sleep(ms);
        } catch (InterruptedException ignored) {
        }
    }

    private static Thread daemon(Runnable r, String n) {
        Thread t = new Thread(r, n);
        t.setDaemon(true);
        return t;
    }
}
