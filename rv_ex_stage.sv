// =============================================================================
// Module      : rv_ex_stage
// Description : Execute (EX) pipeline stage — operand forwarding muxes, ALU
//               execution, branch/jump target resolution, misaligned target
//               exception detection, and EX/MEM pipeline register.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_ex_stage (
    input logic         clk_i,
    input logic         rstn_i,
    
    // Pipeline control
    input logic         flush_i,
    
    // From ID/EX pipeline register
    input id_ex_t       id_ex_i,
    
    // Forwarding
    input logic [1:0]   ex_fwd_a_i,
    input logic [1:0]   ex_fwd_b_i, 
    input logic [31:0]  mem_fwd_data_i,  // Forwarded from MEM stage
    input logic [31:0]  wb_fwd_data_i,   // Forwarded from WB stage
    
    // Branch/Jump redirect outputs (to rv_pc and rv_hazard)
    output logic        pc_redirect_o,
    output logic [31:0] pc_target_o,
    
    // To EX/MEM pipeline register
    output ex_mem_t     ex_mem_o
);

    logic [31:0] rs1_fwd;
    logic [31:0] rs2_fwd;
    
    always_comb begin
        unique case (ex_fwd_a_i)
            2'b01:    rs1_fwd = wb_fwd_data_i;
            2'b10:    rs1_fwd = mem_fwd_data_i;
            default:  rs1_fwd = id_ex_i.rs1_data;
        endcase
        
        unique case (ex_fwd_b_i)
            2'b01:    rs2_fwd = wb_fwd_data_i;
            2'b10:    rs2_fwd = mem_fwd_data_i;
            default:  rs2_fwd = id_ex_i.rs2_data;
        endcase
        
    end
    
    // ALU operand selection
    logic [31:0] alu_a;
    logic [31:0] alu_b;
    logic [31:0] alu_result;
    logic        alu_zero;
    
    always_comb begin
        unique case (id_ex_i.alu_src_a_sel)
            ALU_A_PC:    alu_a = id_ex_i.pc;
            ALU_A_ZERO:  alu_a = 32'd0;
            default:     alu_a = rs1_fwd;
        endcase
    end
    
    assign alu_b = id_ex_i.alu_src_b_imm ? id_ex_i.imm : rs2_fwd;
    
    // ALU instance
    rv_alu u_alu (
        .a_i      (alu_a),
        .b_i      (alu_b),
        .alu_op_i (id_ex_i.alu_op),
        .result_o (alu_result),
        .zero_o   (alu_zero)
    );
    
    logic branch_taken;
    
    // Branch instance
    rv_branch u_branch (
        .branch_i       (id_ex_i.branch),
        .funct3_i       (id_ex_i.funct3),
        .rs1_data_i     (rs1_fwd),
        .rs2_data_i     (rs2_fwd),
        .branch_taken_o (branch_taken)
    );
    
    // Branch / Jump target calculation & redirect
    logic [31:0] target_raw;
    logic        take_ctrl_flow;
    logic        target_misaligned;
    
    assign target_raw        = id_ex_i.jalr ? ((rs1_fwd + id_ex_i.imm) & ~32'd1) : (id_ex_i.pc + id_ex_i.imm);
    assign take_ctrl_flow    = id_ex_i.valid && !id_ex_i.exc_valid && (branch_taken || id_ex_i.jump || id_ex_i.jalr);
    
    // Catch misaligned jump/branch targets in EX so mepc records the jump PC rather than the invalid target
    assign target_misaligned = take_ctrl_flow && (target_raw[1:0] != 2'b00);
    
    assign pc_redirect_o     = take_ctrl_flow && !target_misaligned;
    assign pc_target_o       = target_raw;
    
    // EX/MEM pipeline register
    ex_mem_t ex_mem_q;
    logic    any_exc;
    
    assign any_exc = id_ex_i.valid && (id_ex_i.exc_valid || target_misaligned);
    
    always_ff @(posedge clk_i) begin
        if (!rstn_i || flush_i) begin
            ex_mem_q <= '0;
        end else begin
            ex_mem_q.valid       <= id_ex_i.valid;
            ex_mem_q.pc          <= id_ex_i.pc;
            ex_mem_q.pc4         <= id_ex_i.pc4;
            ex_mem_q.alu_result  <= alu_result;
            ex_mem_q.rs1_data    <= rs1_fwd;
            ex_mem_q.rs2_data    <= rs2_fwd;
            ex_mem_q.rs1_addr    <= id_ex_i.rs1_addr;
            ex_mem_q.rd_addr     <= id_ex_i.rd_addr;
            ex_mem_q.funct3      <= id_ex_i.funct3;
            
            ex_mem_q.mem_read    <= any_exc ? 1'b0        : id_ex_i.mem_read;
            ex_mem_q.mem_write   <= any_exc ? 1'b0        : id_ex_i.mem_write;
            ex_mem_q.reg_write   <= any_exc ? 1'b0        : id_ex_i.reg_write;
            ex_mem_q.wb_sel      <= any_exc ? WB_ALU      : id_ex_i.wb_sel;
            
            ex_mem_q.csr_en      <= any_exc ? 1'b0        : id_ex_i.csr_en;
            ex_mem_q.csr_op      <= any_exc ? CSR_OP_NONE : id_ex_i.csr_op;
            ex_mem_q.csr_use_imm <= any_exc ? 1'b0        : id_ex_i.csr_use_imm;
            ex_mem_q.csr_addr    <= id_ex_i.csr_addr;
            ex_mem_q.mret        <= any_exc ? 1'b0        : id_ex_i.mret; 

            if (id_ex_i.valid && id_ex_i.exc_valid) begin
                ex_mem_q.exc_valid <= 1'b1;
                ex_mem_q.exc_cause <= id_ex_i.exc_cause;
                ex_mem_q.exc_tval  <= id_ex_i.exc_tval;
            end else if (target_misaligned) begin
                ex_mem_q.exc_valid <= 1'b1;
                ex_mem_q.exc_cause <= EXC_INSTR_MISALIGNED;
                ex_mem_q.exc_tval  <= target_raw;
            end else begin
                ex_mem_q.exc_valid <= 1'b0;
                ex_mem_q.exc_cause <= EXC_INSTR_MISALIGNED;
                ex_mem_q.exc_tval  <= 32'd0;
            end
        end
    end
    assign ex_mem_o = ex_mem_q;

    wire _unused_ok = &{1'b0, alu_zero, id_ex_i.rs2_addr};
endmodule
