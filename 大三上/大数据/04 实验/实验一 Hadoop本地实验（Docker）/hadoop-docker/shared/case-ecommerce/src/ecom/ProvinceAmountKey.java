package ecom;

import java.io.DataInput;
import java.io.DataOutput;
import java.io.IOException;

import org.apache.hadoop.io.Text;
import org.apache.hadoop.io.WritableComparable;

/** 二次排序用的组合键：先按省份升序，同省内按销售额降序。 */
public class ProvinceAmountKey implements WritableComparable<ProvinceAmountKey> {
    public final Text province = new Text();
    public long cents;

    @Override
    public void write(DataOutput out) throws IOException {
        province.write(out);
        out.writeLong(cents);
    }

    @Override
    public void readFields(DataInput in) throws IOException {
        province.readFields(in);
        cents = in.readLong();
    }

    @Override
    public int compareTo(ProvinceAmountKey o) {
        int c = province.compareTo(o.province);
        return c != 0 ? c : Long.compare(o.cents, cents);
    }

    @Override
    public int hashCode() {
        return province.hashCode();
    }

    @Override
    public boolean equals(Object o) {
        return o instanceof ProvinceAmountKey && compareTo((ProvinceAmountKey) o) == 0;
    }
}
