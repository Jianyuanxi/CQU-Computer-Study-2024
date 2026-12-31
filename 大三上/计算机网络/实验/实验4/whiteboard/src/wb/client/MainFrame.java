package wb.client;

import wb.common.Proto;

import javax.swing.BorderFactory;
import javax.swing.Box;
import javax.swing.BoxLayout;
import javax.swing.ButtonGroup;
import javax.swing.DefaultListModel;
import javax.swing.JButton;
import javax.swing.JColorChooser;
import javax.swing.JComponent;
import javax.swing.JFrame;
import javax.swing.JLabel;
import javax.swing.JList;
import javax.swing.JOptionPane;
import javax.swing.JPanel;
import javax.swing.JScrollPane;
import javax.swing.JSlider;
import javax.swing.JTextArea;
import javax.swing.ListCellRenderer;
import javax.swing.SwingUtilities;
import javax.swing.WindowConstants;
import javax.swing.border.EmptyBorder;
import java.awt.BorderLayout;
import java.awt.Color;
import java.awt.Component;
import java.awt.Cursor;
import java.awt.Dimension;
import java.awt.FlowLayout;
import java.awt.Font;
import java.awt.FontMetrics;
import java.awt.Graphics;
import java.awt.Graphics2D;
import java.awt.GridBagLayout;
import java.awt.event.WindowAdapter;
import java.awt.event.WindowEvent;
import java.time.Instant;
import java.time.LocalTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import static wb.client.Theme.ACCENT;
import static wb.client.Theme.ACCENT_SOFT;
import static wb.client.Theme.BG;
import static wb.client.Theme.CARD;
import static wb.client.Theme.LINE;
import static wb.client.Theme.MUTED;
import static wb.client.Theme.OK;
import static wb.client.Theme.TEXT;
import static wb.client.Theme.font;

/**
 * 主窗口：上面工具栏，中间画布，右边三张卡片（共享状态、在线成员、消息记录），底部连接状态。
 * 网络回调都在网络线程，这里统一用 invokeLater 切回界面线程再改界面。
 */
final class MainFrame extends JFrame implements Connection.Listener {
    private static final DateTimeFormatter TF = DateTimeFormatter.ofPattern("HH:mm:ss");

    private final Connection conn;
    private final String host;
    private final int port;
    private String myName;          // 进入后可以改名
    private String pendingRename;   // 已发出、还没确认的新昵称
    private JLabel meLabel;
    private final BoardCanvas canvas = new BoardCanvas();

    private final Dot boardDot = new Dot();
    private final JLabel boardState = new JLabel("未共享");
    private final JLabel boardTitle = new JLabel("当前没有共享白板");
    private final JLabel boardInfo = new JLabel("任何成员都可以发起共享");
    private final JButton startBtn = new Theme.Btn("发起共享", Theme.Btn.Kind.PRIMARY);
    private final JButton stopBtn = new Theme.Btn("取消共享", Theme.Btn.Kind.DANGER);
    private final DefaultListModel<Map<String, Object>> userModel = new DefaultListModel<>();
    private final JLabel userCount = new JLabel("在线成员");
    private final JTextArea logArea = new JTextArea();
    private final Dot connDot = new Dot();
    private final JLabel connText = new JLabel("正在连接");
    private final JLabel rttText = new JLabel("");

    private String boardId;      // 当前白板 id，null = 没有共享
    private String boardOwner;
    private boolean inBoard;       // 自己是否在当前白板里（普通成员可以退出）
    private long boardStartedAt;

    MainFrame(String host, int port, String name) {
        super("共享白板 - " + name);
        this.host = host;
        this.port = port;
        this.myName = name;
        this.conn = new Connection(host, port, name, this);
        List<java.awt.Image> icons = new ArrayList<>();
        for (int s : new int[]{16, 32, 48, 64}) icons.add(Theme.appIcon(s));
        setIconImages(icons);
        setDefaultCloseOperation(WindowConstants.DO_NOTHING_ON_CLOSE);
        addWindowListener(new WindowAdapter() {
            @Override public void windowClosing(WindowEvent e) {
                conn.close();
                dispose();
                System.exit(0);
            }
        });

        JPanel root = new JPanel(new BorderLayout());
        root.setBackground(BG);
        root.add(buildToolbar(), BorderLayout.NORTH);
        root.add(buildBoardArea(), BorderLayout.CENTER);
        root.add(buildSide(), BorderLayout.EAST);
        root.add(buildStatusBar(), BorderLayout.SOUTH);
        setContentPane(root);

        canvas.setOnLocalOp(op -> {
            if (boardId == null || !conn.send(Proto.msg(Proto.DRAW, "boardId", boardId, "op", op))) {
                log("未连接，这一笔没有发出去");
                canvas.setPlaceholder("连接中断，正在重连…");
            }
        });
        canvas.setOnLive(m -> {
            if (boardId == null) return;
            m.put("type", Proto.LIVE);
            m.put("boardId", boardId);
            conn.send(m);   // 不在线就丢掉，实时消息不需要补发
        });
        canvas.setOnRemove(seqs -> {
            if (boardId != null) conn.send(Proto.msg(Proto.REMOVE, "boardId", boardId, "seqs", seqs));
        });
        startBtn.addActionListener(e -> {
            if (boardId != null) { // 有白板时这个按钮是「退出白板」/「加入白板」
                if (inBoard) leaveBoard();
                else conn.send(Proto.msg(Proto.JOIN));
                return;
            }
            String t = (String) JOptionPane.showInputDialog(this, "给这块白板起个标题：", "发起共享",
                    JOptionPane.PLAIN_MESSAGE, null, null, myName + " 的白板");
            if (t != null) conn.send(Proto.msg(Proto.SHARE_START, "title", t));
        });
        stopBtn.addActionListener(e -> {
            if (boardId == null) return;
            int r = JOptionPane.showConfirmDialog(this, "取消后所有人的白板都会立即清空并关闭，确定吗？",
                    "取消共享", JOptionPane.OK_CANCEL_OPTION, JOptionPane.WARNING_MESSAGE);
            if (r == JOptionPane.OK_OPTION && boardId != null) {
                conn.send(Proto.msg(Proto.SHARE_STOP, "boardId", boardId));
            }
        });
        refreshButtons();
        setMinimumSize(new Dimension(1000, 640));
        setSize(1560, 940);
    }

    void start() {
        conn.start();
    }

    // 供同包的界面冒烟测试使用
    Connection connection() { return conn; }
    BoardCanvas canvas() { return canvas; }

    // ================= 界面构建 =================

    private JComponent buildToolbar() {
        JPanel bar = new JPanel(new BorderLayout());
        bar.setBackground(CARD);
        bar.setBorder(BorderFactory.createCompoundBorder(
                BorderFactory.createMatteBorder(0, 0, 1, 0, LINE), new EmptyBorder(8, 16, 8, 16)));

        JPanel left = row(4);
        JLabel logo = new JLabel("共享白板", new javax.swing.ImageIcon(Theme.appIcon(26)), JLabel.LEFT);
        logo.setIconTextGap(10);
        logo.setFont(font(Font.BOLD, 16));
        logo.setForeground(TEXT);
        left.add(logo);
        left.add(divider());

        ButtonGroup g = new ButtonGroup();
        Object[][] tools = {
                {"画笔", BoardCanvas.Tool.PEN}, {"直线", BoardCanvas.Tool.LINE},
                {"矩形", BoardCanvas.Tool.RECT}, {"圆形", BoardCanvas.Tool.OVAL},
                {"文字", BoardCanvas.Tool.TEXT},
                {"擦笔画", BoardCanvas.Tool.ERASE_STROKE}, {"擦像素", BoardCanvas.Tool.ERASE_PIXEL}};
        for (Object[] t : tools) {
            BoardCanvas.Tool tool = (BoardCanvas.Tool) t[1];
            Theme.ToolBtn b = new Theme.ToolBtn((String) t[0], tool);
            b.addActionListener(e -> canvas.setTool(tool));
            if (tool == BoardCanvas.Tool.ERASE_STROKE) {
                left.add(divider());
                b.setToolTipText("碰到哪一笔就整笔删掉（主持人可删所有人的，其他人只能删自己的）");
            } else if (tool == BoardCanvas.Tool.ERASE_PIXEL) {
                b.setToolTipText("只擦掉划过的那部分（主持人可擦所有人的，其他人只擦得掉自己的）");
            }
            if (tool == BoardCanvas.Tool.PEN) b.setSelected(true);
            g.add(b);
            left.add(b);
        }
        left.add(divider());

        int[] presets = {0x1F2937, 0x4F46E5, 0x0EA5E9, 0x16A34A, 0xF59E0B, 0xDC2626, 0xDB2777};
        List<Swatch> swatches = new ArrayList<>();
        for (int c : presets) {
            Swatch sw = new Swatch(new Color(c), false);
            swatches.add(sw);
            left.add(sw);
        }
        Swatch custom = new Swatch(null, true);
        swatches.add(custom);
        left.add(custom);
        for (Swatch sw : swatches) {
            sw.addActionListener(e -> {
                Color c = sw.color;
                if (sw.custom) {
                    c = JColorChooser.showDialog(this, "选择颜色", canvas.getColor());
                    if (c == null) return;
                    sw.color = c;
                }
                canvas.setColor(c);
                for (Swatch o : swatches) o.selected = (o == sw);
                left.repaint();
            });
        }
        // 默认用自己头像的颜色画，不同人画的线一眼就能分开；想换随时点别的颜色
        custom.color = Theme.avatarColor(myName);
        custom.setToolTipText("我的颜色（点一下可自定义）");
        canvas.setColor(custom.color);
        custom.selected = true;
        left.add(divider());

        JLabel wl = new JLabel("粗细");
        wl.setForeground(MUTED);
        left.add(wl);
        JSlider width = new JSlider(1, 30, 3);
        width.setOpaque(false);
        width.setFocusable(false);
        width.setPreferredSize(new Dimension(110, 28));
        JLabel wv = new JLabel("3 px");
        wv.setPreferredSize(new Dimension(42, 20));
        wv.setForeground(TEXT);
        width.addChangeListener(e -> {
            canvas.setStrokeWidth(width.getValue());
            wv.setText(width.getValue() + " px");
        });
        canvas.setStrokeWidth(3);
        left.add(width);
        left.add(wv);
        bar.add(left, BorderLayout.WEST);

        JLabel tip = new JLabel("<html><div style='text-align:right'>Shift：正方形 / 正圆<br>橡皮大小 = 粗细 × 4</div></html>");
        tip.setForeground(MUTED);
        tip.setFont(font(Font.PLAIN, 12));
        bar.add(tip, BorderLayout.EAST);
        return bar;
    }

    /** 画布放在浅灰底上居中，四周画一圈柔和阴影，像一张纸。 */
    private JComponent buildBoardArea() {
        JPanel holder = new JPanel(new GridBagLayout()) {
            @Override protected void paintComponent(Graphics g0) {
                super.paintComponent(g0);
                Graphics2D g = (Graphics2D) g0.create();
                Theme.aa(g);
                java.awt.Rectangle r = canvas.getBounds();
                for (int i = 1; i <= 8; i++) {
                    g.setColor(new Color(15, 23, 42, 10 - i));
                    g.fillRoundRect(r.x - i, r.y - i + 3, r.width + 2 * i, r.height + 2 * i, 10 + 2 * i, 10 + 2 * i);
                }
                g.dispose();
            }
        };
        holder.setBackground(BG);
        holder.setBorder(new EmptyBorder(18, 18, 18, 18));
        holder.add(canvas);
        JScrollPane sp = new JScrollPane(holder);
        sp.setBorder(BorderFactory.createEmptyBorder());
        sp.getViewport().setBackground(BG);
        sp.getVerticalScrollBar().setUnitIncrement(24);
        sp.getHorizontalScrollBar().setUnitIncrement(24);
        return sp;
    }

    private JComponent buildSide() {
        JPanel side = new JPanel(new BorderLayout(0, 12));
        side.setBackground(BG);
        side.setPreferredSize(new Dimension(310, 0));
        side.setBorder(new EmptyBorder(18, 0, 18, 18));

        // 共享状态
        Theme.Card share = new Theme.Card(null);
        share.setLayout(new BoxLayout(share, BoxLayout.Y_AXIS));
        share.add(cardTitle("共享状态"));
        share.add(Box.createVerticalStrut(10));
        JPanel stateRow = row(6);
        boardDot.color = MUTED;
        stateRow.add(boardDot);
        boardState.setFont(font(Font.BOLD, 12));
        stateRow.add(boardState);
        share.add(left(stateRow));
        share.add(Box.createVerticalStrut(4));
        boardTitle.setFont(font(Font.BOLD, 17));
        boardTitle.setForeground(TEXT);
        share.add(left(boardTitle));
        share.add(Box.createVerticalStrut(4));
        boardInfo.setForeground(MUTED);
        boardInfo.setFont(font(Font.PLAIN, 12));
        share.add(left(boardInfo));
        share.add(Box.createVerticalStrut(12));
        JPanel btns = new JPanel(new java.awt.GridLayout(1, 2, 10, 0));
        btns.setOpaque(false);
        btns.add(startBtn);
        btns.add(stopBtn);
        btns.setMaximumSize(new Dimension(Integer.MAX_VALUE, 40));
        share.add(left(btns));

        // 在线成员
        Theme.Card members = new Theme.Card(new BorderLayout(0, 8));
        members.add(userCount, BorderLayout.NORTH);
        userCount.setFont(font(Font.BOLD, 14));
        userCount.setForeground(TEXT);
        JList<Map<String, Object>> list = new JList<>(userModel);
        list.setCellRenderer(new UserRenderer());
        list.setFocusable(false);
        list.setBackground(CARD);
        list.setFixedCellHeight(42);
        JScrollPane ls = new JScrollPane(list);
        ls.setBorder(BorderFactory.createEmptyBorder());
        ls.setPreferredSize(new Dimension(260, 210));
        members.add(ls, BorderLayout.CENTER);

        JPanel top = new JPanel();
        top.setOpaque(false);
        top.setLayout(new BoxLayout(top, BoxLayout.Y_AXIS));
        share.setAlignmentX(Component.LEFT_ALIGNMENT);
        members.setAlignmentX(Component.LEFT_ALIGNMENT);
        top.add(share);
        top.add(Box.createVerticalStrut(12));
        top.add(members);
        side.add(top, BorderLayout.NORTH);

        // 消息记录
        Theme.Card logCard = new Theme.Card(new BorderLayout(0, 8));
        logCard.add(cardTitle("消息记录"), BorderLayout.NORTH);
        logArea.setEditable(false);
        logArea.setLineWrap(true);
        logArea.setWrapStyleWord(false);
        logArea.setFont(font(Font.PLAIN, 12));
        logArea.setForeground(new Color(0x4B5563));
        logArea.setBackground(CARD);
        logArea.setBorder(null);
        JScrollPane lg = new JScrollPane(logArea);
        lg.setBorder(BorderFactory.createEmptyBorder());
        logCard.add(lg, BorderLayout.CENTER);
        side.add(logCard, BorderLayout.CENTER);
        return side;
    }

    private JComponent buildStatusBar() {
        JPanel p = new JPanel(new BorderLayout());
        p.setBackground(CARD);
        p.setBorder(BorderFactory.createCompoundBorder(
                BorderFactory.createMatteBorder(1, 0, 0, 0, LINE), new EmptyBorder(6, 16, 6, 16)));
        JPanel l = row(8);
        l.add(connDot);
        connText.setForeground(TEXT);
        l.add(connText);
        rttText.setForeground(MUTED);
        l.add(rttText);
        p.add(l, BorderLayout.WEST);
        JLabel me = new JLabel() {
            @Override protected void paintComponent(Graphics g0) {
                Theme.avatar((Graphics2D) g0, myName, 0, (getHeight() - 22) / 2, 22);
                super.paintComponent(g0);
            }

            @Override public Dimension getPreferredSize() { // 至少比头像高，避免上下被截掉
                Dimension d = super.getPreferredSize();
                return new Dimension(d.width, Math.max(d.height, 26));
            }
        };
        meLabel = me;
        updateMeLabel();
        me.setBorder(new EmptyBorder(0, 30, 0, 0));
        me.setForeground(MUTED);
        me.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
        me.setToolTipText("点击修改昵称");
        me.addMouseListener(new java.awt.event.MouseAdapter() {
            @Override public void mouseClicked(java.awt.event.MouseEvent e) { askRename(); }
        });
        p.add(me, BorderLayout.EAST);
        return p;
    }

    private void updateMeLabel() {
        meLabel.setText("<html>" + esc(myName) + " &nbsp;<font color='#4F46E5'>改名</font> &nbsp; "
                + host + ":" + port + "</html>");
    }

    private static String esc(String s) {
        return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;");
    }

    /** 进入后改昵称：发 RENAME，服务器广播 RENAMED 后才真正生效。 */
    private void askRename() {
        Object r = JOptionPane.showInputDialog(this, "新昵称（1～16 个字）：", "修改昵称",
                JOptionPane.PLAIN_MESSAGE, null, null, myName);
        if (r == null) return;
        String n = r.toString().replaceAll("\\p{Cntrl}", "").trim();
        if (n.equals(myName)) return;
        if (n.isEmpty() || n.length() > 16) {
            JOptionPane.showMessageDialog(this, "昵称需要 1～16 个字", "修改昵称", JOptionPane.WARNING_MESSAGE);
            return;
        }
        if (!conn.send(Proto.msg(Proto.RENAME, "name", n))) {
            JOptionPane.showMessageDialog(this, "还没连上服务器，稍后再试", "修改昵称", JOptionPane.WARNING_MESSAGE);
            return;
        }
        pendingRename = n;
    }

    private static JPanel row(int gap) {
        JPanel p = new JPanel(new FlowLayout(FlowLayout.LEFT, gap, 0));
        p.setOpaque(false);
        return p;
    }

    private static JComponent divider() {
        JPanel d = new JPanel() {
            @Override protected void paintComponent(Graphics g) {
                g.setColor(LINE);
                g.fillRect(getWidth() / 2, 4, 1, getHeight() - 8);
            }
        };
        d.setOpaque(false);
        d.setPreferredSize(new Dimension(21, 30));
        return d;
    }

    private static JLabel cardTitle(String s) {
        JLabel l = new JLabel(s);
        l.setFont(font(Font.BOLD, 14));
        l.setForeground(TEXT);
        l.setAlignmentX(Component.LEFT_ALIGNMENT);
        return l;
    }

    private static JComponent left(JComponent c) {
        c.setAlignmentX(Component.LEFT_ALIGNMENT);
        return c;
    }

    /** 小圆点（共享状态、连接状态）。 */
    private static final class Dot extends JComponent {
        Color color = MUTED;

        Dot() { setPreferredSize(new Dimension(10, 18)); }

        @Override protected void paintComponent(Graphics g0) {
            Graphics2D g = (Graphics2D) g0;
            Theme.aa(g);
            int y = (getHeight() - 8) / 2;
            g.setColor(new Color(color.getRed(), color.getGreen(), color.getBlue(), 50));
            g.fillOval(0, y - 1, 10, 10);
            g.setColor(color);
            g.fillOval(1, y, 8, 8);
        }

        void set(Color c) {
            color = c;
            repaint();
        }
    }

    /** 颜色块：圆形，选中时外面一圈描边；custom 为"自定义颜色"。 */
    private static final class Swatch extends JButton {
        Color color;
        final boolean custom;
        boolean selected;

        Swatch(Color c, boolean custom) {
            this.color = c;
            this.custom = custom;
            setPreferredSize(new Dimension(26, 26));
            setContentAreaFilled(false);
            setBorderPainted(false);
            setFocusPainted(false);
            setOpaque(false);
            setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
            setToolTipText(custom ? "自定义颜色" : null);
        }

        @Override protected void paintComponent(Graphics g0) {
            Graphics2D g = (Graphics2D) g0.create();
            Theme.aa(g);
            int d = 18, x = (getWidth() - d) / 2, y = (getHeight() - d) / 2;
            if (custom && color == null) {
                float[] f = {0f, 0.17f, 0.33f, 0.5f, 0.67f, 0.83f, 1f};
                Color[] cs = {Color.RED, Color.ORANGE, Color.YELLOW, Color.GREEN, Color.CYAN, Color.BLUE, Color.MAGENTA};
                g.setPaint(new java.awt.LinearGradientPaint(x, y, x + d, y + d, f, cs));
            } else {
                g.setColor(color);
            }
            g.fillOval(x, y, d, d);
            if (selected) {
                g.setColor(ACCENT);
                g.setStroke(new java.awt.BasicStroke(2f));
                g.drawOval(x - 3, y - 3, d + 6, d + 6);
            }
            g.dispose();
        }
    }

    /** 在线成员列表的每一行：头像 + 昵称 + 标签（我 / 发起者 / 参与中）。 */
    private final class UserRenderer extends JPanel implements ListCellRenderer<Map<String, Object>> {
        private final JLabel name = new JLabel();
        private String who = "";
        private String tag = "";
        private boolean tagStrong;

        UserRenderer() {
            super(new BorderLayout());
            setBorder(new EmptyBorder(0, 40, 0, 4));
            add(name, BorderLayout.CENTER);
            name.setForeground(TEXT);
            setBackground(CARD);
        }

        @Override
        public Component getListCellRendererComponent(JList<? extends Map<String, Object>> l,
                                                      Map<String, Object> u, int idx, boolean sel, boolean focus) {
            who = Proto.str(u, "name");
            boolean me = myName.equals(who);
            boolean owner = Boolean.TRUE.equals(u.get("owner"));
            boolean inBoard = Boolean.TRUE.equals(u.get("inBoard"));
            name.setText(me ? who + "（我）" : who);
            name.setFont(font(me ? Font.BOLD : Font.PLAIN, 13));
            tag = owner ? "主持人" : inBoard ? "参与中" : "在线";
            tagStrong = owner;
            return this;
        }

        @Override protected void paintComponent(Graphics g0) {
            super.paintComponent(g0);
            Graphics2D g = (Graphics2D) g0;
            Theme.avatar(g, who, 2, (getHeight() - 28) / 2, 28);
            g.setFont(font(Font.PLAIN, 11));
            FontMetrics fm = g.getFontMetrics();
            int tw = fm.stringWidth(tag) + 16, th = 20;
            int tx = getWidth() - tw - 4, ty = (getHeight() - th) / 2;
            g.setColor(tagStrong ? ACCENT_SOFT : new Color(0xF3F4F6));
            g.fillRoundRect(tx, ty, tw, th, th, th);
            g.setColor(tagStrong ? ACCENT : MUTED);
            g.drawString(tag, tx + 8, ty + (th - fm.getHeight()) / 2 + fm.getAscent());
        }
    }

    // ================= 网络回调 =================

    @Override
    public void onMessage(Map<String, Object> m) {
        SwingUtilities.invokeLater(() -> handle(m));
    }

    @Override
    public void onState(Connection.State st, String info) {
        SwingUtilities.invokeLater(() -> {
            switch (st) {
                case ONLINE:
                    connDot.set(OK);
                    canvas.setPlaceholder(null);
                    break;
                case CONNECTING:
                    connDot.set(Theme.WARN);
                    canvas.setPlaceholder("正在连接服务器…");
                    break;
                case RECONNECTING:
                    connDot.set(Theme.WARN);
                    rttText.setText("");
                    canvas.setPlaceholder("连接中断，正在重连…（恢复后自动同步白板内容）");
                    break;
                default:
                    connDot.set(Theme.DANGER);
                    rttText.setText("");
                    canvas.setPlaceholder("已断开连接");
            }
            connText.setText(info);
            if (st != Connection.State.ONLINE) {
                log(info);
                // 掉线期间不知道别人的状态，不显示过期的在线列表；重连后服务器会重新下发
                userModel.clear();
                userCount.setText("在线成员（未连接）");
            }
            refreshButtons();
        });
    }

    private void handle(Map<String, Object> m) {
        String type = Proto.str(m, "type");
        switch (type) {
            case Proto.WELCOME: {
                setUsers(Proto.list(m, "users"));
                Map<String, Object> b = Proto.obj(m, "board");
                if (b != null) {
                    openBoard(b);
                    log("已同步白板「" + Proto.str(b, "title") + "」，共 " + canvas.getOpCount() + " 笔");
                } else {
                    setNoBoard("当前没有共享白板");
                }
                log("登录成功，在线 " + userModel.size() + " 人");
                break;
            }
            case Proto.USERS: {
                setUsers(Proto.list(m, "users"));
                Map<String, Object> b = Proto.obj(m, "board");
                String newOwner = b == null ? null : Proto.str(b, "owner");
                if (boardId != null && b != null && boardId.equals(Proto.str(b, "id"))
                        && newOwner != null && !newOwner.equals(boardOwner)) { // 主持人换人了
                    boardOwner = newOwner;
                    canvas.setRoles(myName, boardOwner);
                    updateBoardInfo();
                    refreshButtons();
                    if (isHost()) log("你现在是主持人，可以擦所有人的内容");
                }
                break;
            }
            case Proto.BOARD_STARTED:
                openBoard(Proto.obj(m, "board"));
                break;
            case Proto.BOARD_STOPPED:
                if (Proto.str(m, "boardId").equals(boardId)) {
                    setNoBoard(Proto.str(m, "by") + " 取消了共享，白板已关闭");
                }
                break;
            case Proto.OP:
                if (Proto.str(m, "boardId").equals(boardId)) {
                    canvas.applyRemote(Proto.obj(m, "op"), true);
                    updateBoardInfo();
                }
                break;
            case Proto.LIVE:
                if (Proto.str(m, "boardId").equals(boardId)) canvas.applyLive(m);
                break;
            case Proto.REMOVED:
                if (Proto.str(m, "boardId").equals(boardId)) {
                    canvas.removeOps(Proto.list(m, "seqs"));
                    updateBoardInfo();
                }
                break;
            case Proto.RENAMED: {
                String from = Proto.str(m, "from"), to = Proto.str(m, "to");
                if (from == null || to == null) break;
                canvas.renameAuthor(from, to);
                if (from.equals(boardOwner)) boardOwner = to;
                if (from.equals(myName)) {
                    myName = to;
                    pendingRename = null;
                    conn.setName(to);
                    ClientMain.rememberName(to);
                    setTitle("共享白板 - " + to);
                    updateMeLabel();
                }
                canvas.setRoles(myName, boardOwner);
                updateBoardInfo();
                refreshButtons();
                break;
            }
            case Proto.NOTICE:
                log(Proto.str(m, "text"));
                break;
            case Proto.PONG: {
                long t = Proto.num(m, "t", 0);
                if (t > 0) rttText.setText("延迟 " + (System.currentTimeMillis() - t) + " ms");
                break;
            }
            case Proto.ERROR:
                onError(m);
                break;
            default:
        }
    }

    private void onError(Map<String, Object> m) {
        String code = Proto.str(m, "code");
        String text = Proto.str(m, "text");
        log("提示：" + text);
        if (Proto.E_NAME_TAKEN.equals(code)) {
            // 昵称被占用：忘掉记住的昵称，重新问一个，再用新昵称打开
            ClientMain.forgetName();
            String n = ClientMain.askName(text + "，换一个吧");
            dispose();
            if (n == null) System.exit(0);
            ClientMain.openMain(host, port, n, -1, -1, 0, 0);
        } else if (pendingRename != null && text != null && text.startsWith("昵称")) {
            pendingRename = null;
            JOptionPane.showMessageDialog(this, text, "改名失败", JOptionPane.WARNING_MESSAGE);
        } else if (Proto.E_BOARD_EXISTS.equals(code)) {
            JOptionPane.showMessageDialog(this, text, "无法发起", JOptionPane.INFORMATION_MESSAGE);
        }
    }

    private void openBoard(Map<String, Object> b) {
        boardId = Proto.str(b, "id");
        boardOwner = Proto.str(b, "owner");
        boardStartedAt = Proto.num(b, "startedAt", System.currentTimeMillis());
        boardDot.set(OK);
        boardState.setText("共享中");
        boardState.setForeground(OK);
        boardTitle.setText(Proto.str(b, "title"));
        canvas.setRoles(myName, boardOwner);
        canvas.openBoard(Proto.list(b, "ops"));
        inBoard = true;
        updateBoardInfo();
        refreshButtons();
    }

    private boolean isHost() {
        return boardOwner != null && boardOwner.equals(myName);
    }

    /** 普通成员退出白板：本地清空画布，白板对其他人继续；可以随时「加入白板」回来。 */
    private void leaveBoard() {
        if (!conn.send(Proto.msg(Proto.LEAVE, "boardId", boardId))) return;
        inBoard = false;
        boardState.setText("共享中 · 你已退出");
        canvas.closeBoard("你已退出白板，点右侧「加入白板」可以回来");
        refreshButtons();
    }

    private void setNoBoard(String text) {
        boardId = null;
        boardOwner = null;
        inBoard = false;
        boardDot.set(MUTED);
        boardState.setText("未共享");
        boardState.setForeground(MUTED);
        boardTitle.setText("当前没有共享白板");
        boardInfo.setText("任何成员都可以发起共享");
        canvas.closeBoard(text);
        refreshButtons();
    }

    private void updateBoardInfo() {
        if (boardId == null) return;
        String t = LocalTime.ofInstant(Instant.ofEpochMilli(boardStartedAt), ZoneId.systemDefault()).format(TF);
        boardInfo.setText(boardOwner + " 发起 · " + t + " 开始 · " + canvas.getOpCount() + " 笔");
    }

    private void setUsers(List<Object> users) {
        userModel.clear();
        java.util.Set<String> names = new java.util.HashSet<>();
        for (Object o : users) {
            if (o instanceof Map) {
                @SuppressWarnings("unchecked")
                Map<String, Object> u = (Map<String, Object>) o;
                userModel.addElement(u);
                names.add(Proto.str(u, "name"));
            }
        }
        canvas.keepUsers(names);
        userCount.setText("在线成员 · " + userModel.size() + " 人");
    }

    private void refreshButtons() {
        boolean on = conn.isOnline();
        boolean host = boardId != null && isHost();
        // 左键：没有白板时「发起共享」；有白板时普通成员「退出白板」/「加入白板」（主持人不能退出，置灰）
        // 右键：「取消共享」，题目要求所有参与者都能取消
        startBtn.setText(boardId == null ? "发起共享" : inBoard ? "退出白板" : "加入白板");
        startBtn.setEnabled(on && (boardId == null || !host));
        startBtn.setToolTipText(boardId != null && inBoard && !host ? "只是自己离开，白板对其他人继续" : null);
        stopBtn.setText("取消共享");
        stopBtn.setEnabled(on && boardId != null);
        stopBtn.setToolTipText(boardId != null ? "关闭这块白板，所有人的画布立即清空" : null);
    }

    private void log(String s) {
        logArea.append(LocalTime.now().format(TF) + "  " + s + "\n");
        logArea.setCaretPosition(logArea.getDocument().getLength());
    }
}
