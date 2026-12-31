package wb.common;

import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.EOFException;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 应用层协议：TCP 上的"长度前缀 + JSON"帧。
 *
 * 帧格式： [4 字节大端无符号长度 N][N 字节 UTF-8 JSON 对象]
 * 每个 JSON 对象必有字段 "type"，其余字段见 docs/协议设计.md。
 */
public final class Proto {
    private Proto() {}

    public static final int VERSION = 1;
    public static final int DEFAULT_PORT = 9527;
    /** 单帧上限 8 MB（WELCOME 里带整块白板历史，最大约 2 万条操作）。 */
    public static final int MAX_FRAME = 8 * 1024 * 1024;

    // 心跳：客户端每 3 秒发 PING；服务器 10 秒收不到任何帧就判定掉线；
    // 客户端 10 秒收不到任何帧（含 PONG）也判定掉线并自动重连。
    public static final int PING_INTERVAL_MS = 3000;
    public static final int DEAD_TIMEOUT_MS = 10000;

    // ---- 客户端 -> 服务器 ----
    public static final String HELLO = "HELLO";             // {name, token?, version}
    public static final String PING = "PING";               // {t}
    public static final String SHARE_START = "SHARE_START"; // {title}
    public static final String SHARE_STOP = "SHARE_STOP";   // {boardId}，任何成员都能取消
    public static final String RENAME = "RENAME";           // {name}，登录后改昵称
    public static final String LEAVE = "LEAVE";             // {boardId}，普通成员退出白板（白板继续）
    public static final String JOIN = "JOIN";               // {}，重新加入当前白板，回 BOARD_STARTED（含全部历史）
    public static final String DRAW = "DRAW";               // {boardId, op}
    public static final String BYE = "BYE";                 // {}
    /** 实时笔迹和指针（双向同名）：C->S {boardId, x, y, stroke?, gone?}；S->C 再加 from。只转发不记录。 */
    public static final String LIVE = "LIVE";
    /** 笔画橡皮擦：整笔删除 {boardId, seqs}。主持人（发起者）可删任何人的，其他人只能删自己的。 */
    public static final String REMOVE = "REMOVE";

    // ---- 服务器 -> 客户端 ----
    public static final String WELCOME = "WELCOME";             // {token, name, users, board|null, serverTime}
    public static final String PONG = "PONG";                   // {t}
    public static final String USERS = "USERS";                 // {users, board(摘要)|null}
    public static final String BOARD_STARTED = "BOARD_STARTED"; // {board}
    public static final String BOARD_STOPPED = "BOARD_STOPPED"; // {boardId, by}
    public static final String OP = "OP";                       // {boardId, op}
    public static final String REMOVED = "REMOVED";             // {boardId, seqs, by}
    public static final String RENAMED = "RENAMED";             // {from, to}，某人改了昵称（历史笔画的作者一起改）
    public static final String NOTICE = "NOTICE";               // {text}
    public static final String ERROR = "ERROR";                 // {code, text}

    // 错误码
    public static final String E_BAD_REQUEST = "BAD_REQUEST";
    public static final String E_NAME_TAKEN = "NAME_TAKEN";
    public static final String E_NOT_LOGGED_IN = "NOT_LOGGED_IN";
    public static final String E_BOARD_EXISTS = "BOARD_EXISTS";
    public static final String E_NO_BOARD = "NO_BOARD";
    public static final String E_FORBIDDEN = "FORBIDDEN";

    /** 写一帧。调用方负责同一个输出流只在一个线程里写。 */
    public static void write(DataOutputStream out, Map<String, Object> msg) throws IOException {
        byte[] body = Json.stringify(msg).getBytes(StandardCharsets.UTF_8);
        if (body.length > MAX_FRAME) throw new IOException("帧过大: " + body.length);
        out.writeInt(body.length);
        out.write(body);
        out.flush();
    }

    /** 读一帧；对端正常关闭时抛 EOFException。 */
    @SuppressWarnings("unchecked")
    public static Map<String, Object> read(DataInputStream in) throws IOException {
        int n = in.readInt();
        if (n <= 0 || n > MAX_FRAME) throw new IOException("非法帧长度: " + n);
        byte[] body = new byte[n];
        in.readFully(body);
        Object v;
        try {
            v = Json.parse(new String(body, StandardCharsets.UTF_8));
        } catch (RuntimeException e) {
            throw new IOException("帧不是合法 JSON: " + e.getMessage());
        }
        if (!(v instanceof Map) || !(((Map<String, Object>) v).get("type") instanceof String)) {
            throw new IOException("帧缺少 type 字段");
        }
        return (Map<String, Object>) v;
    }

    /** 构造消息：msg("OP", "boardId", id, "op", op)。 */
    public static Map<String, Object> msg(String type, Object... kv) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("type", type);
        for (int i = 0; i + 1 < kv.length; i += 2) m.put((String) kv[i], kv[i + 1]);
        return m;
    }

    // ---- 取字段的小工具 ----
    public static String str(Map<String, Object> m, String k) {
        Object v = m.get(k);
        return v instanceof String ? (String) v : null;
    }

    public static long num(Map<String, Object> m, String k, long def) {
        Object v = m.get(k);
        return v instanceof Number ? ((Number) v).longValue() : def;
    }

    @SuppressWarnings("unchecked")
    public static Map<String, Object> obj(Map<String, Object> m, String k) {
        Object v = m.get(k);
        return v instanceof Map ? (Map<String, Object>) v : null;
    }

    @SuppressWarnings("unchecked")
    public static List<Object> list(Map<String, Object> m, String k) {
        Object v = m.get(k);
        return v instanceof List ? (List<Object>) v : new ArrayList<>();
    }

    public static boolean isEof(IOException e) {
        return e instanceof EOFException;
    }
}
