// =============================================================================
// Module      : rv_core
// Description : Top-level 5-stage pipelined RISC-V processor core connecting
//               IF, ID, EX, MEM, WB stages, register file, and hazard unit.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_core #(
    parameter logic [31:0] RV_RESET_ADDR = RV_DEFAULT_RESET_ADDR
) (
    input  logic        clk_i,
    input  logic        rstn_i,

    // Instruction memory interface
    input  logic [31:0] imem_rdata_i,
    output logic        imem_en_o,
    output logic [31:0] imem_addr_o,

    // Data memory interface
    input  logic [31:0] dmem_rdata_i,
    output logic        dmem_en_o,
    output logic [3:0]  dmem_wstrb_o,
    output logic [31:0] dmem_addr_o,
    output logic [31:0] dmem_wdata_o,

    // External Machine-mode interrupts (active-high level)
    input  logic        irq_timer_i,
    input  logic        irq_external_i,
    input  logic        irq_software_i
);

    // Pipeline stage structs
    if_id_t  if_id;
    id_ex_t  id_ex;
    ex_mem_t ex_mem;
    mem_wb_t mem_wb;
    
    // Register file interconnect
    logic [4:0]  rf_rs1_addr;
    logic [4:0]  rf_rs2_addr;
    logic [31:0] rf_rs1_data;
    logic [31:0] rf_rs2_data;

    // Writeback & forwarding buses
    logic        wb_reg_write;
    logic [4:0]  wb_rd_addr;
    logic [31:0] wb_rd_data;
    logic        wb_instret_inc;
    logic [31:0] mem_fwd_data;

    // Redirect signals (EX branch/jump vs. MEM trap/MRET)
    logic        ex_pc_redirect;
    logic [31:0] ex_pc_target;
    logic        mem_trap_redirect;
    logic [31:0] mem_trap_target;
    logic        if_pc_redirect;
    logic [31:0] if_pc_target;

    // Hazard control signals
    logic [1:0]  ex_fwd_a;
    logic [1:0]  ex_fwd_b;
    logic        id_fwd_a;
    logic        id_fwd_b;
    logic        stall_if;
    logic        stall_id;
    logic        flush_id;
    logic        flush_ex;
    logic        flush_mem;

    // Trap/MRET in MEM has higher priority than branch/jump in EX
    assign if_pc_redirect = mem_trap_redirect || ex_pc_redirect;
    assign if_pc_target   = mem_trap_redirect ? mem_trap_target : ex_pc_target;


    /*---------------------------------------------------------------*/
    /* 1. IF Stage                                                   */
    /*---------------------------------------------------------------*/
    
    rv_if_stage #(
        .RV_RESET_ADDR (RV_RESET_ADDR)
    ) u_if_stage (
        .clk_i         (clk_i),
        .rstn_i        (rstn_i),
        .stall_i       (stall_if),
        .flush_i       (flush_id),       // Flushes IF/ID pipeline register
        .pc_redirect_i (if_pc_redirect),
        .pc_target_i   (if_pc_target),
        .imem_rdata_i  (imem_rdata_i),
        .imem_en_o     (imem_en_o),
        .imem_addr_o   (imem_addr_o),
        .if_id_o       (if_id)
    );
    
    /*---------------------------------------------------------------*/
    /* 2. ID Stage                                                   */
    /*---------------------------------------------------------------*/
    
    rv_id_stage u_id_stage (
        .clk_i         (clk_i),
        .rstn_i        (rstn_i),
        .stall_i       (stall_id),
        .flush_i       (flush_ex),       // Flushes ID/EX pipeline register
        .if_id_i       (if_id),
        .rf_rs1_addr_o (rf_rs1_addr),
        .rf_rs2_addr_o (rf_rs2_addr),
        .rf_rs1_data_i (rf_rs1_data),
        .rf_rs2_data_i (rf_rs2_data),
        .id_fwd_a_i    (id_fwd_a),
        .id_fwd_b_i    (id_fwd_b),
        .wb_rd_data_i  (wb_rd_data),
        .id_ex_o       (id_ex)
    );
    
    /*---------------------------------------------------------------*/
    /* 3. EX Stage                                                   */
    /*---------------------------------------------------------------*/
    
    rv_ex_stage u_ex_stage (
        .clk_i          (clk_i),
        .rstn_i         (rstn_i),
        .flush_i        (flush_mem),     // Flushes EX/MEM pipeline register
        .id_ex_i        (id_ex),
        .ex_fwd_a_i     (ex_fwd_a),
        .ex_fwd_b_i     (ex_fwd_b),
        .mem_fwd_data_i (mem_fwd_data),
        .wb_fwd_data_i  (wb_rd_data),
        .pc_redirect_o  (ex_pc_redirect),
        .pc_target_o    (ex_pc_target),
        .ex_mem_o       (ex_mem)
    );
    
    /*---------------------------------------------------------------*/
    /* 4. MEM Stage                                                  */
    /*---------------------------------------------------------------*/
    
    rv_mem_stage u_mem_stage (
        .clk_i            (clk_i),
        .rstn_i           (rstn_i),
        .flush_i          (1'b0),        // MEM/WB is never flushed by younger stages
        .ex_mem_i         (ex_mem),
        .dmem_rdata_i     (dmem_rdata_i),
        .dmem_en_o        (dmem_en_o),
        .dmem_wstrb_o     (dmem_wstrb_o),
        .dmem_addr_o      (dmem_addr_o),
        .dmem_wdata_o     (dmem_wdata_o),
        .irq_timer_i      (irq_timer_i),
        .irq_external_i   (irq_external_i),
        .irq_software_i   (irq_software_i),
        .wb_instret_inc_i (wb_instret_inc),
        .mem_fwd_data_o   (mem_fwd_data),
        .trap_redirect_o  (mem_trap_redirect),
        .trap_target_o    (mem_trap_target),
        .mem_wb_o         (mem_wb)
    );
    
    /*---------------------------------------------------------------*/
    /* 5. WB Stage                                                   */
    /*---------------------------------------------------------------*/
    
    rv_wb_stage u_wb_stage (
        .mem_wb_i         (mem_wb),
        .wb_reg_write_o   (wb_reg_write),
        .wb_rd_addr_o     (wb_rd_addr),
        .wb_rd_data_o     (wb_rd_data),
        .wb_instret_inc_o (wb_instret_inc)
    );
    
    /*---------------------------------------------------------------*/
    /* 6. Register File                                              */
    /*---------------------------------------------------------------*/
    
    rv_regfile u_regfile (
        .clk_i      (clk_i),
        .rstn_i     (rstn_i),
        .rs1_addr_i (rf_rs1_addr),
        .rs2_addr_i (rf_rs2_addr),
        .rs1_data_o (rf_rs1_data),
        .rs2_data_o (rf_rs2_data),
        .we_i       (wb_reg_write),
        .rd_addr_i  (wb_rd_addr),
        .rd_data_i  (wb_rd_data)
    );

    /*---------------------------------------------------------------*/
    /* Hazard Detection & Forwarding Unit                            */
    /*---------------------------------------------------------------*/
    rv_hazard u_hazard (
        .id_rs1_addr_i   (rf_rs1_addr),
        .id_rs2_addr_i   (rf_rs2_addr),
        .ex_rs1_addr_i   (id_ex.rs1_addr),
        .ex_rs2_addr_i   (id_ex.rs2_addr),
        .ex_rd_addr_i    (id_ex.rd_addr),
        .ex_mem_read_i (id_ex.valid && (id_ex.mem_read || id_ex.csr_en)),  // Stall ID on both load-use and CSR-read hazards (CSR value resolves in MEM)
        .mem_rd_addr_i   (ex_mem.rd_addr),
        .mem_reg_write_i (ex_mem.valid && ex_mem.reg_write),
        .wb_rd_addr_i    (wb_rd_addr),
        .wb_reg_write_i  (wb_reg_write),
        .pc_redirect_i   (ex_pc_redirect),
        .trap_redirect_i (mem_trap_redirect),
        .ex_fwd_a_o      (ex_fwd_a),
        .ex_fwd_b_o      (ex_fwd_b),
        .id_fwd_a_o      (id_fwd_a),
        .id_fwd_b_o      (id_fwd_b),
        .stall_if_o      (stall_if),
        .stall_id_o      (stall_id),
        .flush_id_o      (flush_id),
        .flush_ex_o      (flush_ex),
        .flush_mem_o     (flush_mem)
    );

endmodule