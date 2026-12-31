package wb.client;

import wb.common.Proto;

import javax.swing.BorderFactory;
import javax.swing.Box;
import javax.swing.BoxLayout;
import javax.swing.ImageIcon;
import javax.swing.JComponent;
import javax.swing.JDialog;
import javax.swing.JLabel;
import javax.swing.JPanel;
import javax.swing.JTextField;
import javax.swing.SwingUtilities;
import java.awt.Component;
import java.awt.Dimension;
import java.awt.Font;
import java.util.prefs.Preferences;

/**
 * 客户端入口。双击运行即可：服务器地址已内置，第一次运行只问昵称，之后自动用记住的昵称登录。
 * 也可带参数（便于一台电脑多开测试）：
 *   java -jar whiteboard.jar --name 张三 [--host 127.0.0.1 --port 9527 --x 0 --y 0 --w 1000 --h 700]
 */
public final class ClientMain {
    /** 验收用的公网服务器。换服务器只改这里，或运行时加 --host。 */
    static final String DEFAULT_HOST = "47.108.167.0";

    private static final Preferences PREF = Preferences.userNodeForPackage(ClientMain.class);
    private static final String KEY_NAME = "nickname";

    public static void main(String[] args) {
        String host = arg(args, "--host", DEFAULT_HOST);
        int port = Integer.parseInt(arg(args, "--port", String.valueOf(Proto.DEFAULT_PORT)));
        String name = arg(args, "--name", null);
        int x = Integer.parseInt(arg(args, "--x", "-1"));
        int y = Integer.parseInt(arg(args, "--y", "-1"));
        int w = Integer.parseInt(arg(args, "--w", "0"));
        int h = Integer.parseInt(arg(args, "--h", "0"));

        SwingUtilities.invokeLater(() -> {
            Theme.install();
            String n = name;
            if (n == null) n = PREF.get(KEY_NAME, null);       // 之前登录过，直接用
            if (n == null) n = askName(null);                    // 第一次运行
            if (n == null) System.exit(0);
            openMain(host, port, n, x, y, w, h);
        });
    }

    static void openMain(String host, int port, String name, int x, int y, int w, int h) {
        MainFrame f = new MainFrame(host, port, name);
        if (w > 0 && h > 0) f.setSize(w, h);
        if (x >= 0 && y >= 0) f.setLocation(x, y);
        else f.setLocationRelativeTo(null);
        f.setVisible(true);
        f.start();
    }

    static void forgetName() {
        PREF.remove(KEY_NAME);
    }

    /** 进入后改名成功时记住新昵称，下次打开直接用。 */
    static void rememberName(String n) {
        if (Boolean.getBoolean("wb.test")) return; // 自动测试里改名不能覆盖本机真实用户记住的昵称
        PREF.put(KEY_NAME, n);
    }

    /** 弹出昵称框；确定后记住昵称并返回，关掉窗口返回 null。hint 不为空时显示在输入框下方（红字）。 */
    static String askName(String hint) {
        JDialog d = new JDialog((java.awt.Frame) null, "共享白板", true);
        d.setIconImages(java.util.List.of(Theme.appIcon(16), Theme.appIcon(32), Theme.appIcon(48)));
        String[] result = new String[1];

        JPanel p = new JPanel();
        p.setLayout(new BoxLayout(p, BoxLayout.Y_AXIS));
        p.setBackground(Theme.CARD);
        p.setBorder(BorderFactory.createEmptyBorder(28, 32, 26, 32));

        JLabel logo = new JLabel(new ImageIcon(Theme.appIcon(48)));
        p.add(left(logo));
        p.add(Box.createVerticalStrut(16));
        JLabel title = new JLabel("欢迎使用共享白板");
        title.setFont(Theme.font(Font.BOLD, 20));
        title.setForeground(Theme.TEXT);
        p.add(left(title));
        p.add(Box.createVerticalStrut(6));
        JLabel sub = new JLabel("起一个昵称，方便大家认出你。之后打开会自动登录。");
        sub.setForeground(Theme.MUTED);
        p.add(left(sub));
        p.add(Box.createVerticalStrut(20));

        JTextField field = new JTextField(PREF.get(KEY_NAME, ""));
        field.setFont(Theme.font(Font.PLAIN, 15));
        field.setBorder(new Theme.RoundBorder(Theme.LINE));
        field.setMaximumSize(new Dimension(Integer.MAX_VALUE, 44));
        field.setPreferredSize(new Dimension(340, 44));
        p.add(left(field));
        p.add(Box.createVerticalStrut(6));
        JLabel err = new JLabel(hint == null ? " " : hint);
        err.setForeground(Theme.DANGER);
        err.setFont(Theme.font(Font.PLAIN, 12));
        p.add(left(err));
        p.add(Box.createVerticalStrut(10));

        Theme.Btn ok = new Theme.Btn("进入白板", Theme.Btn.Kind.PRIMARY);
        ok.setMaximumSize(new Dimension(Integer.MAX_VALUE, 42));
        p.add(left(ok));
        p.add(Box.createVerticalStrut(14));
        JLabel srv = new JLabel("服务器 " + DEFAULT_HOST + ":" + Proto.DEFAULT_PORT);
        srv.setForeground(new java.awt.Color(0xA1A7B3));
        srv.setFont(Theme.font(Font.PLAIN, 11));
        p.add(left(srv));

        Runnable submit = () -> {
            String n = field.getText().replaceAll("\\p{Cntrl}", "").trim();
            if (n.isEmpty() || n.length() > 16) {
                err.setText("昵称需要 1～16 个字");
                field.setBorder(new Theme.RoundBorder(Theme.DANGER));
                return;
            }
            PREF.put(KEY_NAME, n);
            result[0] = n;
            d.dispose();
        };
        ok.addActionListener(e -> submit.run());
        field.addActionListener(e -> submit.run());   // 回车也能提交

        d.setContentPane(p);
        d.pack();
        d.setResizable(false);
        d.setLocationRelativeTo(null);
        d.setVisible(true);   // 模态，关闭后才往下走
        return result[0];
    }

    private static JComponent left(JComponent c) {
        c.setAlignmentX(Component.LEFT_ALIGNMENT);
        return c;
    }

    private static String arg(String[] a, String k, String def) {
        for (int i = 0; i + 1 < a.length; i++) if (a[i].equals(k)) return a[i + 1];
        return def;
    }
}
