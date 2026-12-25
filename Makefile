# ==============================================================================
# RISC-V RV32I + Zicsr 5-Stage Pipelined Core Makefile
# ==============================================================================

TOP_CORE   := rv_core
TOP_TB     := tb_rv_core

RTL_DIR    := rtl
TB_DIR     := tb
TEST_DIR   := tests

RTL_SRCS   := $(RTL_DIR)/rv_pkg.sv \
              $(RTL_DIR)/rv_pc.sv \
              $(RTL_DIR)/rv_if_stage.sv \
              $(RTL_DIR)/rv_decoder.sv \
              $(RTL_DIR)/rv_imm_gen.sv \
              $(RTL_DIR)/rv_regfile.sv \
              $(RTL_DIR)/rv_id_stage.sv \
              $(RTL_DIR)/rv_alu.sv \
              $(RTL_DIR)/rv_branch.sv \
              $(RTL_DIR)/rv_ex_stage.sv \
              $(RTL_DIR)/rv_lsu.sv \
              $(RTL_DIR)/rv_csr.sv \
              $(RTL_DIR)/rv_mem_stage.sv \
              $(RTL_DIR)/rv_wb_stage.sv \
              $(RTL_DIR)/rv_hazard.sv \
              $(RTL_DIR)/rv_core.sv

TB_SRCS    := $(TB_DIR)/tb_rv_core.sv

VERILATOR  := verilator
OBJCOPY    := riscv64-elf-objcopy
NM         := riscv64-elf-nm
SV2V       := sv2v
YOSYS      := yosys

SIM_BIN    := obj_dir/V$(TOP_TB)
ISA_DIR    := riscv-tests/isa
HEX_DIR    := hex_tests
SYNTH_V    := rv_core_synth.v

# Standard RV32I + Zicsr tests expected to pass
# (Excludes ma_data since core traps on misaligned access, and breakpoint since Sdtrig is omitted)
UI_ELFS    := $(filter-out %.dump %.d %ma_data, $(wildcard $(ISA_DIR)/rv32ui-p-*))
MI_ELFS    := $(filter-out %.dump %.d %breakpoint, $(wildcard $(ISA_DIR)/rv32mi-p-*))
TEST_ELFS  := $(UI_ELFS) $(MI_ELFS)

.PHONY: all build test lint synth clean irq

all: test

# 1. Compile Verilator simulation binary
build: $(SIM_BIN)

$(SIM_BIN): $(RTL_SRCS) $(TB_SRCS)
	$(VERILATOR) --binary -Wall -Wno-fatal $(RTL_SRCS) $(TB_SRCS) --top-module $(TOP_TB)

# 2. Run full official riscv-tests regression
test: build
	@mkdir -p $(HEX_DIR)
	@pass=0; fail=0; \
	for elf in $(TEST_ELFS); do \
		name=$$(basename "$$elf"); \
		tohost=$$($(NM) "$$elf" | awk '/ tohost$$/ {print $$1}'); \
		$(OBJCOPY) -O verilog --change-addresses=-0x80000000 "$$elf" "$(HEX_DIR)/$${name}.hex"; \
		out=$$($(SIM_BIN) +HEX="$(HEX_DIR)/$${name}.hex" +TOHOST="$$tohost" 2>&1 || true); \
		res=$$(echo "$$out" | grep -E "\[PASS\]|\[FAIL\]|\[TIMEOUT\]" | head -n 1); \
		echo "$$res"; \
		if echo "$$res" | grep -q "\[PASS\]"; then \
			pass=$$((pass + 1)); \
		else \
			fail=$$((fail + 1)); \
		fi; \
	done; \
	echo "=========================================="; \
	echo "SUMMARY: $$pass PASSED, $$fail FAILED"; \
	echo "=========================================="; \
	[ $$fail -eq 0 ]

# 3. Strict RTL lint check (core only)
lint:
	$(VERILATOR) --lint-only -Wall -Wno-EOFNEWLINE -Wno-IMPORTSTAR -Wno-UNUSEDPARAM \
		$(RTL_SRCS) --top-module $(TOP_CORE)

# 4. Synthesizability & latch check via sv2v + Yosys
synth:
	$(SV2V) $(RTL_SRCS) > $(SYNTH_V)
	$(YOSYS) -p "read_verilog $(SYNTH_V); hierarchy -check -top $(TOP_CORE); proc; opt; fsm; opt; memory; opt; techmap; opt; stat"
	@rm -f $(SYNTH_V)

# 5. Remove generated build artifacts
clean:
	rm -rf obj_dir $(HEX_DIR) $(SYNTH_V)

# 6. Run custom vectored interrupt & priority test
irq: build
	@mkdir -p $(HEX_DIR)
	riscv64-elf-gcc -march=rv32i_zicsr -mabi=ilp32 -nostdlib -Ttext=0x80000000 $(TEST_DIR)/irq_test.S -o $(HEX_DIR)/irq_test.elf
	$(OBJCOPY) -O verilog --change-addresses=-0x80000000 $(HEX_DIR)/irq_test.elf $(HEX_DIR)/irq_test.hex
	$(SIM_BIN) +HEX="$(HEX_DIR)/irq_test.hex" +TOHOST=80001000
