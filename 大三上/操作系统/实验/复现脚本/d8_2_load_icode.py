# 设计型 文件系统 第2关：load_icode() 函数体（插到 LAB4:EXERCISE2 注释块之后的 #endif 前）
f = 'kern/process/proc.c'
L = open(f).read().split('\n')
a = [i for i, s in enumerate(L) if 'LAB4:EXERCISE2 YOUR CODE' in s]
assert len(a) == 1, a
e = a[0]
while L[e].strip() != '#endif':
    e += 1
new = r'''    // (1) create a new mm for current process
    if (current->mm != NULL)
        panic("load_icode: current->mm must be empty.\n");
    int ret = -E_NO_MEM;
    struct mm_struct *mm;
    if ((mm = mm_create()) == NULL)
        goto bad_mm;
    // (2) create a new PDT
    if (setup_pgdir(mm) != 0)
        goto bad_pgdir_cleanup_mm;
    // (3) copy TEXT/DATA/BSS parts in binary to memory space of process
    struct __elfhdr ___elfhdr__;
    struct elfhdr32 __elf, *elf = &__elf;
    if ((ret = load_icode_read(fd, &___elfhdr__, sizeof(struct __elfhdr), 0)) != 0)
        goto bad_elf_cleanup_pgdir;
    _load_elfhdr((unsigned char*)&___elfhdr__, &__elf);
    if (elf->e_magic != ELF_MAGIC) {
        ret = -E_INVAL_ELF;
        goto bad_elf_cleanup_pgdir;
    }
    struct proghdr _ph, *ph = &_ph;
    uint32_t vm_flags, phnum;
    uint32_t perm = 0;
    struct Page *page;
    for (phnum = 0; phnum < elf->e_phnum; phnum ++) {
        off_t phoff = elf->e_phoff + sizeof(struct proghdr) * phnum;
        if ((ret = load_icode_read(fd, ph, sizeof(struct proghdr), phoff)) != 0)
            goto bad_cleanup_mmap;
        if (ph->p_type != ELF_PT_LOAD)
            continue ;
        if (ph->p_filesz > ph->p_memsz) {
            ret = -E_INVAL_ELF;
            goto bad_cleanup_mmap;
        }
        vm_flags = 0;
        perm |= PTE_U;
        if (ph->p_flags & ELF_PF_X) vm_flags |= VM_EXEC;
        if (ph->p_flags & ELF_PF_W) vm_flags |= VM_WRITE;
        if (ph->p_flags & ELF_PF_R) vm_flags |= VM_READ;
        if (vm_flags & VM_WRITE) perm |= PTE_W;
        if ((ret = mm_map(mm, ph->p_va, ph->p_memsz, vm_flags, NULL)) != 0)
            goto bad_cleanup_mmap;
        off_t offset = ph->p_offset;
        size_t off, size;
        uintptr_t start = ph->p_va, end, la = ROUNDDOWN_2N(start, PGSHIFT);
        end = ph->p_va + ph->p_filesz;
        while (start < end) {
            if ((page = pgdir_alloc_page(mm->pgdir, la, perm)) == NULL) {
                ret = -E_NO_MEM;
                goto bad_cleanup_mmap;
            }
            off = start - la, size = PGSIZE - off, la += PGSIZE;
            if (end < la)
                size -= la - end;
            if ((ret = load_icode_read(fd, page2kva(page) + off, size, offset)) != 0)
                goto bad_cleanup_mmap;
            fence_i(page2kva(page) + off, size);
            start += size, offset += size;
        }
        end = ph->p_va + ph->p_memsz;
        if (start < la) {
            if (start >= end)
                continue ;
            off = start + PGSIZE - la, size = PGSIZE - off;
            if (end < la)
                size -= la - end;
            memset(page2kva(page) + off, 0, size);
            fence_i(page2kva(page) + off, size);
            start += size;
            assert((end < la && start == end) || (end >= la && start == la));
        }
        while (start < end) {
            if ((page = pgdir_alloc_page(mm->pgdir, la, perm)) == NULL) {
                ret = -E_NO_MEM;
                goto bad_cleanup_mmap;
            }
            off = start - la, size = PGSIZE - off, la += PGSIZE;
            if (end < la)
                size -= la - end;
            memset(page2kva(page) + off, 0, size);
            fence_i(page2kva(page) + off, size);
            start += size;
        }
    }
    sysfile_close(fd);
    // (4) setup user stack
    vm_flags = VM_READ | VM_WRITE | VM_STACK;
    if ((ret = mm_map(mm, USTACKTOP - USTACKSIZE, USTACKSIZE, vm_flags, NULL)) != 0)
        goto bad_cleanup_mmap;
    // (5) setup current process's mm, cr3, reset pgdir
    mm_count_inc(mm);
    current->mm = mm;
    current->cr3 = PADDR(mm->pgdir);
    lcr3(PADDR(mm->pgdir));
    // (6) put parameters into user stack
    uintptr_t stacktop = USTACKTOP - argc * PGSIZE;
    char **uargv = (char **)(stacktop - argc * sizeof(char *));
    int i;
    for (i = 0; i < argc; i ++)
        uargv[i] = strcpy((char *)(stacktop + i * PGSIZE), kargv[i]);
    // (7) setup trapframe for user environment
    struct trapframe *tf = current->tf;
    memset(tf, 0, sizeof(struct trapframe));
    tf->tf_era = elf->e_entry;
    tf->tf_regs.reg_r[LOONGARCH_REG_SP] = USTACKTOP;
    uint32_t status = 0;
    status |= PLV_USER;
    status |= CSR_CRMD_IE;
    tf->tf_prmd = status;
    tf->tf_regs.reg_r[LOONGARCH_REG_A0] = argc;
    tf->tf_regs.reg_r[LOONGARCH_REG_A1] = (uint32_t)uargv;
    ret = 0;
    // (8) cleanup on failure
out:
    return ret;
bad_cleanup_mmap:
    panic("bad_cleanup_mmap");
    exit_mmap(mm);
bad_elf_cleanup_pgdir:
    panic("bad_elf_cleanup_pgdir");
    put_pgdir(mm);
bad_pgdir_cleanup_mm:
    panic("bad_pgdir_cleanup_mm");
    mm_destroy(mm);
bad_mm:
    panic("bad_mm");
    goto out;'''.split('\n')
L[e:e] = new
open(f, 'w').write('\n'.join(L))
print('PATCHED')
