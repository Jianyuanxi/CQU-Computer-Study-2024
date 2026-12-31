# 设计型 管道通信 第2关：pipewrite() 拷贝数据并更新计数
f = 'kern/process/proc.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if 'LAB5 YOUR CODE EX2' in s]
assert len(a) == 2 and a[1] - a[0] <= 2, a
new = r'''            int x=0;
            for (;x<size;x+=1){
                *(pi->addr+w+x) = *(msg+x+w);
            }
            pi->nwrite += size;
            w += size;'''.split('\n')
L[a[0] + 1:a[0] + 1] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED')
