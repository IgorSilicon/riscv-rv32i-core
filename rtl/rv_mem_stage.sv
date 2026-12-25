// =============================================================================
// Module      : rv_mem_stage
// Description : Memory Access (MEM) pipeline stage — data memory interface,
//               CSR file integration, precise synchronous exception & async
//               interrupt commit point, MEM forwarding, and MEM/WB register.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_mem_stage (
    input  logic        clk_i,
    input  logic        rstn_i,

    // Pipeline control
    input  logic        flush_i,

    // From EX/MEM pipeline register
    input  ex_mem_t     ex_mem_i,

    // Data memory interface
    input  logic [31:0] dmem_rdata_i,
    output logic        dmem_en_o,
    output logic [3:0]  dmem_wstrb_o,
    output logic [31:0] dmem_addr_o,
    output logic [31:0] dmem_wdata_o,

    // External interrupt inputs (active-high level)
    input  logic        irq_timer_i,
    input  logic        irq_external_i,
    input  logic        irq_software_i,

    // Retired instruction pulse (from WB stage)
    input  logic        wb_instret_inc_i,

    // Forwarding data back to EX stage
    output logic [31:0] mem_fwd_data_o,

    // Trap / MRET redirect outputs (to rv_pc and rv_hazard)
    output logic        trap_redirect_o,
    output logic [31:0] trap_target_o,

    // To MEM/WB pipeline register
    output mem_wb_t     mem_wb_o
);

    // 1. Load/Store Unit (suppress memory ops if an earlier exception is pending)
    logic [31:0] lsu_rdata;
    logic        load_misaligned;
    logic        store_misaligned;
    logic        mem_read_en;
    logic        mem_write_en;

    assign mem_read_en  = ex_mem_i.valid && !ex_mem_i.exc_valid && ex_mem_i.mem_read;
    assign mem_write_en = ex_mem_i.valid && !ex_mem_i.exc_valid && ex_mem_i.mem_write;

    // LSU instance
    rv_lsu u_lsu (
        .mem_read_i         (mem_read_en),
        .mem_write_i        (mem_write_en),
        .funct3_i           (ex_mem_i.funct3),
        .addr_i             (ex_mem_i.alu_result),
        .wdata_i            (ex_mem_i.rs2_data),
        .dmem_rdata_i       (dmem_rdata_i),
        .dmem_en_o          (dmem_en_o),
        .dmem_wstrb_o       (dmem_wstrb_o),
        .dmem_addr_o        (dmem_addr_o),
        .dmem_wdata_o       (dmem_wdata_o),
        .rd_data_o          (lsu_rdata),
        .load_misaligned_o  (load_misaligned),
        .store_misaligned_o (store_misaligned)
    );

    // 2. Trap & Interrupt Controller (single precise commit point in MEM)
    logic        irq_pending;
    exc_cause_t  irq_cause;
    logic        csr_illegal;
    logic        sync_exc_valid;
    exc_cause_t  sync_exc_cause;
    logic [31:0] sync_exc_tval;
    logic        take_irq;
    logic        take_mret;
    logic        trap_enter;
    logic        trap_is_irq;
    exc_cause_t  trap_cause;
    logic [31:0] trap_tval;
    logic [31:0] csr_trap_target;
    logic [31:0] csr_mepc;

    // Combine earlier IF/ID/EX exceptions with MEM load/store/CSR exceptions
    always_comb begin
        sync_exc_valid = 1'b0;
        sync_exc_cause = EXC_ILLEGAL_INSTR;
        sync_exc_tval  = 32'd0;

        if (ex_mem_i.valid) begin
            if (ex_mem_i.exc_valid) begin
                sync_exc_valid = 1'b1;
                sync_exc_cause = ex_mem_i.exc_cause;
                sync_exc_tval  = ex_mem_i.exc_tval;
            end else if (load_misaligned) begin
                sync_exc_valid = 1'b1;
                sync_exc_cause = EXC_LOAD_MISALIGNED;
                sync_exc_tval  = ex_mem_i.alu_result;
            end else if (store_misaligned) begin
                sync_exc_valid = 1'b1;
                sync_exc_cause = EXC_STORE_MISALIGNED;
                sync_exc_tval  = ex_mem_i.alu_result;
            end else if (csr_illegal) begin
                sync_exc_valid = 1'b1;
                sync_exc_cause = EXC_ILLEGAL_INSTR;
                sync_exc_tval  = 32'd0;
            end
        end
    end

    // Take asynchronous interrupts on any valid instruction in MEM (when no sync exception)
    assign take_irq        = ex_mem_i.valid && !sync_exc_valid && irq_pending;
    assign take_mret       = ex_mem_i.valid && !sync_exc_valid && !irq_pending && ex_mem_i.mret;

    assign trap_enter      = sync_exc_valid || take_irq;
    assign trap_is_irq     = take_irq;
    assign trap_cause      = take_irq ? irq_cause : sync_exc_cause;
    assign trap_tval       = take_irq ? 32'd0     : sync_exc_tval;

    assign trap_redirect_o = trap_enter || take_mret;
    assign trap_target_o   = take_mret ? csr_mepc : csr_trap_target;

    // 3. Control & Status Register File
    logic [31:0] csr_rdata;
    logic        csr_en_req;

// Gate CSR access on prior exceptions only (not trap_enter) to avoid a combinational loop with csr_illegal_o
    assign csr_en_req = ex_mem_i.valid && !ex_mem_i.exc_valid && ex_mem_i.csr_en;

    rv_csr u_csr (
        .clk_i          (clk_i),
        .rstn_i         (rstn_i),
        .csr_en_i       (csr_en_req),
        .csr_op_i       (ex_mem_i.csr_op),
        .csr_use_imm_i  (ex_mem_i.csr_use_imm),
        .csr_addr_i     (ex_mem_i.csr_addr),
        .rs1_data_i     (ex_mem_i.rs1_data),
        .zimm_i         (ex_mem_i.rs1_addr),
        .csr_rdata_o    (csr_rdata),
        .irq_timer_i    (irq_timer_i),
        .irq_external_i (irq_external_i),
        .irq_software_i (irq_software_i),
        .trap_enter_i   (trap_enter),
        .trap_is_irq_i  (trap_is_irq),
        .trap_cause_i   (trap_cause),
        .trap_pc_i      (ex_mem_i.pc),
        .trap_tval_i    (trap_tval),
        .mret_i         (take_mret),
        .instret_inc_i  (wb_instret_inc_i),
        .trap_target_o  (csr_trap_target),
        .mepc_o         (csr_mepc),
        .irq_pending_o  (irq_pending),
        .irq_cause_o    (irq_cause),
        .csr_illegal_o  (csr_illegal)
    );

    // 4. MEM -> EX Forwarding Data Mux (handles ALU, PC+4, and CSR reads)
    always_comb begin
        unique case (ex_mem_i.wb_sel)
            WB_PC4:  mem_fwd_data_o = ex_mem_i.pc4;
            WB_CSR:  mem_fwd_data_o = csr_rdata;
            default: mem_fwd_data_o = ex_mem_i.alu_result;
        endcase
    end

    // 5. MEM/WB Pipeline Register
    mem_wb_t mem_wb_q;
    logic    suppress_wb;

    assign suppress_wb = trap_enter || take_mret;

    always_ff @(posedge clk_i) begin
        if (!rstn_i || flush_i) begin
            mem_wb_q <= '0;
        end else begin
            mem_wb_q.valid      <= ex_mem_i.valid && !trap_enter;
            mem_wb_q.pc4        <= ex_mem_i.pc4;
            mem_wb_q.alu_result <= ex_mem_i.alu_result;
            mem_wb_q.mem_rdata  <= lsu_rdata;
            mem_wb_q.csr_rdata  <= csr_rdata;
            mem_wb_q.rd_addr    <= ex_mem_i.rd_addr;
            mem_wb_q.reg_write  <= ex_mem_i.valid && !suppress_wb && ex_mem_i.reg_write;
            mem_wb_q.wb_sel     <= ex_mem_i.wb_sel;
        end
    end

    assign mem_wb_o = mem_wb_q;

endmodule
