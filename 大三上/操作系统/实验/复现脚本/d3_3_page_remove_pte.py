# 设计型 内存管理 第3关：page_remove_pte()
f = 'kern/mm/pmm.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if 'if (0) {' in s and '(1) check if this page ta' in s]
assert len(a) == 1 and '(6) flush tlb' in L[a[0] + 5] and L[a[0] + 6].strip() == '}', (a, L[a[0]:a[0] + 7] if a else None)
new = r'''    if (ptep && (*ptep & PTE_P)) {              //(1) check if this page table entry is present
        struct Page *page = pte2page(*ptep);    //(2) find corresponding page to pte
        page_ref_dec(page);                     //(3) decrease page reference
        if (page_ref(page) == 0) {              //(4) and free this page when page reference reachs 0
            free_page(page);
        }
        *ptep = 0;                              //(5) clear second page table entry
    }
    tlb_invalidate_all();                       //(6) flush tlb'''.split('\n')
L[a[0]:a[0] + 7] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED')
