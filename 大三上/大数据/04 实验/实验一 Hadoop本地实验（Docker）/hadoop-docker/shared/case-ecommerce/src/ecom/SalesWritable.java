package ecom;

import java.io.DataInput;
import java.io.DataOutput;
import java.io.IOException;

import org.apache.hadoop.io.Writable;

/** 自定义 Writable：一次传两个数，销售额（分，用 long 避免浮点误差）和订单数。 */
public class SalesWritable implements Writable {
    public long cents;
    public long orders;

    public SalesWritable() {
    }

    public SalesWritable(long cents, long orders) {
        this.cents = cents;
        this.orders = orders;
    }

    @Override
    public void write(DataOutput out) throws IOException {
        out.writeLong(cents);
        out.writeLong(orders);
    }

    @Override
    public void readFields(DataInput in) throws IOException {
        cents = in.readLong();
        orders = in.readLong();
    }

    @Override
    public String toString() {
        return cents + "\t" + orders;
    }
}
