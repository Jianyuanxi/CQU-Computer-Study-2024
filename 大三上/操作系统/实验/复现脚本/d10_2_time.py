# 设计型 磁盘调度 第2关：读写时间统计（3 个函数）
f = 'kern/iotest/bio_request_test.c'
L = open(f).read().split('\n')
idx = [k for k, l in enumerate(L) if 'LAB10 EXERCISE2: YOUR CODE' in l]
assert len(idx) == 3, idx
c1 = r'''    // cylinder number: C = LBA / (HPC * SPT)
    int c1 = current_block / (HPC * SPT);
    int c2 = next_block / (HPC * SPT);
    int distance = c2 - c1;
    if (distance < 0) {
        distance = -distance;
    }
    return distance * TRACK_SEEK_TIME;'''
c2 = r'''    // sector number: S = LBA % SPT, the disk only rotates in one direction
    int s1 = current_block % SPT;
    int s2 = next_block % SPT;
    return ((s2 - s1 + SPT) % SPT) * SECTOR_SEEK_TIME;'''
c3 = r'''    int total_time = 0;
    int pos = begin_pos;
    for (int i = 0; i < size; i++) {
        total_time += calculate_track_to_track_time(pos, traversed_blocks[i]);
        total_time += calculate_sector_to_sector_time(pos, traversed_blocks[i]);
        total_time += TIME_DATA_BLOCK_TRANSFER;
        pos = traversed_blocks[i];
    }
    return total_time;'''
assert 'return 0;' in L[idx[2] + 1]
L[idx[2] + 1:idx[2] + 2] = c3.split('\n')
L[idx[1] + 1:idx[1] + 1] = c2.split('\n')
L[idx[0] + 1:idx[0] + 1] = c1.split('\n')
open(f, 'w').write('\n'.join(L))
print('PATCHED')
