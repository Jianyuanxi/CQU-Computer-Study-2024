import java.io.IOException;
import java.util.HashMap;
import java.util.Map;

import org.apache.hadoop.conf.Configuration;
import org.apache.hadoop.fs.Path;
import org.apache.hadoop.io.LongWritable;
import org.apache.hadoop.io.Text;
import org.apache.hadoop.mapreduce.Job;
import org.apache.hadoop.mapreduce.Mapper;
import org.apache.hadoop.mapreduce.Reducer;
import org.apache.hadoop.mapreduce.lib.input.FileInputFormat;
import org.apache.hadoop.mapreduce.lib.output.FileOutputFormat;

/**
 * 一步法矩阵乘法 C = A x B（A 为 M x N，B 为 N x P）。
 * 输入每行一个非零元素：矩阵名,行,列,值。输出：i,k \t c(i,k)。
 * 用法：hadoop jar mm.jar MatrixMultiply <输入> <输出> <M> <P> [reduce 数]
 */
public class MatrixMultiply {

    /** 自定义计数器：统计跳过的零值和 Map 端复制出的记录数。 */
    enum MM { ZERO_SKIPPED, A_EMIT, B_EMIT }

    public static class MMMapper extends Mapper<LongWritable, Text, Text, Text> {
        private int m, p;
        private final Text outKey = new Text();
        private final Text outVal = new Text();

        @Override
        protected void setup(Context ctx) {
            m = ctx.getConfiguration().getInt("matrix.m", 0);
            p = ctx.getConfiguration().getInt("matrix.p", 0);
        }

        @Override
        protected void map(LongWritable off, Text line, Context ctx)
                throws IOException, InterruptedException {
            String s = line.toString().trim();
            if (s.isEmpty()) {
                return;
            }
            String[] f = s.split(",");
            String name = f[0];
            int r = Integer.parseInt(f[1]);
            int c = Integer.parseInt(f[2]);
            double v = Double.parseDouble(f[3]);
            if (v == 0) {
                ctx.getCounter(MM.ZERO_SKIPPED).increment(1);
                return;
            }
            if (name.equals("A")) {
                // a(i,j) 参与 C 第 i 行的全部 P 个元素
                outVal.set("A," + c + "," + v);
                for (int k = 0; k < p; k++) {
                    outKey.set(r + "," + k);
                    ctx.write(outKey, outVal);
                }
                ctx.getCounter(MM.A_EMIT).increment(p);
            } else {
                // b(j,k) 参与 C 第 k 列的全部 M 个元素
                outVal.set("B," + r + "," + v);
                for (int i = 0; i < m; i++) {
                    outKey.set(i + "," + c);
                    ctx.write(outKey, outVal);
                }
                ctx.getCounter(MM.B_EMIT).increment(m);
            }
        }
    }

    public static class MMReducer extends Reducer<Text, Text, Text, Text> {
        private final Text outVal = new Text();

        @Override
        protected void reduce(Text key, Iterable<Text> vals, Context ctx)
                throws IOException, InterruptedException {
            // 按公共下标 j 把 A 第 i 行与 B 第 k 列的元素对齐
            Map<Integer, Double> a = new HashMap<>();
            Map<Integer, Double> b = new HashMap<>();
            for (Text t : vals) {
                String[] f = t.toString().split(",");
                int j = Integer.parseInt(f[1]);
                double v = Double.parseDouble(f[2]);
                (f[0].equals("A") ? a : b).put(j, v);
            }
            double sum = 0;
            for (Map.Entry<Integer, Double> e : a.entrySet()) {
                Double bv = b.get(e.getKey());
                if (bv != null) {
                    sum += e.getValue() * bv;
                }
            }
            if (sum != 0) {               // 结果为 0 的元素不输出，保持稀疏
                outVal.set(fmt(sum));
                ctx.write(key, outVal);
            }
        }
    }

    static String fmt(double v) {
        return v == Math.rint(v) ? String.valueOf((long) v) : String.valueOf(v);
    }

    public static void main(String[] args) throws Exception {
        if (args.length < 4) {
            System.err.println("用法: MatrixMultiply <输入> <输出> <M> <P> [reduce数]");
            System.exit(2);
        }
        Configuration conf = new Configuration();
        conf.setInt("matrix.m", Integer.parseInt(args[2]));
        conf.setInt("matrix.p", Integer.parseInt(args[3]));
        Job job = Job.getInstance(conf, "matrix-multiply-java");
        job.setJarByClass(MatrixMultiply.class);
        job.setMapperClass(MMMapper.class);
        job.setReducerClass(MMReducer.class);
        job.setOutputKeyClass(Text.class);
        job.setOutputValueClass(Text.class);
        job.setNumReduceTasks(args.length > 4 ? Integer.parseInt(args[4]) : 2);
        FileInputFormat.addInputPath(job, new Path(args[0]));
        FileOutputFormat.setOutputPath(job, new Path(args[1]));
        System.exit(job.waitForCompletion(true) ? 0 : 1);
    }
}
