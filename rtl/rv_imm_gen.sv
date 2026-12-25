// =============================================================================
// Module      : rv_imm_gen
// Description : Sign-extended immediate generator for RISC-V I, S, B, U, and J
//               instruction encoding formats.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_imm_gen (
    input logic [31:0]  instr_i,
    output logic [31:0] imm_o
);

    rv_opcode_t opcode;
    
    assign opcode = rv_opcode_t'(instr_i[6:0]);
    
    always_comb begin
        case (opcode)
            // I-Type (12-bit signed immediate)
            OP_IMM, OP_LOAD, OP_JALR: begin
                imm_o = {{20{instr_i[31]}}, instr_i[31:20]};
            end
            
            // S-Type (12-bit signed store offset)
            OP_STORE: begin
                imm_o = {{20{instr_i[31]}}, instr_i[31:25], instr_i[11:7]};
            end
            
            // B-Type (13-bit signed branch offset)
            OP_BRANCH: begin
                imm_o = {{19{instr_i[31]}}, instr_i[31], instr_i[7], instr_i[30:25], instr_i[11:8], 1'b0};
            end
            
            // U-Type (20-bit upper immediate offset)
            OP_LUI, OP_AUIPC: begin
                imm_o = {instr_i[31:12], 12'd0};
            end
            
            // J-Type (21-bit jump offset)
            OP_JAL: begin
                imm_o = {{11{instr_i[31]}}, instr_i[31], instr_i[19:12], instr_i[20], instr_i[30:21], 1'b0};
            end
            
            default: begin
                imm_o = 32'd0;
            end
        endcase
    end
    
endmodule
            
            
            
        