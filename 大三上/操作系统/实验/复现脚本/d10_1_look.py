# 设计型 磁盘调度 第1关：look_schedule()
# 在 /home/CQUCS/ucore-loongarch32-lab10-noanswer 下运行
f = 'kern/iotest/io_scheduler.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if 'LAB10 EXERCISE1: YOUR CODE' in s]
assert len(a) == 1, a
new = r'''    while (1) {
        // pick the next request according to the direction (1: increasing, 0: decreasing)
        current = direction_look ? disk_head_look->next : disk_head_look->prev;
        while (current->block_num != -1) {
            struct bio *following = direction_look ? current->next : current->prev;
            traversed_blocks[count++] = current->block_num;
            kprintf("servicing block %d\n", current->block_num);
            // move the disk head to this block
            disk_head_look->block_num = current->block_num;
            // unlink the request and free it
            current->prev->next = current->next;
            current->next->prev = current->prev;
            kfree(current->iob.io_base);
            kfree(current);
            current = following;
        }
        // reverse the direction; stop if nothing is left on that side
        direction_look = !direction_look;
        current = direction_look ? disk_head_look->next : disk_head_look->prev;
        if (current->block_num == -1) {
            break;
        }
    }
    *size = count;'''.split('\n')
L[a[0] + 1:a[0] + 1] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED')
