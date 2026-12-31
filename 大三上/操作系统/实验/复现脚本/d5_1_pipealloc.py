# 设计型 管道通信 第1关：pipealloc() 给两个端口分配空间
# 在 /home/CQUCS/ucore_cqu_2024_lab5 下运行
f = 'kern/process/proc.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if 'use kmalloc to alloc space for pipe_port' in s]
assert len(a) == 1, a
new = r'''    ppt0 = (struct pipe_port*)kmalloc(sizeof(struct pipe_port));
    ppt1 = (struct pipe_port*)kmalloc(sizeof(struct pipe_port));'''.split('\n')
L[a[0] + 1:a[0] + 1] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED')
