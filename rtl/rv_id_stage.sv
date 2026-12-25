// =============================================================================
// Module      : rv_id_stage
// Description : Instruction Decode (ID) pipeline stage — decodes instructions,
//               reads register operands with WB-to-ID bypass, resolves decode
//               exceptions (illegal, ECALL, EBREAK), and latches ID/EX.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_id_stage (
    input logic        clk_i,
    input logic        rstn_i,
    
    // Pipeline control
    input logic        stall_i,
    input logic        flush_i,
    
    // From IF/ID pipeline register
    input if_id_t      if_id_i,
    
    // Register file read ports 
    output logic [4:0]  rf_rs1_addr_o,
    output logic [4:0]  rf_rs2_addr_o,
    input  logic [31:0] rf_rs1_data_i,
    input  logic [31:0] rf_rs2_data_i,
    
    
    // WB -> ID same-cycle bypass controls (from rv_hazard)
    input logic        id_fwd_a_i,
    input logic        id_fwd_b_i,
    input logic [31:0] wb_rd_data_i,
    
    
    // To ID/EX pipeline register
    output id_ex_t     id_ex_o
);

    // Instruction fields extraction
    logic [4:0]  rs1_addr;
    logic [4:0]  rs2_addr;
    logic [4:0]  rd_addr;
    logic [2:0]  funct3;
    logic [11:0] csr_addr;
    
    assign rs1_addr = if_id_i.instr[19:15];
    assign rs2_addr = if_id_i.instr[24:20];
    assign rd_addr  = if_id_i.instr[11:7];
    assign funct3   = if_id_i.instr[14:12];
    assign csr_addr = if_id_i.instr[31:20];
        
    assign rf_rs1_addr_o = rs1_addr;
    assign rf_rs2_addr_o = rs2_addr;
    
    // Decoder signals
    alu_op_t    dec_alu_op;
    alu_a_sel_t dec_alu_src_a_sel;
    logic       dec_alu_src_b_imm;
    logic       dec_branch;
    logic       dec_jump;
    logic       dec_jalr;
    logic       dec_mem_read;
    logic       dec_mem_write;
    logic       dec_reg_write;
    wb_sel_t    dec_wb_sel;
    logic       dec_csr_en;
    csr_op_t    dec_csr_op;
    logic       dec_csr_use_imm;
    logic       dec_ecall;
    logic       dec_ebreak;
    logic       dec_mret;
    logic       dec_illegal_instr;
    
    // Decoder instance
    rv_decoder u_decoder (
        .instr_i         (if_id_i.instr),
        .alu_op_o        (dec_alu_op),
        .alu_src_a_sel_o (dec_alu_src_a_sel),
        .alu_src_b_imm_o (dec_alu_src_b_imm),
        .branch_o        (dec_branch),
        .jump_o          (dec_jump),
        .jalr_o          (dec_jalr),
        .mem_read_o      (dec_mem_read),
        .mem_write_o     (dec_mem_write),
        .reg_write_o     (dec_reg_write),
        .wb_sel_o        (dec_wb_sel),
        .csr_en_o        (dec_csr_en),
        .csr_op_o        (dec_csr_op),
        .csr_use_imm_o   (dec_csr_use_imm),
        .ecall_o         (dec_ecall),
        .ebreak_o        (dec_ebreak),
        .mret_o          (dec_mret),
        .illegal_instr_o (dec_illegal_instr)
    );
    
    // Immediate generator
    logic [31:0] imm_ext;
    
    rv_imm_gen u_imm_gen (
        .instr_i (if_id_i.instr),
        .imm_o   (imm_ext)
    );
    
    // WB -> ID same-cycle muxes
    logic [31:0] rs1_data_fwd;
    logic [31:0] rs2_data_fwd;
    
    assign rs1_data_fwd = id_fwd_a_i ? wb_rd_data_i : rf_rs1_data_i;
    assign rs2_data_fwd = id_fwd_b_i ? wb_rd_data_i : rf_rs2_data_i;
    
    // Exceptions (IF exceptions take priority over ID exceptions)
    logic        id_exc_valid;
    exc_cause_t  id_exc_cause;
    logic [31:0] id_exc_tval;
    logic        any_exc;
    
    always_comb begin
        id_exc_valid = 1'b0;
        id_exc_cause = EXC_ILLEGAL_INSTR;
        id_exc_tval  = 32'd0;
        
        if (if_id_i.exc_valid) begin 
            id_exc_valid = 1'b1;
            id_exc_cause = if_id_i.exc_cause;
            id_exc_tval  = if_id_i.exc_tval;
        end else if (dec_illegal_instr) begin
            id_exc_valid = 1'b1;
            id_exc_cause = EXC_ILLEGAL_INSTR;
            id_exc_tval  = if_id_i.instr;
        end else if (dec_ecall) begin
            id_exc_valid = 1'b1;
            id_exc_cause = EXC_ECALL_M;
            id_exc_tval  = 32'd0;
        end else if (dec_ebreak) begin
            id_exc_valid = 1'b1;
            id_exc_cause = EXC_BREAKPOINT;
            id_exc_tval  = if_id_i.pc;
        end
    end
    
    assign any_exc = if_id_i.valid && id_exc_valid;
    
    // ID/EX pipeline register
    id_ex_t id_ex_q;
    
    always_ff @(posedge clk_i) begin
        if (!rstn_i || flush_i) begin
            id_ex_q <= '0;
        end else if (!stall_i) begin
            id_ex_q.valid         <= if_id_i.valid;
            id_ex_q.pc            <= if_id_i.pc;
            id_ex_q.pc4           <= if_id_i.pc4;
            id_ex_q.rs1_data      <= rs1_data_fwd;
            id_ex_q.rs2_data      <= rs2_data_fwd;
            id_ex_q.imm           <= imm_ext;
            id_ex_q.rs1_addr      <= rs1_addr;
            id_ex_q.rs2_addr      <= rs2_addr;
            id_ex_q.rd_addr       <= rd_addr;
            id_ex_q.funct3        <= funct3;
            
            id_ex_q.alu_op        <= dec_alu_op;
            id_ex_q.alu_src_a_sel <= dec_alu_src_a_sel;
            id_ex_q.alu_src_b_imm <= dec_alu_src_b_imm;
            id_ex_q.branch        <= any_exc ? 1'b0 : dec_branch;
            id_ex_q.jump          <= any_exc ? 1'b0 : dec_jump;
            id_ex_q.jalr          <= any_exc ? 1'b0 : dec_jalr;
            id_ex_q.mem_read      <= any_exc ? 1'b0 : dec_mem_read;
            id_ex_q.mem_write     <= any_exc ? 1'b0 : dec_mem_write;
            id_ex_q.reg_write     <= any_exc ? 1'b0 : dec_reg_write;
            id_ex_q.wb_sel        <= dec_wb_sel;
            
            id_ex_q.csr_en        <= any_exc ? 1'b0 : dec_csr_en;
            id_ex_q.csr_op        <= dec_csr_op;
            id_ex_q.csr_use_imm   <= dec_csr_use_imm;
            id_ex_q.csr_addr      <= csr_addr;
            id_ex_q.mret          <= any_exc ? 1'b0 : dec_mret;
            
            id_ex_q.exc_valid     <= any_exc;
            id_ex_q.exc_cause     <= id_exc_cause;
            id_ex_q.exc_tval      <= id_exc_tval;
        end
    end
    
    assign id_ex_o = id_ex_q;
    
endmodule
    
    