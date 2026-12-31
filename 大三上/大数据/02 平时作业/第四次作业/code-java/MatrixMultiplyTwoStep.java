import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

import org.apache.hadoop.conf.Configuration;
import org.apache.hadoop.fs.Path;
import org.apache.hadoop.io.DoubleWritable;
import org.apache.hadoop.io.LongWritable;
import org.apache.hadoop.io.Text;
import org.apache.hadoop.mapreduce.Job;
import org.apache.hadoop.mapreduce.Mapper;
import org.apache.hadoop.mapreduce.Reducer;
import org.apache.hadoop.mapreduce.lib.input.FileInputFormat;
import org.apache.hadoop.mapreduce.lib.output.FileOutputFormat;

/**
 * 两步法矩阵乘法，用来与一步法比较 Shuffle 数据量。
 * Job1：以公共下标 j 为键，把 A 第 j 列与 B 第 j 行配对，输出部分积 (i,k) -> a*b；
 * Job2：以 (i,k) 为键求和，Map 端用 Combiner 先局部合并。
 * 用法：hadoop jar mm.jar MatrixMultiplyTwoStep <输入> <中间目录> <输出> [reduce数]
 */
public class MatrixMultiplyTwoStep {

    public static class JoinMapper extends Mapper<LongWritable, Text, Text, Text> {
        private final Text k = new Text();
        private final Text v = new Text();

        @Override
        protected void map(LongWritable off, Text line, Context ctx)
                throws IOException, InterruptedException {
            String s = line.toString().trim();
            if (s.isEmpty()) {
                return;
            }
            String[] f = s.split(",");
            if (Double.parseDouble(f[3]) == 0) {
                return;
            }
            if (f[0].equals("A")) {          // a(i,j)：键为列号 j
                k.set(f[2]);
                v.set("A," + f[1] + "," + f[3]);
            } else {                          // b(j,k)：键为行号 j
                k.set(f[1]);
                v.set("B," + f[2] + "," + f[3]);
            }
            ctx.write(k, v);
        }
    }

    public static class JoinReducer extends Reducer<Text, Text, Text, DoubleWritable> {
        private final Text k = new Text();
        private final DoubleWritable v = new DoubleWritable();

        @Override
        protected void reduce(Text j, Iterable<Text> vals, Context ctx)
                throws IOException, InterruptedException {
            List<double[]> a = new ArrayList<>();   // {i, a(i,j)}
            List<double[]> b = new ArrayList<>();   // {k, b(j,k)}
            for (Text t : vals) {
                String[] f = t.toString().split(",");
                double[] e = {Double.parseDouble(f[1]), Double.parseDouble(f[2])};
                (f[0].equals("A") ? a : b).add(e);
            }
            for (double[] x : a) {
                for (double[] y : b) {
                    k.set((long) x[0] + "," + (long) y[0]);
                    v.set(x[1] * y[1]);
                    ctx.write(k, v);
                }
            }
        }
    }

    public static class SumMapper extends Mapper<LongWritable, Text, Text, DoubleWritable> {
        private final Text k = new Text();
        private final DoubleWritable v = new DoubleWritable();

        @Override
        protected void map(LongWritable off, Text line, Context ctx)
                throws IOException, InterruptedException {
            String[] f = line.toString().split("\t");
            k.set(f[0]);
            v.set(Double.parseDouble(f[1]));
            ctx.write(k, v);
        }
    }

    /** 既作 Combiner 也作 Reducer：同一 (i,k) 的部分积求和。 */
    public static class SumReducer extends Reducer<Text, DoubleWritable, Text, DoubleWritable> {
        private final DoubleWritable v = new DoubleWritable();

        @Override
        protected void reduce(Text key, Iterable<DoubleWritable> vals, Context ctx)
                throws IOException, InterruptedException {
            double s = 0;
            for (DoubleWritable d : vals) {
                s += d.get();
            }
            v.set(s);
            ctx.write(key, v);
        }
    }

    public static void main(String[] args) throws Exception {
        if (args.length < 3) {
            System.err.println("用法: MatrixMultiplyTwoStep <输入> <中间目录> <输出> [reduce数]");
            System.exit(2);
        }
        int reduces = args.length > 3 ? Integer.parseInt(args[3]) : 2;
        Configuration conf = new Configuration();

        Job j1 = Job.getInstance(conf, "matrix-twostep-1-join");
        j1.setJarByClass(MatrixMultiplyTwoStep.class);
        j1.setMapperClass(JoinMapper.class);
        j1.setReducerClass(JoinReducer.class);
        j1.setMapOutputKeyClass(Text.class);
        j1.setMapOutputValueClass(Text.class);
        j1.setOutputKeyClass(Text.class);
        j1.setOutputValueClass(DoubleWritable.class);
        j1.setNumReduceTasks(reduces);
        FileInputFormat.addInputPath(j1, new Path(args[0]));
        FileOutputFormat.setOutputPath(j1, new Path(args[1]));
        if (!j1.waitForCompletion(true)) {
            System.exit(1);
        }

        Job j2 = Job.getInstance(conf, "matrix-twostep-2-sum");
        j2.setJarByClass(MatrixMultiplyTwoStep.class);
        j2.setMapperClass(SumMapper.class);
        j2.setCombinerClass(SumReducer.class);
        j2.setReducerClass(SumReducer.class);
        j2.setOutputKeyClass(Text.class);
        j2.setOutputValueClass(DoubleWritable.class);
        j2.setNumReduceTasks(reduces);
        FileInputFormat.addInputPath(j2, new Path(args[1]));
        FileOutputFormat.setOutputPath(j2, new Path(args[2]));
        System.exit(j2.waitForCompletion(true) ? 0 : 1);
    }
}
