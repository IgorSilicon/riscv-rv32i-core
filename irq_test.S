.section .text
.globl _start

_start:
    # 1. Postavi vektorski mtvec (base = 0x8000_0100, mode = 1 -> 0x8000_0101)
    li   t0, 0x80000101
    csrw mtvec, t0

    # 2. Omoguci MTIE (bit 7) i MEIE (bit 11) u mie, ali jos NE ukljucuj mstatus.MIE
    li   t0, (1 << 11) | (1 << 7)
    csrw mie, t0

    li   s0, 0          # brojac timer prekida
    li   s1, 0          # brojac external prekida
    li   s2, 0          # kontrolni zbir iz glavne petlje

    # 3. Zatrazimo preko MMIO (0x8000_1004) da testbench podigne irq_timer_i = 1
    li   t1, 0x80001004
    li   t2, 1          # bit 0 = timer IRQ
    sw   t2, 0(t1)

    # Dok je mstatus.MIE == 0, prekid NE SME da se desi!
    addi s2, s2, 10
    bne  s0, zero, fail # ako je s0 != 0, prekid je prosao dok je bio maskiran!

    # 4. Sada ukljuci globalni mstatus.MIE (bit 3) -> odmah ulazi u timer_handler!
    csrsi mstatus, 8

    # Nakon mret-a nastavlja ovde:
    addi s2, s2, 20

    # 5. Test prioriteta: podigni istovremeno i Timer (bit 0) i External (bit 1) -> ukupno 3
    li   t2, 3
    sw   t2, 0(t1)
    nop
    nop

    # Provera svih rezultata:
    # s0 (timer handler) mora biti 1, s1 (external handler) mora biti 1, s2 mora biti 30
    li   t3, 1
    bne  s0, t3, fail
    bne  s1, t3, fail
    li   t3, 30
    bne  s2, t3, fail

pass:
    li   t0, 0x80001000
    li   t1, 1
    sw   t1, 0(t0)
1:  j    1b

fail:
    li   t0, 0x80001000
    li   t1, 3          # test case #1 failed
    sw   t1, 0(t0)
1:  j    1b

# ==============================================================================
# Vektorska tabela prekida poravnata na 0x8000_0100
# ==============================================================================
.balign 256
vector_table:
    j    fail               # cause 0: reserved
    j    fail               # cause 1: S-software
    j    fail               # cause 2: reserved
    j    fail               # cause 3: M-software
    j    fail               # cause 4: reserved
    j    fail               # cause 5: S-timer
    j    fail               # cause 6: reserved
    j    timer_handler      # cause 7: M-timer (offset 7 * 4 = 28 = 0x1C)
    j    fail               # cause 8: reserved
    j    fail               # cause 9: S-external
    j    fail               # cause 10: reserved
    j    ext_handler        # cause 11: M-external (offset 11 * 4 = 44 = 0x2C)

timer_handler:
    csrr t4, mcause
    li   t5, 0x80000007     # interrupt bit (31) = 1, cause = 7
    bne  t4, t5, fail
    addi s0, s0, 1
    # Ugasi timer IRQ preko MMIO
    li   t4, 0x80001004
    sw   zero, 0(t4)
    mret

ext_handler:
    csrr t4, mcause
    li   t5, 0x8000000b     # interrupt bit (31) = 1, cause = 11
    bne  t4, t5, fail
    addi s1, s1, 1
    # Ugasi sve IRQ linije preko MMIO
    li   t4, 0x80001004
    sw   zero, 0(t4)
    mret
