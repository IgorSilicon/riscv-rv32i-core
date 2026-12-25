// =============================================================================
// Module      : rv_lsu
// Description : Load/Store Unit (LSU) — byte/halfword/word alignment check,
//               write byte-strobe generation, sub-word write shifting, and
//               signed/unsigned load sign-extension.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module rv_lsu (

    input logic        mem_read_i,
    input logic 	   mem_write_i,
    input logic [2:0]  funct3_i,
    input logic [31:0] addr_i,
    input logic [31:0] wdata_i,
    
    // Data memory interface
    input logic [31:0]  dmem_rdata_i,
    output logic        dmem_en_o,
    output logic [3:0]  dmem_wstrb_o,
    output logic [31:0] dmem_addr_o,
    output logic [31:0] dmem_wdata_o,
    
    output logic [31:0] rd_data_o,
    output logic        load_misaligned_o,
    output logic        store_misaligned_o
);

    logic [1:0]  byte_offset;
    logic [7:0]  sel_byte;
    logic [15:0] sel_half;
    logic        addr_misaligned;
    
    assign byte_offset = addr_i[1:0];
    
    // Address alignment check
    always_comb begin
        case (funct3_i)
            F3_HALF, F3_HALFU: addr_misaligned = byte_offset[0];
            F3_LWORD:          addr_misaligned = (byte_offset != 2'b00);
            default:           addr_misaligned = 1'b0;
        endcase
    end
    
    assign load_misaligned_o  = mem_read_i  && addr_misaligned;
    assign store_misaligned_o = mem_write_i && addr_misaligned; 
    
    // Supress memory transaction if address is misaligned
    assign dmem_en_o   = (mem_read_i || mem_write_i) && !addr_misaligned;
    assign dmem_addr_o = {addr_i[31:2], 2'b00}; 
    
    // Store 
    always_comb begin
        dmem_wstrb_o = 4'b0000;
        dmem_wdata_o = 32'd0;
        
        if (mem_write_i && !addr_misaligned) begin
            case(funct3_i)
                F3_BYTE: begin
                    dmem_wstrb_o = 4'b0001 << byte_offset;
                    dmem_wdata_o = {24'd0, wdata_i[7:0]} << {byte_offset, 3'b000};
                end
                
                F3_HALF: begin
                    dmem_wstrb_o = byte_offset[1] ? 4'b1100 : 4'b0011;
                    dmem_wdata_o = byte_offset[1] ? {wdata_i[15:0], 16'd0} : {16'd0, wdata_i[15:0]};
                end
                
                F3_LWORD: begin
                    dmem_wstrb_o = 4'b1111;
                    dmem_wdata_o = wdata_i;
                end
                
                default: ;
            endcase
        end
    end 
    
    // Load 
    always_comb begin
        case(byte_offset)
            2'b00:   sel_byte = dmem_rdata_i[7:0];
            2'b01:   sel_byte = dmem_rdata_i[15:8];
            2'b10:   sel_byte = dmem_rdata_i[23:16];
            default: sel_byte = dmem_rdata_i[31:24];		
        endcase
        
        sel_half = byte_offset[1] ? dmem_rdata_i[31:16] : dmem_rdata_i[15:0];
        
        case(funct3_i)
            F3_BYTE:  rd_data_o = {{24{sel_byte[7]}}, sel_byte};
            F3_HALF:  rd_data_o = {{16{sel_half[15]}}, sel_half};
            F3_LWORD: rd_data_o = dmem_rdata_i;
            F3_BYTEU: rd_data_o = {24'd0, sel_byte};
            F3_HALFU: rd_data_o = {16'd0, sel_half};
            default:  rd_data_o = dmem_rdata_i;
        endcase
    end
    
endmodule
        
        
                
    
    