// =============================================================================
// Module      : tb_rv_core
// Description : Self-checking Verilator testbench for rv_core — models 128 KB
//               byte-addressed memory at 0x8000_0000, HTIF tohost termination,
//               and MMIO interrupt stimulus at 0x8000_1004.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

import rv_pkg::*;

module tb_rv_core;

    logic        clk;
    logic        rstn;

    logic [31:0] imem_rdata;
    logic        imem_en;
    logic [31:0] imem_addr;

    logic [31:0] dmem_rdata;
    logic        dmem_en;
    logic [3:0]  dmem_wstrb;
    logic [31:0] dmem_addr;
    logic [31:0] dmem_wdata;

    logic        irq_timer;
    logic        irq_external;
    logic        irq_software;

    // 128 KB byte-addressed memory mapped at 0x8000_0000 .. 0x8001_FFFF
    localparam logic [31:0] BASE_ADDR = 32'h8000_0000;
    localparam int          MEM_BYTES = 131072;

    logic [7:0]  mem [0:MEM_BYTES-1];
    logic [31:0] tohost_addr;
    string       hex_file;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    rv_core #(
        .RV_RESET_ADDR (BASE_ADDR)
    ) dut (
        .clk_i          (clk),
        .rstn_i         (rstn),
        .imem_rdata_i   (imem_rdata),
        .imem_en_o      (imem_en),
        .imem_addr_o    (imem_addr),
        .dmem_rdata_i   (dmem_rdata),
        .dmem_en_o      (dmem_en),
        .dmem_wstrb_o   (dmem_wstrb),
        .dmem_addr_o    (dmem_addr),
        .dmem_wdata_o   (dmem_wdata),
        .irq_timer_i    (irq_timer),
        .irq_external_i (irq_external),
        .irq_software_i (irq_software)
    );

    wire [31:0] imem_off = imem_addr - BASE_ADDR;
    wire [31:0] dmem_off = dmem_addr - BASE_ADDR;

    assign imem_rdata = (imem_en && (imem_addr >= BASE_ADDR) && (imem_off < MEM_BYTES))
                        ? {mem[imem_off+3], mem[imem_off+2], mem[imem_off+1], mem[imem_off]}
                        : RV_NOP_INSTR;

    assign dmem_rdata = (dmem_en && (dmem_addr >= BASE_ADDR) && (dmem_off < MEM_BYTES))
                        ? {mem[dmem_off+3], mem[dmem_off+2], mem[dmem_off+1], mem[dmem_off]}
                        : 32'd0;

        always_ff @(posedge clk) begin
        if (rstn && dmem_en && (dmem_wstrb != 4'b0000)) begin
            if (dmem_addr == tohost_addr) begin
                if (dmem_wdata == 32'd1) begin
                    $display("[PASS] %s", hex_file);
                    $finish;
                end else begin
                    $display("[FAIL] %s (test case #%0d)", hex_file, dmem_wdata >> 1);
                    $fatal(1);
                end
            end else if (dmem_addr == 32'h8000_1004) begin
                irq_timer    <= dmem_wdata[0];
                irq_external <= dmem_wdata[1];
                irq_software <= dmem_wdata[2];
            end else if ((dmem_addr >= BASE_ADDR) && (dmem_off < MEM_BYTES)) begin
                if (dmem_wstrb[0]) mem[dmem_off+0] <= dmem_wdata[7:0];
                if (dmem_wstrb[1]) mem[dmem_off+1] <= dmem_wdata[15:8];
                if (dmem_wstrb[2]) mem[dmem_off+2] <= dmem_wdata[23:16];
                if (dmem_wstrb[3]) mem[dmem_off+3] <= dmem_wdata[31:24];
            end
        end
    end


    initial begin
        if (!$value$plusargs("HEX=%s", hex_file))       hex_file    = "prog.hex";
        if (!$value$plusargs("TOHOST=%h", tohost_addr)) tohost_addr = 32'h8000_1000;

        for (int i = 0; i < MEM_BYTES; i++) begin
            mem[i] = 8'h00;
        end
        $readmemh(hex_file, mem);

        irq_timer    = 1'b0;
        irq_external = 1'b0;
        irq_software = 1'b0;
        rstn         = 1'b0;

        repeat (5) @(posedge clk);
        rstn = 1'b1;

        repeat (50000) @(posedge clk);
    end

endmodule
