package ecom;

import java.io.BufferedReader;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import org.apache.hadoop.io.LongWritable;
import org.apache.hadoop.io.NullWritable;
import org.apache.hadoop.io.Text;
import org.apache.hadoop.io.WritableComparable;
import org.apache.hadoop.io.WritableComparator;
import org.apache.hadoop.mapreduce.Mapper;
import org.apache.hadoop.mapreduce.Partitioner;
import org.apache.hadoop.mapreduce.Reducer;

/** 三段作业的 Mapper / Reducer / 比较器。 */
public class Jobs {

    /** 数据质量计数器，作业结束后在客户端汇总，并由 verify.py 独立复算核对。 */
    public enum Quality { MALFORMED, NOT_PAID, UNKNOWN_PRODUCT, VALID_ORDER, ORPHAN_ORDER, JOINED_ORDER }

    // ===================== 作业 1：清洗 + 两种 Join =====================

    /**
     * 订单 Mapper。商品表只有 3000 行，通过分布式缓存发到每个 Map，在内存里查价格和品类（Map 端 Join）；
     * 用户表 20 万行，不适合每个 Map 都装一份，所以按 user_id 发往 Reduce 端再 Join。
     */
    public static class OrderMapper extends Mapper<LongWritable, Text, Text, Text> {
        private final Map<String, String[]> products = new HashMap<>();
        private final Text outKey = new Text();
        private final Text outVal = new Text();

        @Override
        protected void setup(Context ctx) throws IOException {
            // addCacheFile 时用 #products.csv 指定了软链接名，文件就在任务工作目录下
            try (BufferedReader r = new BufferedReader(
                    new InputStreamReader(new FileInputStream("products.csv"), StandardCharsets.UTF_8))) {
                String line;
                while ((line = r.readLine()) != null) {
                    String[] f = line.split(",");
                    if (f.length == 3) {
                        products.put(f[0], new String[] {f[1], f[2]});
                    }
                }
            }
        }

        @Override
        protected void map(LongWritable offset, Text value, Context ctx) throws IOException, InterruptedException {
            String[] f = value.toString().split(",", -1);
            if (f.length != 6) {
                ctx.getCounter(Quality.MALFORMED).increment(1);
                return;
            }
            int qty;
            try {
                qty = Integer.parseInt(f[3]);
            } catch (NumberFormatException e) {
                ctx.getCounter(Quality.MALFORMED).increment(1);
                return;
            }
            if (qty <= 0) {
                ctx.getCounter(Quality.MALFORMED).increment(1);
                return;
            }
            if (!"PAID".equals(f[5])) {
                ctx.getCounter(Quality.NOT_PAID).increment(1);
                return;
            }
            String[] p = products.get(f[2]);
            if (p == null) {
                ctx.getCounter(Quality.UNKNOWN_PRODUCT).increment(1);
                return;
            }
            ctx.getCounter(Quality.VALID_ORDER).increment(1);
            outKey.set(f[1]);
            outVal.set("O\t" + p[0] + "\t" + (qty * Long.parseLong(p[1])));
            ctx.write(outKey, outVal);
        }
    }

    /** 用户 Mapper：打上 U 标记，和订单在同一个 user_id 下汇合。 */
    public static class UserMapper extends Mapper<LongWritable, Text, Text, Text> {
        private final Text outKey = new Text();
        private final Text outVal = new Text();

        @Override
        protected void map(LongWritable offset, Text value, Context ctx) throws IOException, InterruptedException {
            String[] f = value.toString().split(",", -1);
            if (f.length == 4) {
                outKey.set(f[0]);
                outVal.set("U\t" + f[3]);
                ctx.write(outKey, outVal);
            }
        }
    }

    /** Reduce 端 Join：同一用户的“用户记录”和“订单记录”到齐后，给每笔订单补上省份。 */
    public static class JoinReducer extends Reducer<Text, Text, NullWritable, Text> {
        private final Text out = new Text();

        @Override
        protected void reduce(Text userId, Iterable<Text> values, Context ctx) throws IOException, InterruptedException {
            String province = null;
            List<String> orders = new ArrayList<>();
            for (Text v : values) {
                String s = v.toString();
                if (s.startsWith("U\t")) {
                    province = s.substring(2);
                } else {
                    orders.add(s.substring(2));
                }
            }
            if (province == null) { // 订单里的用户在用户表中不存在
                ctx.getCounter(Quality.ORPHAN_ORDER).increment(orders.size());
                return;
            }
            for (String o : orders) {
                out.set(province + "\t" + o); // 省份 \t 品类 \t 金额(分)
                ctx.write(NullWritable.get(), out);
            }
            ctx.getCounter(Quality.JOINED_ORDER).increment(orders.size());
        }
    }

    // ===================== 作业 2：按 省份×品类 聚合 =====================

    public static class AggMapper extends Mapper<LongWritable, Text, Text, SalesWritable> {
        private final Text outKey = new Text();
        private final SalesWritable outVal = new SalesWritable(0, 1);

        @Override
        protected void map(LongWritable offset, Text value, Context ctx) throws IOException, InterruptedException {
            String[] f = value.toString().split("\t");
            outKey.set(f[0] + "\t" + f[1]);
            outVal.cents = Long.parseLong(f[2]);
            ctx.write(outKey, outVal);
        }
    }

    /** 求和满足结合律，同一个类同时做 Combiner 和 Reducer。 */
    public static class SumReducer extends Reducer<Text, SalesWritable, Text, SalesWritable> {
        private final SalesWritable out = new SalesWritable();

        @Override
        protected void reduce(Text key, Iterable<SalesWritable> values, Context ctx) throws IOException, InterruptedException {
            out.cents = 0;
            out.orders = 0;
            for (SalesWritable v : values) {
                out.cents += v.cents;
                out.orders += v.orders;
            }
            ctx.write(key, out);
        }
    }

    // ===================== 作业 3：每省销售额 Top-N 品类（二次排序） =====================

    public static class TopMapper extends Mapper<LongWritable, Text, ProvinceAmountKey, Text> {
        private final ProvinceAmountKey outKey = new ProvinceAmountKey();
        private final Text outVal = new Text();

        @Override
        protected void map(LongWritable offset, Text value, Context ctx) throws IOException, InterruptedException {
            String[] f = value.toString().split("\t"); // 省份 品类 金额 订单数
            outKey.province.set(f[0]);
            outKey.cents = Long.parseLong(f[2]);
            outVal.set(f[1] + "\t" + f[2] + "\t" + f[3]);
            ctx.write(outKey, outVal);
        }
    }

    /** 只按省份分区：保证同一省的所有品类进同一个 Reducer。 */
    public static class ProvincePartitioner extends Partitioner<ProvinceAmountKey, Text> {
        @Override
        public int getPartition(ProvinceAmountKey key, Text value, int n) {
            return (key.province.hashCode() & Integer.MAX_VALUE) % n;
        }
    }

    /** 只按省份分组：一个省一次 reduce 调用，组内已按金额降序排好。 */
    public static class ProvinceGrouping extends WritableComparator {
        public ProvinceGrouping() {
            super(ProvinceAmountKey.class, true);
        }

        @Override
        @SuppressWarnings("rawtypes")
        public int compare(WritableComparable a, WritableComparable b) {
            return ((ProvinceAmountKey) a).province.compareTo(((ProvinceAmountKey) b).province);
        }
    }

    public static class TopReducer extends Reducer<ProvinceAmountKey, Text, NullWritable, Text> {
        private final Text out = new Text();
        private int topN;

        @Override
        protected void setup(Context ctx) {
            topN = ctx.getConfiguration().getInt("ecom.topn", 3);
        }

        @Override
        protected void reduce(ProvinceAmountKey key, Iterable<Text> values, Context ctx) throws IOException, InterruptedException {
            int rank = 0;
            for (Text v : values) {
                if (++rank > topN) {
                    break; // 已排好序，取前 N 个即可，不必读完整组
                }
                String[] f = v.toString().split("\t"); // 品类 金额(分) 订单数
                long cents = Long.parseLong(f[1]);
                out.set(String.format("%s\t%d\t%s\t%d.%02d\t%s", key.province, rank, f[0], cents / 100, cents % 100, f[2]));
                ctx.write(NullWritable.get(), out);
            }
        }
    }
}
