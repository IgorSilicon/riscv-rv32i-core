// =============================================================================
// Module      : rv_branch
// Description : Branch condition evaluator supporting signed and unsigned
//               comparisons (BEQ, BNE, BLT, BGE, BLTU, BGEU).
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_branch (
    input logic branch_i,
    input logic [2:0] funct3_i,
    input logic [31:0] rs1_data_i,
    input logic [31:0] rs2_data_i,
    
    output logic branch_taken_o
);
  
      logic branch_cond_true;
    always_comb begin
        case (funct3_i) 
            F3_BEQ:  branch_cond_true = (rs1_data_i == rs2_data_i);
            F3_BNE:  branch_cond_true = (rs1_data_i != rs2_data_i);
            F3_BLT:  branch_cond_true = ($signed(rs1_data_i) < $signed(rs2_data_i));
            F3_BGE:  branch_cond_true = ($signed(rs1_data_i) >= $signed(rs2_data_i));
            F3_BLTU: branch_cond_true = (rs1_data_i < rs2_data_i);
            F3_BGEU: branch_cond_true = (rs1_data_i >= rs2_data_i);
            default: branch_cond_true = 1'b0;
        endcase
    end
    
    assign branch_taken_o = branch_i && branch_cond_true;

endmodule
                