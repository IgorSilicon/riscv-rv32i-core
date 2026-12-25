// =============================================================================
// Module      : rv_csr
// Description : Machine-mode Control & Status Register (CSR) file implementing
//               Zicsr read/write/set/clear operations, performance counters
//               (mcycle/minstret), trap entry/MRET state updates, and vectoring.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_csr (
    input  logic        clk_i,
    input  logic        rstn_i,

    // CSR read/write (MEM stage)
    input  logic        csr_en_i,
    input  csr_op_t     csr_op_i,
    input  logic        csr_use_imm_i,
    input  logic [11:0] csr_addr_i,
    input  logic [31:0] rs1_data_i,
    input  logic [4:0]  zimm_i,
    output logic [31:0] csr_rdata_o,

    // External interrupt inputs (active-high level)
    input  logic        irq_timer_i,
    input  logic        irq_external_i,
    input  logic        irq_software_i,

    // Trap & MRET controls (from hazard/trap unit in MEM)
    input  logic        trap_enter_i,
    input  logic        trap_is_irq_i,
    input  exc_cause_t  trap_cause_i,
    input  logic [31:0] trap_pc_i,
    input  logic [31:0] trap_tval_i,
    input  logic        mret_i,
    input  logic        instret_inc_i,

    // Outputs to control flow
    output logic [31:0] trap_target_o,
    output logic [31:0] mepc_o,
    output logic        irq_pending_o,
    output exc_cause_t  irq_cause_o,
    output logic        csr_illegal_o
);

    logic [31:0] mstatus_q;
    logic [31:0] mie_q;
    logic [31:0] mtvec_q;
    logic [31:0] mscratch_q;
    logic [31:0] mepc_q;
    logic [31:0] mcause_q;
    logic [31:0] mtval_q;
    logic [63:0] mcycle_q;
    logic [63:0] minstret_q;

    logic [31:0] mip_comb;
    logic [31:0] csr_wdata;
    logic [31:0] csr_new_val;
    logic        csr_do_write;

    logic        csr_addr_valid;
    logic        csr_ro_violation;

    // Pending interrupts masked by MIE and MIE bit in mstatus
    always_comb begin
        mip_comb      = 32'd0;
        mip_comb[3]   = irq_software_i;
        mip_comb[7]   = irq_timer_i;
        mip_comb[11]  = irq_external_i;

        if (mip_comb[11] && mie_q[11])      irq_cause_o = exc_cause_t'(4'd11); // MEI
        else if (mip_comb[3] && mie_q[3])   irq_cause_o = exc_cause_t'(4'd3);  // MSI
        else                                irq_cause_o = exc_cause_t'(4'd7);  // MTI

        irq_pending_o = mstatus_q[3] && ((mip_comb & mie_q) != 32'd0);
    end

    // Read mux & address validation
    always_comb begin
        csr_rdata_o    = 32'd0;
        csr_addr_valid = 1'b1;
        case (csr_addr_i)
            CSR_MSTATUS:   csr_rdata_o = mstatus_q;
            CSR_MISA:      csr_rdata_o = 32'h4000_0100;
            CSR_MIE:       csr_rdata_o = mie_q;
            CSR_MTVEC:     csr_rdata_o = mtvec_q;
            CSR_MSCRATCH:  csr_rdata_o = mscratch_q;
            CSR_MEPC:      csr_rdata_o = mepc_q;
            CSR_MCAUSE:    csr_rdata_o = mcause_q;
            CSR_MTVAL:     csr_rdata_o = mtval_q;
            CSR_MIP:       csr_rdata_o = mip_comb;
            CSR_MCYCLE:    csr_rdata_o = mcycle_q[31:0];
            CSR_MCYCLEH:   csr_rdata_o = mcycle_q[63:32];
            CSR_MINSTRET:  csr_rdata_o = minstret_q[31:0];
            CSR_MINSTRETH: csr_rdata_o = minstret_q[63:32];
            CSR_MVENDORID,
            CSR_MARCHID,
            CSR_MIMPID,
            CSR_MHARTID:   csr_rdata_o = 32'd0;
            default: begin
                csr_rdata_o    = 32'd0;
                csr_addr_valid = 1'b0;
            end
        endcase
    end

    // Read-only CSR write violation (bits [11:10] == 2'b11)
    // RISC-V CSR encoding: bits [11:10] == 2'b11 indicate read-only CSRs; writes (or non-zero set/clear) raise illegal instruction
    assign csr_ro_violation = (csr_addr_i[11:10] == 2'b11) &&
                              ((csr_op_i == CSR_OP_RW) ||
                               (csr_use_imm_i ? (zimm_i != 5'd0) : (rs1_data_i != 32'd0)));

    assign csr_illegal_o = csr_en_i && (!csr_addr_valid || csr_ro_violation);

    // Write operand & CSR operation
    always_comb begin
        csr_wdata    = csr_use_imm_i ? {27'd0, zimm_i} : rs1_data_i;
        csr_new_val  = csr_rdata_o;
        csr_do_write = 1'b0;

        if (csr_en_i && !trap_enter_i && !csr_illegal_o) begin
            unique case (csr_op_i)
                CSR_OP_RW: begin
                    csr_new_val  = csr_wdata;
                    csr_do_write = 1'b1;
                end
                CSR_OP_RS: begin
                    csr_new_val  = csr_rdata_o | csr_wdata;
                    csr_do_write = (csr_wdata != 32'd0);
                end
                CSR_OP_RC: begin
                    csr_new_val  = csr_rdata_o & ~csr_wdata;
                    csr_do_write = (csr_wdata != 32'd0);
                end
                default: begin
                    csr_new_val  = csr_rdata_o;
                    csr_do_write = 1'b0;
                end
            endcase
        end
    end

    // Trap target calculation (direct or vectored interrupt)
    always_comb begin
        logic [31:0] base;
        base = {mtvec_q[31:2], 2'b00};
        if (mtvec_q[0] && trap_is_irq_i)
            trap_target_o = base + ({26'd0, trap_cause_i, 2'b00});
        else
            trap_target_o = base;
    end

    assign mepc_o = mepc_q;

    always_ff @(posedge clk_i) begin
        if (!rstn_i) begin
            mstatus_q  <= 32'h0000_1800; // MPP = 2'b11 (Machine mode)
            mie_q      <= 32'd0;
            mtvec_q    <= 32'd0;
            mscratch_q <= 32'd0;
            mepc_q     <= 32'd0;
            mcause_q   <= 32'd0;
            mtval_q    <= 32'd0;
            mcycle_q   <= 64'd0;
            minstret_q <= 64'd0;
        end else begin
            // Free-running cycle and retired-instruction counters
            mcycle_q <= mcycle_q + 64'd1;
            if (instret_inc_i) begin
                minstret_q <= minstret_q + 64'd1;
            end

            if (trap_enter_i) begin
                // Save current MIE into MPIE, clear MIE, keep MPP=M
                mstatus_q[7]     <= mstatus_q[3];
                mstatus_q[3]     <= 1'b0;
                mstatus_q[12:11] <= 2'b11;

                mepc_q   <= {trap_pc_i[31:2], 2'b00};
                mcause_q <= {trap_is_irq_i, 27'd0, trap_cause_i};
                mtval_q  <= trap_tval_i;

            end else if (mret_i) begin
                // Restore MIE from MPIE, set MPIE=1, keep MPP=M
                mstatus_q[3]     <= mstatus_q[7];
                mstatus_q[7]     <= 1'b1;
                mstatus_q[12:11] <= 2'b11;

            end else if (csr_do_write) begin
                case (csr_addr_i)
                    CSR_MSTATUS: begin
                        mstatus_q[3]     <= csr_new_val[3];  // MIE
                        mstatus_q[7]     <= csr_new_val[7];  // MPIE
                        mstatus_q[12:11] <= 2'b11;           // M-mode only
                    end
                    CSR_MIE: begin
                        mie_q[3]  <= csr_new_val[3];         // MSIE
                        mie_q[7]  <= csr_new_val[7];         // MTIE
                        mie_q[11] <= csr_new_val[11];        // MEIE
                    end
                    CSR_MTVEC:    mtvec_q    <= {csr_new_val[31:2], 1'b0, csr_new_val[0]};
                    CSR_MSCRATCH: mscratch_q <= csr_new_val;
                    CSR_MEPC:     mepc_q     <= {csr_new_val[31:2], 2'b00};
                    CSR_MCAUSE:   mcause_q   <= csr_new_val;
                    CSR_MTVAL:    mtval_q    <= csr_new_val;
                    CSR_MCYCLE:   mcycle_q[31:0]    <= csr_new_val;
                    CSR_MCYCLEH:  mcycle_q[63:32]   <= csr_new_val;
                    CSR_MINSTRET: minstret_q[31:0]  <= csr_new_val;
                    CSR_MINSTRETH:minstret_q[63:32] <= csr_new_val;
                    default: ;
                endcase
            end
        end
    end
    wire _unused_ok = &{1'b0, trap_pc_i[1:0]};

endmodule
