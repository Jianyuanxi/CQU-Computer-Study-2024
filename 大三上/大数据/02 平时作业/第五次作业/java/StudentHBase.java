import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

import org.apache.hadoop.conf.Configuration;
import org.apache.hadoop.hbase.Cell;
import org.apache.hadoop.hbase.CellUtil;
import org.apache.hadoop.hbase.CompareOperator;
import org.apache.hadoop.hbase.HBaseConfiguration;
import org.apache.hadoop.hbase.NamespaceDescriptor;
import org.apache.hadoop.hbase.NamespaceExistException;
import org.apache.hadoop.hbase.TableName;
import org.apache.hadoop.hbase.client.Admin;
import org.apache.hadoop.hbase.client.ColumnFamilyDescriptorBuilder;
import org.apache.hadoop.hbase.client.Connection;
import org.apache.hadoop.hbase.client.ConnectionFactory;
import org.apache.hadoop.hbase.client.Delete;
import org.apache.hadoop.hbase.client.Get;
import org.apache.hadoop.hbase.client.Put;
import org.apache.hadoop.hbase.client.Result;
import org.apache.hadoop.hbase.client.ResultScanner;
import org.apache.hadoop.hbase.client.Scan;
import org.apache.hadoop.hbase.client.Table;
import org.apache.hadoop.hbase.client.TableDescriptorBuilder;
import org.apache.hadoop.hbase.filter.BinaryComparator;
import org.apache.hadoop.hbase.filter.FilterList;
import org.apache.hadoop.hbase.filter.PageFilter;
import org.apache.hadoop.hbase.filter.PrefixFilter;
import org.apache.hadoop.hbase.filter.SingleColumnValueFilter;
import org.apache.hadoop.hbase.util.Bytes;

/**
 * 用 HBase Java API 管理学生信息表 school:student_api。
 * 行键：学号；列族 info（基本信息，保留 3 个版本）、score（各科成绩，3 位补零以便按字节比较）。
 */
public class StudentHBase {

    static final TableName TABLE = TableName.valueOf("school:student_api");
    static final byte[] INFO = Bytes.toBytes("info");
    static final byte[] SCORE = Bytes.toBytes("score");

    static final String[][] STUDENTS = {
        // 学号, 姓名, 性别, 年龄, 班级, 大数据, Java
        {"20241001", "Zhang San", "M", "20", "CS2401", "092", "085"},
        {"20241002", "Li Si", "F", "21", "CS2401", "078", "090"},
        {"20241003", "Wang Wu", "M", "20", "CS2402", "088", "067"},
        {"20241004", "Zhao Liu", "F", "19", "CS2402", "095", "091"},
        {"20242001", "Sun Qi", "M", "21", "SE2401", "081", "076"},
        {"20242002", "Zhou Ba", "F", "20", "SE2401", "069", "088"},
    };

    public static void main(String[] args) throws IOException {
        Configuration conf = HBaseConfiguration.create();
        conf.set("hbase.zookeeper.quorum", "localhost");
        conf.set("hbase.zookeeper.property.clientPort", "2181");
        // Connection 是重量级对象，整个程序共用一个；Admin、Table 是轻量对象，用完即关
        try (Connection conn = ConnectionFactory.createConnection(conf);
             Admin admin = conn.getAdmin()) {
            createTable(admin);
            try (Table table = conn.getTable(TABLE)) {
                batchPut(table);
                getRow(table, "20241001");
                getColumn(table, "20241002", SCORE, "bigdata");
                scanAll(table);
                scanRange(table, "20241002", "20241004");
                scanPrefix(table, "202420");
                filterScore(table, 85);
                page(table, 2);
                updateAndVersions(table, "20241001");
                deleteColumn(table, "20241003", INFO, "age");
                deleteRow(table, "20242002");
                count(table);
            }
            title("表结构");
            System.out.println(admin.getDescriptor(TABLE));
        }
    }

    static void title(String s) {
        System.out.println();
        System.out.println("== " + s);
    }

    /** 建命名空间和表；表已存在时先禁用再删除，保证每次运行结果一致。 */
    static void createTable(Admin admin) throws IOException {
        title("1. 建表 " + TABLE);
        try {
            admin.createNamespace(NamespaceDescriptor.create("school").build());
        } catch (NamespaceExistException e) {
            System.out.println("命名空间 school 已存在");
        }
        if (admin.tableExists(TABLE)) {
            admin.disableTable(TABLE);
            admin.deleteTable(TABLE);
            System.out.println("旧表已删除");
        }
        admin.createTable(TableDescriptorBuilder.newBuilder(TABLE)
            .setColumnFamily(ColumnFamilyDescriptorBuilder.newBuilder(INFO).setMaxVersions(3).build())
            .setColumnFamily(ColumnFamilyDescriptorBuilder.of(SCORE))
            .build());
        System.out.println("建表成功，tableExists = " + admin.tableExists(TABLE));
    }

    /** 批量写入：一次 RPC 提交多行。 */
    static void batchPut(Table table) throws IOException {
        title("2. 批量插入 " + STUDENTS.length + " 名学生");
        List<Put> puts = new ArrayList<>();
        for (String[] s : STUDENTS) {
            Put p = new Put(Bytes.toBytes(s[0]));
            p.addColumn(INFO, Bytes.toBytes("name"), Bytes.toBytes(s[1]));
            p.addColumn(INFO, Bytes.toBytes("gender"), Bytes.toBytes(s[2]));
            p.addColumn(INFO, Bytes.toBytes("age"), Bytes.toBytes(s[3]));
            p.addColumn(INFO, Bytes.toBytes("class"), Bytes.toBytes(s[4]));
            p.addColumn(SCORE, Bytes.toBytes("bigdata"), Bytes.toBytes(s[5]));
            p.addColumn(SCORE, Bytes.toBytes("java"), Bytes.toBytes(s[6]));
            puts.add(p);
        }
        table.put(puts);
        System.out.println("写入 " + puts.size() + " 行，" + puts.size() * 6 + " 个单元格");
    }

    static void getRow(Table table, String row) throws IOException {
        title("3. Get 按行键读取整行 " + row);
        print(table.get(new Get(Bytes.toBytes(row))));
    }

    static void getColumn(Table table, String row, byte[] cf, String q) throws IOException {
        title("4. Get 只读取一列 " + row + " " + Bytes.toString(cf) + ":" + q);
        Get g = new Get(Bytes.toBytes(row)).addColumn(cf, Bytes.toBytes(q));
        print(table.get(g));
    }

    static void scanAll(Table table) throws IOException {
        title("5. Scan 全表（只取 info:name 与 score 列族）");
        Scan s = new Scan().addColumn(INFO, Bytes.toBytes("name")).addFamily(SCORE);
        printScan(table, s);
    }

    static void scanRange(Table table, String start, String stop) throws IOException {
        title("6. Scan 行键范围 [" + start + ", " + stop + ")");
        Scan s = new Scan().withStartRow(Bytes.toBytes(start)).withStopRow(Bytes.toBytes(stop))
            .addColumn(INFO, Bytes.toBytes("name"));
        printScan(table, s);
    }

    static void scanPrefix(Table table, String prefix) throws IOException {
        title("7. PrefixFilter 行键前缀 " + prefix + "（2024 级 2 班学号段）");
        Scan s = new Scan().setFilter(new PrefixFilter(Bytes.toBytes(prefix)))
            .addColumn(INFO, Bytes.toBytes("name")).addColumn(INFO, Bytes.toBytes("class"));
        printScan(table, s);
    }

    /** 值过滤：大数据成绩 >= 阈值。成绩补零到 3 位，字节序与数值序一致。 */
    static void filterScore(Table table, int min) throws IOException {
        title("8. SingleColumnValueFilter score:bigdata >= " + min);
        SingleColumnValueFilter f = new SingleColumnValueFilter(SCORE, Bytes.toBytes("bigdata"),
            CompareOperator.GREATER_OR_EQUAL, new BinaryComparator(Bytes.toBytes(String.format("%03d", min))));
        f.setFilterIfMissing(true);       // 没有该列的行直接排除
        Scan s = new Scan().setFilter(f).addColumn(INFO, Bytes.toBytes("name"))
            .addColumn(SCORE, Bytes.toBytes("bigdata"));
        printScan(table, s);
    }

    /** 分页：PageFilter 限制每页行数，下一页从上一页最后一个行键之后开始。 */
    static void page(Table table, int size) throws IOException {
        title("9. 分页查询，每页 " + size + " 行");
        byte[] last = null;
        for (int no = 1; ; no++) {
            FilterList fl = new FilterList(new PageFilter(size));
            Scan s = new Scan().setFilter(fl).addColumn(INFO, Bytes.toBytes("name"));
            if (last != null) {
                s.withStartRow(last, false);          // 不包含上一页最后一行
            }
            int n = 0;
            StringBuilder sb = new StringBuilder("第 " + no + " 页：");
            try (ResultScanner rs = table.getScanner(s)) {
                for (Result r : rs) {
                    if (n == size) {
                        break;                        // PageFilter 按 Region 生效，客户端再截一次
                    }
                    sb.append(Bytes.toString(r.getRow())).append(' ');
                    last = r.getRow();
                    n++;
                }
            }
            if (n == 0) {
                break;
            }
            System.out.println(sb.toString().trim());
        }
    }

    /** 更新即写入新版本；info 列族保留 3 个版本，可以读出历史值。 */
    static void updateAndVersions(Table table, String row) throws IOException {
        title("10. 更新 " + row + " 的 info:age 两次，读取全部版本");
        byte[] r = Bytes.toBytes(row);
        byte[] q = Bytes.toBytes("age");
        for (String age : new String[] {"21", "22"}) {
            table.put(new Put(r).addColumn(INFO, q, Bytes.toBytes(age)));
            sleep();
        }
        Result res = table.get(new Get(r).addColumn(INFO, q).readVersions(3));
        for (Cell c : res.getColumnCells(INFO, q)) {
            System.out.println("  timestamp=" + c.getTimestamp() + "  value=" + Bytes.toString(CellUtil.cloneValue(c)));
        }
        System.out.println("最新值（默认 Get）：" + Bytes.toString(table.get(new Get(r)).getValue(INFO, q)));
    }

    static void deleteColumn(Table table, String row, byte[] cf, String q) throws IOException {
        title("11. 删除单元格 " + row + " " + Bytes.toString(cf) + ":" + q);
        table.delete(new Delete(Bytes.toBytes(row)).addColumns(cf, Bytes.toBytes(q)));
        print(table.get(new Get(Bytes.toBytes(row)).addFamily(INFO)));
    }

    static void deleteRow(Table table, String row) throws IOException {
        title("12. 删除整行 " + row);
        table.delete(new Delete(Bytes.toBytes(row)));
        System.out.println("exists(" + row + ") = " + table.exists(new Get(Bytes.toBytes(row))));
    }

    static void count(Table table) throws IOException {
        title("13. 统计行数");
        int n = 0;
        try (ResultScanner rs = table.getScanner(new Scan().setFilter(new PageFilter(1000)))) {
            for (Result ignored : rs) {
                n++;
            }
        }
        System.out.println("当前共 " + n + " 行");
    }

    static void print(Result r) {
        if (r.isEmpty()) {
            System.out.println("  (空)");
            return;
        }
        for (Cell c : r.rawCells()) {
            System.out.println("  " + Bytes.toString(CellUtil.cloneRow(c)) + "  "
                + Bytes.toString(CellUtil.cloneFamily(c)) + ":" + Bytes.toString(CellUtil.cloneQualifier(c))
                + " = " + Bytes.toString(CellUtil.cloneValue(c)));
        }
    }

    static void printScan(Table table, Scan s) throws IOException {
        int n = 0;
        try (ResultScanner rs = table.getScanner(s)) {
            for (Result r : rs) {
                StringBuilder sb = new StringBuilder("  " + Bytes.toString(r.getRow()));
                for (Cell c : r.rawCells()) {
                    sb.append("  ").append(Bytes.toString(CellUtil.cloneQualifier(c)))
                      .append('=').append(Bytes.toString(CellUtil.cloneValue(c)));
                }
                System.out.println(sb);
                n++;
            }
        }
        System.out.println("  共 " + n + " 行");
    }

    static void sleep() {
        try {
            Thread.sleep(5);                  // 保证两次写入的时间戳不同
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
