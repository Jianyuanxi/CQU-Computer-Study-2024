# 设计型 I/O缓存管理 第2关：disk0_io() 循环体（分支 LAB9_EX2）
f = 'kern/fs/devs/dev_disk0.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if "Your may need to use 'iobuf_move()'" in s]
assert len(a) == 1, a
new = r'''        size_t copied, alen = DISK0_BUFSIZE;
        if (write) {
            iobuf_move(iob, disk0_buffer, alen, 0, &copied);
            assert(copied != 0 && copied <= resid && copied % DISK0_BLKSIZE == 0);
            nblks = copied / DISK0_BLKSIZE;
            disk0_write_blks_nolock(blkno, nblks);
        }
        else {
            if (alen > resid) {
                alen = resid;
            }
            nblks = alen / DISK0_BLKSIZE;
            disk0_read_blks_nolock(blkno, nblks);
            iobuf_move(iob, disk0_buffer, alen, 1, &copied);
            assert(copied == alen && copied % DISK0_BLKSIZE == 0);
        }
        resid -= copied, blkno += nblks;'''.split('\n')
L[a[0] + 1:a[0] + 1] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED')
