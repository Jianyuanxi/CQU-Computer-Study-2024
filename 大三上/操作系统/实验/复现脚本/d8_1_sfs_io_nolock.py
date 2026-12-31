# 设计型 文件系统 第1关：sfs_io_nolock() 三段读写
# 在 /home/CQUCS/ucore-loongarch32-lab4-noanswer 下运行
f = 'kern/fs/sfs/sfs_inode.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if 'LAB4:EXERCISE1 YOUR CODE' in s]
assert len(a) == 1, a
e = a[0]
while L[e].strip() != '#endif':
    e += 1
new = r'''    if ((blkoff = offset % SFS_BLKSIZE) != 0) {
        // (1) first block is not aligned
        size = (nblks != 0) ? (SFS_BLKSIZE - blkoff) : (endpos - offset);
        if ((ret = sfs_bmap_load_nolock(sfs, sin, blkno, &ino)) != 0)
            goto out;
        if ((ret = sfs_buf_op(sfs, buf, size, ino, blkoff)) != 0)
            goto out;
        alen += size;
        if (nblks == 0)
            goto out;
        buf += size, blkno ++, nblks --;
    }
    size = SFS_BLKSIZE;
    while (nblks != 0) {
        // (2) aligned blocks
        if ((ret = sfs_bmap_load_nolock(sfs, sin, blkno, &ino)) != 0)
            goto out;
        if ((ret = sfs_block_op(sfs, buf, ino, 1)) != 0)
            goto out;
        alen += size, buf += size, blkno ++, nblks --;
    }
    if ((size = endpos % SFS_BLKSIZE) != 0) {
        // (3) last block is not aligned
        if ((ret = sfs_bmap_load_nolock(sfs, sin, blkno, &ino)) != 0)
            goto out;
        if ((ret = sfs_buf_op(sfs, buf, size, ino, 0)) != 0)
            goto out;
        alen += size;
    }'''.split('\n')
L[e:e] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED')
