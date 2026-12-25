# RV32I + Zicsr 5-Stage Pipelined RISC-V Core

A clean, fully synthesizable 32-bit RISC-V processor core written in SystemVerilog, implementing the **RV32I** base integer instruction set and **Zicsr** Machine-mode privileged architecture.

---

## Features

- **5-Stage In-Order Pipeline:** `IF` -> `ID` -> `EX` -> `MEM` -> `WB` with full hazard handling.
- **Complete RV32I Base ISA:** All 37 base integer instructions (ALU, branches, jumps, byte/halfword/word loads and stores, `LUI`, `AUIPC`, `FENCE`).
- **Zicsr & Machine-Mode Privileged Architecture:**
  - Full `CSRRW`, `CSRRS`, `CSRRC`, `CSRRWI`, `CSRRSI`, `CSRRCI` support with read-only CSR violation checks.
  - Implemented CSRs: `mstatus`, `misa`, `mie`, `mtvec`, `mscratch`, `mepc`, `mcause`, `mtval`, `mip`, `mcycle`/`mcycleh`, `minstret`/`minstreth`, and `mvendorid`/`marchid`/`mimpid`/`mhartid`.
- **Precise Exceptions & Interrupts:**
  - Synchronous exceptions committed at a single point in `MEM`: instruction address misaligned (both PC and branch/jump targets), illegal instruction, breakpoint (`EBREAK`), environment call (`ECALL`), and load/store address misaligned.
  - Asynchronous Machine-mode interrupts (`MEI`, `MSI`, `MTI`) with priority arbitration (`MEI > MSI > MTI`), global/individual masking (`mstatus.MIE` and `mie`), direct and vectored `mtvec` modes, and `MRET` return.
- **Data & Control Hazard Resolution:**
  - Full `EX/MEM -> EX` and `MEM/WB -> EX` operand forwarding plus same-cycle `WB -> ID` register bypass.
  - Automatic 1-cycle stall on load-use and CSR-read data hazards.
  - Pipeline flush on taken branches/jumps (`EX`) and traps/`MRET` (`MEM`).
- **Verified & Synthesizable:**
  - **50 / 50** passing tests on the official `riscv-tests` suite (`rv32ui-p-*` and `rv32mi-p-*`).
  - Custom vectored interrupt & priority test (`irq_test.S`).
  - Zero lint warnings under `verilator --lint-only -Wall` and zero inferred latches in Yosys synthesis.

---

## Architecture Overview

```text
+-------+     +-------+     +-------+     +-------+     +-------+

|  IF   | --> |  ID   | --> |  EX   | --> |  MEM  | --> |  WB   |
|       |     |       |     |       |     |       |     |       |
|  PC   |     | Dec   |     |  ALU  |     |  LSU  |     |  Mux  |
| IMEM  |     | ImmGen|     | Branch|     |  CSR  |     |       |
|       |     |RegFile|     |Target |     | Trap  |     |       |
+-------+     +-------+     +-------+     +-------+     +-------+
    ^             ^             ^             |             |

    |             |             +--- Forward -+-------------+
    |             +------------- WB Bypass -----------------+
    +----------------------- Redirect / Flush --------------+
                      (Hazard & Forwarding Unit)
```

---

## Repository Structure

- **`rtl/`** — Synthesizable SystemVerilog RTL modules (`rv_pkg.sv` through `rv_core.sv`).
- **`tb/`** — Self-checking Verilator testbench (`tb_rv_core.sv`).
- **`tests/`** — Custom assembly verification programs (`irq_test.S`).
- **`Makefile`** — Automation for simulation (`test`, `irq`), linting (`lint`), and Yosys synthesis (`synth`).

---

## Prerequisites

- **Verilator** (`>= 5.0`)
- **RISC-V GNU Toolchain** (`riscv64-elf-gcc`, `riscv64-elf-objcopy`, `riscv64-elf-nm`)
- **Yosys** & **sv2v** *(optional, for synthesis verification)*

On macOS via Homebrew:
```bash
brew install verilator riscv64-elf-gcc yosys sv2v
```

---

## Getting Started

### 1. Clone Official `riscv-tests` (for ISA regression)
```bash
git clone --recursive https://github.com/riscv-software-src/riscv-tests.git
make -C riscv-tests/isa RISCV_PREFIX=riscv64-elf- XLEN=32 rv32ui rv32mi
```
*(Note: If `rv32ui-v-*` virtual-memory tests fail due to bare-metal headers, build the physical-mode targets directly: `make -C riscv-tests/isa RISCV_PREFIX=riscv64-elf- XLEN=32 $(grep -o 'rv32[um]i-p-[a-z0-9_]*' riscv-tests/isa/Makefile | sort -u)`.)*

### 2. Run Verification & Checks
```bash
# Run all 50 official RV32I + Zicsr compliance tests
make test

# Run custom vectored interrupt & priority test
make irq

# Run strict Verilator RTL lint check
make lint

# Run synthesizability & zero-latch check via sv2v + Yosys
make synth

# Clean build artifacts
make clean
```

---

## Synthesis Summary (Yosys)

Synthesized with `sv2v` + `Yosys` (`techmap` generic cell library):

| Metric | Value |
| :--- | :--- |
| **Inferred Latches (`$_DLATCH_`)** | **0** |
| **Flip-Flop Bits** | **2,089** (1,024 RegFile + 743 Pipeline + 290 CSR + 32 PC) |
| **Total Logic Cells** | **12,802** |

---

## License

This project is open-source and available under the MIT License.
