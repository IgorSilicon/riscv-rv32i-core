// =============================================================================
// Module      : rv_wb_stage
// Description : Writeback (WB) pipeline stage — selects final register write
//               data (ALU, load memory, PC+4, or CSR) and retired instruction
//               increment pulse for minstret.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_wb_stage (
    // From MEM/WB pipeline register
    input  mem_wb_t     mem_wb_i,

    // To top-level rv_regfile write port & rv_hazard
    output logic        wb_reg_write_o,
    output logic [4:0]  wb_rd_addr_o,
    output logic [31:0] wb_rd_data_o,

    // To rv_csr (retired instruction counter increment)
    output logic        wb_instret_inc_o
);

    // Writeback result multiplexer
    always_comb begin
        unique case (mem_wb_i.wb_sel)
            WB_MEM:  wb_rd_data_o = mem_wb_i.mem_rdata;
            WB_PC4:  wb_rd_data_o = mem_wb_i.pc4;
            WB_CSR:  wb_rd_data_o = mem_wb_i.csr_rdata;
            default: wb_rd_data_o = mem_wb_i.alu_result; // WB_ALU
        endcase
    end

    // Register file write enable & destination address
    assign wb_reg_write_o   = mem_wb_i.valid && mem_wb_i.reg_write;
    assign wb_rd_addr_o     = mem_wb_i.rd_addr;

    // Increment minstret for every valid non-trapping instruction reaching WB
    assign wb_instret_inc_o = mem_wb_i.valid;

endmodule