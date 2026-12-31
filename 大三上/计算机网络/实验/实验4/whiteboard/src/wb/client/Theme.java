package wb.client;

import javax.swing.JButton;
import javax.swing.JPanel;
import javax.swing.JToggleButton;
import javax.swing.UIManager;
import javax.swing.border.AbstractBorder;
import javax.swing.border.EmptyBorder;
import javax.swing.plaf.FontUIResource;
import java.awt.BasicStroke;
import java.awt.Color;
import java.awt.Component;
import java.awt.Cursor;
import java.awt.Font;
import java.awt.FontMetrics;
import java.awt.Graphics;
import java.awt.Graphics2D;
import java.awt.GraphicsEnvironment;
import java.awt.Insets;
import java.awt.LayoutManager;
import java.awt.RenderingHints;
import java.awt.geom.Path2D;
import java.awt.image.BufferedImage;
import java.util.Arrays;
import java.util.Enumeration;
import java.util.List;

/** 界面配色、字体和几个自绘组件（圆角卡片、按钮、工具按钮），只依赖 JDK 自带的 Swing。 */
final class Theme {
    private Theme() {}

    static final Color BG = new Color(0xF1F3F7);
    static final Color CARD = Color.WHITE;
    static final Color LINE = new Color(0xE3E6EC);
    static final Color TEXT = new Color(0x1F2937);
    static final Color MUTED = new Color(0x6B7280);
    static final Color ACCENT = new Color(0x4F46E5);
    static final Color ACCENT_DARK = new Color(0x4338CA);
    static final Color ACCENT_SOFT = new Color(0xEEF0FF);
    static final Color OK = new Color(0x16A34A);
    static final Color WARN = new Color(0xF59E0B);
    static final Color DANGER = new Color(0xDC2626);
    static final Color HOVER = new Color(0xF3F4F6);

    static final String FONT = pickFont();

    private static String pickFont() {
        List<String> have = Arrays.asList(GraphicsEnvironment.getLocalGraphicsEnvironment().getAvailableFontFamilyNames());
        for (String f : new String[]{"Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC"}) {
            if (have.contains(f)) return f;
        }
        return Font.SANS_SERIF;
    }

    static Font font(int style, float size) {
        return new Font(FONT, style, Math.round(size));
    }

    /** 把所有 Swing 默认字体换成雅黑（对话框、颜色选择器也跟着变）。 */
    static void install() {
        try {
            UIManager.setLookAndFeel(UIManager.getSystemLookAndFeelClassName());
        } catch (Exception ignored) {
        }
        Enumeration<Object> keys = UIManager.getDefaults().keys();
        while (keys.hasMoreElements()) {
            Object k = keys.nextElement();
            if (UIManager.get(k) instanceof FontUIResource) {
                UIManager.put(k, new FontUIResource(FONT, Font.PLAIN, 13));
            }
        }
    }

    static void aa(Graphics2D g) {
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_LCD_HRGB);
        g.setRenderingHint(RenderingHints.KEY_STROKE_CONTROL, RenderingHints.VALUE_STROKE_PURE);
    }

    private static final int[] AVATAR = {0x4F46E5, 0x0EA5E9, 0x16A34A, 0xF59E0B, 0xDB2777, 0x7C3AED, 0x0D9488, 0xEA580C};

    /** 按昵称固定分配头像颜色，同一个人在所有窗口里颜色一样。 */
    static Color avatarColor(String name) {
        return new Color(AVATAR[Math.floorMod(name == null ? 0 : name.hashCode(), AVATAR.length)]);
    }

    static void avatar(Graphics2D g, String name, int x, int y, int d) {
        aa(g);
        g.setColor(avatarColor(name));
        g.fillOval(x, y, d, d);
        String s = name == null || name.isEmpty() ? "?" : name.substring(0, name.offsetByCodePoints(0, 1));
        g.setColor(Color.WHITE);
        g.setFont(font(Font.BOLD, d * 0.48f));
        FontMetrics fm = g.getFontMetrics();
        g.drawString(s, x + (d - fm.stringWidth(s)) / 2, y + (d - fm.getHeight()) / 2 + fm.getAscent());
    }

    /** 应用图标：靛蓝圆角方块 + 白色笔迹。 */
    static BufferedImage appIcon(int size) {
        BufferedImage img = new BufferedImage(size, size, BufferedImage.TYPE_INT_ARGB);
        Graphics2D g = img.createGraphics();
        aa(g);
        g.setColor(ACCENT);
        g.fillRoundRect(0, 0, size, size, size * 2 / 5, size * 2 / 5);
        g.setColor(Color.WHITE);
        g.setStroke(new BasicStroke(size / 10f, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND));
        Path2D p = new Path2D.Float();
        p.moveTo(size * 0.2, size * 0.66);
        p.curveTo(size * 0.38, size * 0.22, size * 0.52, size * 0.9, size * 0.8, size * 0.34);
        g.draw(p);
        g.dispose();
        return img;
    }

    static void toolIcon(Graphics2D g, BoardCanvas.Tool t, int x, int y, Color c) {
        g.setColor(c);
        g.setStroke(new BasicStroke(1.8f, BasicStroke.CAP_ROUND, BasicStroke.JOIN_ROUND));
        switch (t) {
            case PEN: {
                Path2D p = new Path2D.Float();
                p.moveTo(x + 1, y + 12);
                p.curveTo(x + 5, y + 1, x + 9, y + 17, x + 15, y + 4);
                g.draw(p);
                break;
            }
            case LINE: g.drawLine(x + 2, y + 14, x + 14, y + 2); break;
            case RECT: g.drawRoundRect(x + 1, y + 3, 14, 10, 3, 3); break;
            case OVAL: g.drawOval(x + 1, y + 2, 14, 12); break;
            case ERASE_STROKE: { // 一道线被划掉
                Path2D p = new Path2D.Float();
                p.moveTo(x + 1, y + 11);
                p.curveTo(x + 5, y + 3, x + 9, y + 15, x + 15, y + 6);
                g.draw(p);
                g.setColor(DANGER);
                g.drawLine(x + 3, y + 2, x + 13, y + 14);
                break;
            }
            case ERASE_PIXEL: { // 斜放的橡皮
                java.awt.geom.AffineTransform old = g.getTransform();
                g.rotate(Math.toRadians(-40), x + 8, y + 8);
                g.drawRoundRect(x + 1, y + 4, 14, 8, 3, 3);
                g.fillRoundRect(x + 1, y + 4, 6, 8, 3, 3);
                g.setTransform(old);
                break;
            }
            default:
                g.setFont(font(Font.BOLD, 15));
                g.drawString("T", x + 4, y + 14);
        }
    }

    /** 白色圆角卡片。 */
    static class Card extends JPanel {
        Card(LayoutManager lm) {
            super(lm);
            setOpaque(false);
            setBorder(new EmptyBorder(14, 16, 14, 16));
        }

        @Override protected void paintComponent(Graphics g0) {
            Graphics2D g = (Graphics2D) g0.create();
            aa(g);
            g.setColor(CARD);
            g.fillRoundRect(0, 0, getWidth() - 1, getHeight() - 1, 16, 16);
            g.setColor(LINE);
            g.drawRoundRect(0, 0, getWidth() - 1, getHeight() - 1, 16, 16);
            g.dispose();
        }
    }

    /** 圆角按钮：PRIMARY 实心靛蓝，DANGER 红色描边，GHOST 灰色描边。文字自己画，避免系统外观干扰。 */
    static final class Btn extends JButton {
        enum Kind { PRIMARY, DANGER, GHOST }
        private final Kind kind;

        Btn(String text, Kind kind) {
            super(text);
            this.kind = kind;
            setContentAreaFilled(false);
            setBorderPainted(false);
            setFocusPainted(false);
            setOpaque(false);
            setRolloverEnabled(true);
            setFont(font(Font.BOLD, 13));
            setBorder(new EmptyBorder(9, 18, 9, 18));
            setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
        }

        @Override protected void paintComponent(Graphics g0) {
            Graphics2D g = (Graphics2D) g0.create();
            aa(g);
            boolean on = isEnabled(), hover = on && getModel().isRollover(), down = on && getModel().isPressed();
            Color fill, stroke, text;
            if (!on) {
                fill = new Color(0xF3F4F6); stroke = fill; text = new Color(0xA1A7B3);
            } else if (kind == Kind.PRIMARY) {
                fill = down ? ACCENT_DARK.darker() : hover ? ACCENT_DARK : ACCENT; stroke = fill; text = Color.WHITE;
            } else if (kind == Kind.DANGER) {
                fill = hover ? new Color(0xFEF2F2) : CARD; stroke = new Color(0xFCA5A5); text = DANGER;
            } else {
                fill = hover ? HOVER : CARD; stroke = LINE; text = TEXT;
            }
            int w = getWidth() - 1, h = getHeight() - 1;
            g.setColor(fill);
            g.fillRoundRect(0, 0, w, h, 12, 12);
            g.setColor(stroke);
            g.drawRoundRect(0, 0, w, h, 12, 12);
            g.setFont(getFont());
            g.setColor(text);
            FontMetrics fm = g.getFontMetrics();
            String s = getText();
            g.drawString(s, (getWidth() - fm.stringWidth(s)) / 2, (getHeight() - fm.getHeight()) / 2 + fm.getAscent());
            g.dispose();
        }
    }

    /** 工具栏上的工具按钮：图标 + 文字，选中时实心靛蓝。 */
    static final class ToolBtn extends JToggleButton {
        private final BoardCanvas.Tool tool;

        ToolBtn(String text, BoardCanvas.Tool tool) {
            super(text);
            this.tool = tool;
            setContentAreaFilled(false);
            setBorderPainted(false);
            setFocusPainted(false);
            setOpaque(false);
            setRolloverEnabled(true);
            setFont(font(Font.PLAIN, 13));
            setBorder(new EmptyBorder(7, 36, 7, 14));
            setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR));
        }

        @Override protected void paintComponent(Graphics g0) {
            Graphics2D g = (Graphics2D) g0.create();
            aa(g);
            boolean sel = isSelected();
            if (sel || getModel().isRollover()) {
                g.setColor(sel ? ACCENT : HOVER);
                g.fillRoundRect(0, 0, getWidth(), getHeight(), 12, 12);
            }
            Color c = sel ? Color.WHITE : TEXT;
            toolIcon(g, tool, 13, (getHeight() - 16) / 2, c);
            g.setFont(getFont());
            g.setColor(c);
            FontMetrics fm = g.getFontMetrics();
            g.drawString(getText(), 36, (getHeight() - fm.getHeight()) / 2 + fm.getAscent());
            g.dispose();
        }
    }

    /** 输入框的圆角边框。 */
    static final class RoundBorder extends AbstractBorder {
        private final Color color;

        RoundBorder(Color color) { this.color = color; }

        @Override public void paintBorder(Component c, Graphics g0, int x, int y, int w, int h) {
            Graphics2D g = (Graphics2D) g0.create();
            aa(g);
            g.setColor(color);
            g.drawRoundRect(x, y, w - 1, h - 1, 12, 12);
            g.dispose();
        }

        @Override public Insets getBorderInsets(Component c) { return new Insets(9, 12, 9, 12); }
    }
}
