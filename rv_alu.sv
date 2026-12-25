// =============================================================================
// Module      : rv_alu
// Description : 32-bit Arithmetic Logic Unit (ALU) supporting all RV32I integer
//               arithmetic, logical, comparison, and shift operations.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;
 
 module rv_alu (
     input logic [31:0] a_i,
     input logic [31:0] b_i,
     input alu_op_t alu_op_i,
     
     output logic [31:0] result_o,
     output logic zero_o
);

    always_comb begin
        case (alu_op_i)
            ALU_ADD:  result_o = a_i + b_i;
            ALU_SUB:  result_o = a_i - b_i;
            ALU_SLL:  result_o = a_i << b_i[4:0];
            ALU_SLT:  result_o = ($signed(a_i) < $signed(b_i)) ? 32'd1 : 32'd0;
            ALU_SLTU: result_o = (a_i < b_i) ? 32'd1 : 32'd0;
            ALU_XOR:  result_o = a_i ^ b_i;
            ALU_SRL:  result_o = a_i >> b_i[4:0];
            ALU_SRA:  result_o = $signed(a_i) >>> b_i[4:0];
            ALU_OR:   result_o = a_i | b_i;
            ALU_AND:  result_o = a_i & b_i;
            
            default:  result_o = 32'd0;
            
        endcase
    end
    
    assign zero_o = (result_o == 32'd0);

endmodule 
            
            