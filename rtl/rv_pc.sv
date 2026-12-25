// =============================================================================
// Module      : rv_pc
// Description : Program Counter (PC) register with synchronous reset, stall,
//               branch/jump/trap redirect, and 4-byte alignment check.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_pc #(
    parameter logic [31:0] RV_RESET_ADDR = RV_DEFAULT_RESET_ADDR
) (
    input logic        clk_i,
    input logic        rstn_i,
    input logic        pc_stall_i,
    input logic        pc_redirect_i,
    input logic [31:0] pc_target_i,
    
    output logic [31:0] pc_o,
    output logic [31:0] pc_plus4_o,
    output logic        pc_misaligned_o
);

    logic [31:0] pc_q, pc_next;
    
    assign pc_plus4_o = pc_q + 32'd4;
    
    // PC next value
    always_comb begin
        if (pc_redirect_i) begin
            pc_next = pc_target_i;
        end else if (pc_stall_i) begin
            pc_next = pc_q;
        end else begin
            pc_next = pc_q + 32'd4;
        end
    end
    
    // PC register
    always_ff @(posedge clk_i) begin
        if (!rstn_i) begin
            pc_q <= RV_RESET_ADDR;
        end else begin
            pc_q <= pc_next;
        end
    end
    
    assign pc_o            = pc_q;
    assign pc_misaligned_o = (pc_q[1:0] != 2'b00);
    
endmodule