package ecom;

import java.net.URI;

import org.apache.hadoop.conf.Configuration;
import org.apache.hadoop.conf.Configured;
import org.apache.hadoop.fs.FileSystem;
import org.apache.hadoop.fs.Path;
import org.apache.hadoop.io.NullWritable;
import org.apache.hadoop.io.Text;
import org.apache.hadoop.mapreduce.Counters;
import org.apache.hadoop.mapreduce.Job;
import org.apache.hadoop.mapreduce.lib.input.FileInputFormat;
import org.apache.hadoop.mapreduce.lib.input.MultipleInputs;
import org.apache.hadoop.mapreduce.lib.input.TextInputFormat;
import org.apache.hadoop.mapreduce.lib.output.FileOutputFormat;
import org.apache.hadoop.util.Tool;
import org.apache.hadoop.util.ToolRunner;

/**
 * 三段作业链：清洗+Join → 聚合 → 每省 Top-N。上一段的输出目录就是下一段的输入。
 * 用法：hadoop jar ecom.jar ecom.EcomDriver [-D ecom.topn=3] 订单目录 用户目录 商品文件 输出根目录
 * （客户端输出用英文：容器默认 POSIX 区域设置，Java 打印中文会变成问号；数据里的中文走 Text 的 UTF-8，不受影响）
 */
public class EcomDriver extends Configured implements Tool {

    @Override
    public int run(String[] args) throws Exception {
        if (args.length != 4) {
            System.err.println("usage: EcomDriver <orders> <users> <products.csv> <outBase>");
            return 2;
        }
        Configuration conf = getConf();
        Path orders = new Path(args[0]), users = new Path(args[1]), products = new Path(args[2]), base = new Path(args[3]);
        Path joined = new Path(base, "1-join"), agg = new Path(base, "2-agg"), top = new Path(base, "3-topn");
        FileSystem fs = base.getFileSystem(conf);
        fs.delete(base, true);

        Job j1 = Job.getInstance(conf, "ecom-1-clean-join");
        j1.setJarByClass(EcomDriver.class);
        MultipleInputs.addInputPath(j1, orders, TextInputFormat.class, Jobs.OrderMapper.class);
        MultipleInputs.addInputPath(j1, users, TextInputFormat.class, Jobs.UserMapper.class);
        j1.addCacheFile(new URI(fs.makeQualified(products).toUri() + "#products.csv"));
        j1.setReducerClass(Jobs.JoinReducer.class);
        j1.setMapOutputKeyClass(Text.class);
        j1.setMapOutputValueClass(Text.class);
        j1.setOutputKeyClass(NullWritable.class);
        j1.setOutputValueClass(Text.class);
        j1.setNumReduceTasks(conf.getInt("ecom.join.reduces", 4));
        FileOutputFormat.setOutputPath(j1, joined);
        if (!runJob(j1)) {
            return 1;
        }
        Counters c = j1.getCounters();
        for (Jobs.Quality q : Jobs.Quality.values()) {
            System.out.printf("COUNTER %s %d%n", q, c.findCounter(q).getValue());
        }

        Job j2 = Job.getInstance(conf, "ecom-2-aggregate");
        j2.setJarByClass(EcomDriver.class);
        j2.setMapperClass(Jobs.AggMapper.class);
        j2.setCombinerClass(Jobs.SumReducer.class);
        j2.setReducerClass(Jobs.SumReducer.class);
        j2.setOutputKeyClass(Text.class);
        j2.setOutputValueClass(SalesWritable.class);
        j2.setNumReduceTasks(2);
        FileInputFormat.addInputPath(j2, joined);
        FileOutputFormat.setOutputPath(j2, agg);
        if (!runJob(j2)) {
            return 1;
        }

        Job j3 = Job.getInstance(conf, "ecom-3-topn");
        j3.setJarByClass(EcomDriver.class);
        j3.setMapperClass(Jobs.TopMapper.class);
        j3.setPartitionerClass(Jobs.ProvincePartitioner.class);
        j3.setGroupingComparatorClass(Jobs.ProvinceGrouping.class);
        j3.setReducerClass(Jobs.TopReducer.class);
        j3.setMapOutputKeyClass(ProvinceAmountKey.class);
        j3.setMapOutputValueClass(Text.class);
        j3.setOutputKeyClass(NullWritable.class);
        j3.setOutputValueClass(Text.class);
        j3.setNumReduceTasks(2);
        FileInputFormat.addInputPath(j3, agg);
        FileOutputFormat.setOutputPath(j3, top);
        return runJob(j3) ? 0 : 1;
    }

    private static boolean runJob(Job job) throws Exception {
        long t = System.currentTimeMillis();
        boolean ok = job.waitForCompletion(true);
        System.out.printf("%n>>> %s %s in %.1f s (%s)%n%n", job.getJobName(), ok ? "SUCCEEDED" : "FAILED",
                (System.currentTimeMillis() - t) / 1000.0, job.getJobID());
        return ok;
    }

    public static void main(String[] args) throws Exception {
        System.exit(ToolRunner.run(new Configuration(), new EcomDriver(), args));
    }
}
