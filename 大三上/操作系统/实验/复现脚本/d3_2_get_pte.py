# 设计型 内存管理 第2关：get_pte()
f = 'kern/mm/pmm.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if 'pde_t *pdep = NULL;' in s and '(1) find page directory entry' in s]
b = [i for i, s in enumerate(L) if 'return NULL;' in s and '(8) return page table entry' in s]
assert len(a) == 1 and len(b) == 1 and b[0] - a[0] == 9, (a, b)
new = r'''    pde_t *pdep = NULL;      // (1) find page directory entry
    pdep = pgdir + PDX(la);
    if (((*pdep) & PTE_P) == 0) {   // (2) check if entry is not present
        if (!create)                // (3) check if creating is needed
            return NULL;
        struct Page *new_pte = alloc_page();
        if (!new_pte)
            return NULL;
        page_ref_inc(new_pte);      // (4) set page reference
        uintptr_t pa = (uintptr_t)page2kva(new_pte);  // (5) get linear address of page
        memset((void *)pa, 0, PGSIZE);                // (6) clear page content
        kprintf("@@@ %x\n", pa);
        *pdep = PADDR(pa);          // (7) set page directory entry's permission
        (*pdep) |= (PTE_U | PTE_P | PTE_W);
    }
    pte_t *ret = (pte_t *)KADDR((uintptr_t)((pte_t *)(PDE_ADDR(*pdep)) + PTX(la)));
    kprintf("@@GET_PTE %x %x %x\n", *pdep, ret, *ret);
    return ret;              // (8) return page table entry'''.split('\n')
L[a[0]:b[0] + 1] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED')
