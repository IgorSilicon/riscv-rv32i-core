// =============================================================================
// Module      : rv_if_stage
// Description : Instruction Fetch (IF) pipeline stage — drives instruction
//               memory requests, catches misaligned PC exceptions, and
//               latches the IF/ID pipeline register.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_if_stage #(
    parameter logic [31:0] RV_RESET_ADDR = RV_DEFAULT_RESET_ADDR
) (
    input logic         clk_i,
    input logic         rstn_i,
    
    input logic         stall_i,
    input logic         flush_i,
    input logic         pc_redirect_i,
    input logic [31:0]  pc_target_i,
    
    input logic [31:0]  imem_rdata_i,
    output logic        imem_en_o,
    output logic [31:0] imem_addr_o,
    
    output if_id_t      if_id_o
);

    logic [31:0] pc;
    logic [31:0] pc_plus4;
    logic        pc_misaligned;
    if_id_t      if_id_q;
    
    // PC instance
    rv_pc #(
        .RV_RESET_ADDR (RV_RESET_ADDR)
    ) u_pc (
        .clk_i           (clk_i),
        .rstn_i          (rstn_i),
        .pc_stall_i      (stall_i),
        .pc_redirect_i   (pc_redirect_i),
        .pc_target_i     (pc_target_i),
         
        .pc_o            (pc),
        .pc_plus4_o      (pc_plus4),
        .pc_misaligned_o (pc_misaligned)
    );
    
    // Instruction memory request
    assign imem_en_o   = !stall_i && !pc_misaligned;
    assign imem_addr_o = pc;
    
    // IF/ID pipeline register
    always_ff @(posedge clk_i) begin
        if (!rstn_i || flush_i) begin
            if_id_q            <= '0;
            if_id_q.instr      <= RV_NOP_INSTR;
            if_id_q.exc_cause  <= EXC_INSTR_MISALIGNED;
        end else if (!stall_i) begin
            if_id_q.valid      <= 1'b1;
            if_id_q.pc         <= pc;
            if_id_q.pc4        <= pc_plus4;
            if_id_q.instr      <= pc_misaligned ? RV_NOP_INSTR : imem_rdata_i;
            if_id_q.exc_valid  <= pc_misaligned;
            if_id_q.exc_cause  <= EXC_INSTR_MISALIGNED;
            if_id_q.exc_tval   <= pc_misaligned ? pc : 32'd0;
        end
    end
    
    assign if_id_o = if_id_q;

endmodule