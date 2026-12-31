# 设计型 内存管理 第1关：default_alloc_pages() 阈值优化
# 在 /home/CQUCS/ucore-loongarch32-lab2-noanswer 下运行：python3 d3_1_first_fit.py
f = 'kern/mm/default_pmm.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if 'if (page->property > n) {' in s]
assert len(a) == 1, a
a = a[0]
b = a
while 'ClearPageProperty(page);' not in L[b]:
    b += 1
new = r'''        // optimized first-fit: if the remainder is smaller than THRESHOLD,
        // hand out the whole block instead of splitting it
        int THRESHOLD = 1;
        if (page->property >= n) {
            if (page->property - n < THRESHOLD) {
                nr_free -= page->property;
            }
            else {
                struct Page *new_page = page + n;
                nr_free -= n;
                new_page->property = page->property - n;
                SetPageProperty(new_page);
                list_add_after(&(page->page_link), &(new_page->page_link));
            }
            list_del(&(page->page_link));
            ClearPageProperty(page);
        }'''.split('\n')
L[a:b + 1] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED', a + 1, b + 1)
