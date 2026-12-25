// =============================================================================
// Module      : rv_regfile
// Description : 32 x 32-bit general-purpose integer register file (x0 hardwired
//               to zero) with 2 asynchronous read ports and 1 synchronous write.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_regfile (
    input logic clk_i,
    input logic rstn_i,
    
    //Read port (asynchronous)
    input logic  [4:0]  rs1_addr_i,
    input logic  [4:0]  rs2_addr_i,
    output logic [31:0] rs1_data_o,
    output logic [31:0] rs2_data_o,
    
    //Write port
    input logic        we_i,
    input logic [4:0]  rd_addr_i,
    input logic [31:0] rd_data_i
);

    // 31 general purpose register (x1:x31), x0 is hardwired to zero
    logic [31:0] regfile[1:31];
    
    //Write logic
    always_ff @(posedge clk_i) begin
        if (!rstn_i) begin
            for (int i = 1; i < 32; i++) begin
                regfile[i] <= 32'd0;
            end
        end else if (we_i && (rd_addr_i != 5'd0)) begin
            regfile[rd_addr_i] <= rd_data_i;
        end
    end
    
    //Read logic
    assign rs1_data_o = (rs1_addr_i == 5'd0) ? 32'd0 : regfile[rs1_addr_i];
    assign rs2_data_o = (rs2_addr_i == 5'd0) ? 32'd0 : regfile[rs2_addr_i];
    
endmodule