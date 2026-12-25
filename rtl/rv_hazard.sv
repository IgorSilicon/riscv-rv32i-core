// =============================================================================
// Module      : rv_hazard
// Description : Data forwarding (MEM/WB -> EX and WB -> ID bypass), load-use &
//               CSR read hazard stall logic, and branch/jump/trap pipeline flush.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_hazard (
    // ID Stage
    input logic [4:0]  id_rs1_addr_i,
    input logic [4:0]  id_rs2_addr_i,
    
    // EX Stage
    input logic [4:0]  ex_rs1_addr_i,
    input logic [4:0]  ex_rs2_addr_i,
    input logic [4:0]  ex_rd_addr_i,
    input logic        ex_mem_read_i,
    
    // MEM Stage
    input logic [4:0]  mem_rd_addr_i,
    input logic        mem_reg_write_i,
    
    // WB Stage
    input logic [4:0]  wb_rd_addr_i,
    input logic        wb_reg_write_i,
    
    // Branch/Jump taken in EX
    input logic        pc_redirect_i,
    input logic        trap_redirect_i,
    
    // Forward MUX selects (2'b00 = ID/EX, 2'b01 = MEM/WB, 2'b10 = EX/MEM)
    output logic [1:0] ex_fwd_a_o,
    output logic [1:0] ex_fwd_b_o,
    
    // Same cycle WB -> ID bypass selects
    output logic       id_fwd_a_o,
    output logic       id_fwd_b_o,
    
    // Pipeline stall and flush
    output logic       stall_if_o,
    output logic       stall_id_o,
    output logic       flush_id_o,
    output logic       flush_ex_o,
    output logic       flush_mem_o
);

    logic load_hazard;
    logic any_redirect;

    // EX stage forwarding (MEM takes priority over WB)
    always_comb begin
        if (mem_reg_write_i && (mem_rd_addr_i != 5'd0) && (mem_rd_addr_i == ex_rs1_addr_i)) begin
            ex_fwd_a_o = 2'b10;
        end else if (wb_reg_write_i && (wb_rd_addr_i != 5'd0) && (wb_rd_addr_i == ex_rs1_addr_i)) begin
            ex_fwd_a_o = 2'b01;
        end else begin
            ex_fwd_a_o = 2'b00;
        end
        
        if (mem_reg_write_i && (mem_rd_addr_i != 5'd0) && (mem_rd_addr_i == ex_rs2_addr_i)) begin
            ex_fwd_b_o = 2'b10;
        end else if (wb_reg_write_i && (wb_rd_addr_i != 5'd0) && (wb_rd_addr_i == ex_rs2_addr_i)) begin
            ex_fwd_b_o = 2'b01;
        end else begin
            ex_fwd_b_o = 2'b00;
        end
    end
    
    // ID stage bypass
    assign id_fwd_a_o   = wb_reg_write_i && (wb_rd_addr_i != 5'd0) && (wb_rd_addr_i == id_rs1_addr_i);
    assign id_fwd_b_o   = wb_reg_write_i && (wb_rd_addr_i != 5'd0) && (wb_rd_addr_i == id_rs2_addr_i);
    
    // Load stall & branch/jump flushes
    assign load_hazard  = ex_mem_read_i && (ex_rd_addr_i != 5'd0) && ((ex_rd_addr_i == id_rs1_addr_i) || (ex_rd_addr_i == id_rs2_addr_i));
    
    assign any_redirect = trap_redirect_i || pc_redirect_i;
    
    assign stall_if_o   = load_hazard && !any_redirect;
    assign stall_id_o   = load_hazard && !any_redirect;
        
    assign flush_id_o   = any_redirect;
    assign flush_ex_o   = any_redirect || load_hazard;
    assign flush_mem_o  = trap_redirect_i;
    
endmodule