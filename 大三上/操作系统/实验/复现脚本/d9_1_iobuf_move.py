# 设计型 I/O缓存管理 第1关：iobuf_move()（分支 LAB9_EX1）
# 在 /home/CQUCS/ucore-loongarch32-lab9 下运行；LAB9_EX2/EX3 分支已自带此实现，不要再打
f = 'kern/fs/iobuf.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if "You may need use the 'memmove()'" in s]
assert len(a) == 1, a
new = r'''    if (alen > 0) {
        void *src = iob->io_base, *dst = data;
        if (m2b) {
            void *tmp = src;
            src = dst, dst = tmp;
        }
        memmove(dst, src, alen);
        iobuf_skip(iob, alen), len -= alen;
    }'''.split('\n')
L[a[0] + 1:a[0] + 1] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED')
