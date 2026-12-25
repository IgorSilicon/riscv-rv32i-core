// =============================================================================
// Module      : rv_decoder
// Description : Combinational RV32I + Zicsr instruction decoder — generates
//               ALU, branch/jump, memory, CSR, privileged (ECALL/EBREAK/MRET),
//               and illegal instruction control signals.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_decoder (
    input logic [31:0] instr_i,
    
    output alu_op_t    alu_op_o,
    output alu_a_sel_t alu_src_a_sel_o,
    output logic       alu_src_b_imm_o,
    output logic       branch_o,
    output logic       jump_o,
    output logic       jalr_o,
    output logic       mem_read_o,
    output logic       mem_write_o,
    output logic       reg_write_o,
    output wb_sel_t    wb_sel_o,
    
    // CSR & Trap outputs
    output logic       csr_en_o,
    output csr_op_t    csr_op_o,
    output logic       csr_use_imm_o,
    output logic       ecall_o,
    output logic       ebreak_o,
    output logic       mret_o,
    output logic       illegal_instr_o
);

    rv_opcode_t  opcode;
    logic [2:0]  funct3;
    logic [6:0]  funct7;
    logic [11:0] imm12;
    logic        f7_alt;
    
    assign opcode  = rv_opcode_t'(instr_i[6:0]);
    assign funct3  = instr_i[14:12];
    assign funct7  = instr_i[31:25];
    assign imm12   = instr_i[31:20];
    assign f7_alt  = instr_i[30];  // 1'b1 for SUB and SRA/SRAI
    
    always_comb begin
        // Safe defaults (behave like NOP)
        alu_op_o         = ALU_ADD;
        alu_src_a_sel_o  = ALU_A_RS1; // rs1 
        alu_src_b_imm_o  = 1'b0;      // rs2
        branch_o         = 1'b0;      // Branch not taken
        jump_o           = 1'b0;      // Jump not taken
        jalr_o           = 1'b0;      // Jump and link register not taken
        mem_read_o       = 1'b0;      // Memory read not active
        mem_write_o      = 1'b0;      // Memory write not active
        reg_write_o      = 1'b0;      // Register write not active
        wb_sel_o         = WB_ALU;    // WB ALU
        
        csr_en_o        = 1'b0;
        csr_op_o        = CSR_OP_NONE;
        csr_use_imm_o   = 1'b0;
        ecall_o         = 1'b0;
        ebreak_o        = 1'b0;
        mret_o          = 1'b0;
        illegal_instr_o = 1'b0;
        
        case (opcode)
            OP_LUI: begin
                alu_src_a_sel_o = ALU_A_ZERO;
                alu_src_b_imm_o = 1'b1;
                reg_write_o     = 1'b1;			
            end
            
            OP_AUIPC: begin
                alu_src_a_sel_o = ALU_A_PC;
                alu_src_b_imm_o = 1'b1;
                reg_write_o     = 1'b1;
            end
            
            OP_JAL: begin
                jump_o          = 1'b1;
                reg_write_o     = 1'b1;
                wb_sel_o        = WB_PC4;
            end	
            
            OP_JALR: begin
                alu_src_b_imm_o = 1'b1;
                jalr_o          = 1'b1;
                reg_write_o     = 1'b1;
                wb_sel_o        = WB_PC4;
            end
            
            OP_BRANCH: begin
                branch_o        = 1'b1;
            end
            
            OP_LOAD: begin
                alu_src_b_imm_o = 1'b1;
                mem_read_o      = 1'b1;
                reg_write_o     = 1'b1;
                wb_sel_o        = WB_MEM;
            end
            
            OP_STORE: begin
                alu_src_b_imm_o = 1'b1;
                mem_write_o     = 1'b1;
            end
            
            OP_IMM: begin
                alu_src_b_imm_o = 1'b1;
                reg_write_o     = 1'b1;
                
                case (funct3)
                    F3_ADD_SUB: alu_op_o = ALU_ADD;
                    
                    F3_SLL: begin
                          if (funct7 == 7'b0000000) begin
                            alu_op_o = ALU_SLL;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end	
                    
                    F3_SLT:     alu_op_o = ALU_SLT;
                    F3_SLTU:    alu_op_o = ALU_SLTU;
                    F3_XOR:     alu_op_o = ALU_XOR;
                    F3_SRL_SRA: begin
                        if ((funct7 == 7'b0000000) || (funct7 == 7'b0100000)) begin
                            alu_op_o = f7_alt ? ALU_SRA : ALU_SRL;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end
                    
                    F3_OR:      alu_op_o = ALU_OR;
                    F3_AND:     alu_op_o = ALU_AND;
                    
                    default:    alu_op_o = ALU_ADD;
                endcase
            end
                
            OP_REG: begin
                reg_write_o     = 1'b1;
                
                case (funct3)
                    F3_ADD_SUB: begin
                        if ((funct7 == 7'b0000000) || (funct7 == 7'b0100000)) begin
                            alu_op_o = f7_alt ? ALU_SUB : ALU_ADD;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end
                    
                    F3_SLL: begin
                        if (funct7 == 7'b0000000) begin
                            alu_op_o = ALU_SLL;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end  
                    
                    F3_SLT: begin
                        if (funct7 == 7'b0000000) begin
                            alu_op_o = ALU_SLT;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end  

                    F3_SLTU: begin
                        if (funct7 == 7'b0000000) begin
                            alu_op_o = ALU_SLTU;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end     
                    
                    F3_XOR: begin
                        if (funct7 == 7'b0000000) begin
                            alu_op_o = ALU_XOR;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end     

                    F3_SRL_SRA: begin
                        if ((funct7 == 7'b0000000) || (funct7 == 7'b0100000)) begin
                            alu_op_o = f7_alt ? ALU_SRA : ALU_SRL;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end
                    
                    F3_OR: begin
                        if (funct7 == 7'b0000000) begin
                            alu_op_o = ALU_OR;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end     
                    
                    F3_AND: begin
                        if (funct7 == 7'b0000000) begin
                            alu_op_o = ALU_AND;
                        end else begin
                            reg_write_o     = 1'b0;
                            illegal_instr_o = 1'b1;
                        end
                    end      

                    default: begin
                        reg_write_o     = 1'b0;
                        illegal_instr_o = 1'b1;
                    end
                endcase
            end
                
            OP_FENCE: begin
                ;
            end
            
            OP_SYSTEM: begin
                if (funct3 == F3_PRIV) begin
                    if ((instr_i[19:15] == 5'd0) && (instr_i[11:7] == 5'd0)) begin
                        case (imm12)
                            SYS_ECALL:  ecall_o         = 1'b1;
                            SYS_EBREAK: ebreak_o        = 1'b1;
                            SYS_MRET:   mret_o          = 1'b1;
                            default:    illegal_instr_o = 1'b1;
                        endcase
                    end else begin
                        illegal_instr_o = 1'b1;
                    end
                end else if (funct3 != 3'b100) begin
                    reg_write_o   = 1'b1;
                    wb_sel_o      = WB_CSR;
                    csr_en_o      = 1'b1;
                    csr_use_imm_o = funct3[2];
                    case (funct3[1:0])
                        2'b01:   csr_op_o = CSR_OP_RW;
                        2'b10:   csr_op_o = CSR_OP_RS;
                        2'b11:   csr_op_o = CSR_OP_RC;
                        default: csr_op_o = CSR_OP_NONE;
                    endcase
                end else begin
                    illegal_instr_o = 1'b1;
                end
                    
            end
            
            default: begin
                illegal_instr_o = 1'b1;
            end
            
        endcase 	
    end

endmodule
        