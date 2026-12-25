// =============================================================================
// Package     : rv_pkg
// Description : Shared types, ISA opcodes, funct3/funct7 encodings, ALU/CSR
//               control enums, exception causes, and pipeline stage structs.
// Standard    : RISC-V RV32I + Zicsr (Machine Mode)
// =============================================================================

package rv_pkg;

/*---------------------------------------------------------------*/
/* RV32I Base Opcodes (instruction bits[6:0])                    */
/*---------------------------------------------------------------*/

typedef enum logic [6:0] {
    OP_LUI    = 7'b0110111,    // Load Upper Immediate
    OP_AUIPC  = 7'b0010111,    // Add Upper Immediate to PC
    OP_JAL    = 7'b1101111,    // Jump and Link
    OP_JALR   = 7'b1100111,    // Jump and Link Register
    OP_BRANCH = 7'b1100011,    // Conditional Branches (BEQ, BNE, BLT, BGE, BLTU, BGEU)
    OP_LOAD   = 7'b0000011,    // Memory Loads (LB, LH, LW, LBU, LHU)
    OP_STORE  = 7'b0100011,    // Memory Stores (SB, SH, SW)
    OP_IMM    = 7'b0010011,    // Register-Immediate ALU (ADDI, SLTI, ANDI, ...)
    OP_REG    = 7'b0110011,    // Register-Register ALU (ADD, SUB, SLL, ...)
    OP_FENCE  = 7'b0001111,    // Memory Ordering (executed as NOP in simple core)
    OP_SYSTEM = 7'b1110011     // ECALL / EBREAK / CSRs
} rv_opcode_t;

/*---------------------------------------------------------------*/
/* Funct3 Encodings (instruction bits[14:12])                    */
/*---------------------------------------------------------------*/

// ALU & Immediate
localparam logic [2:0] F3_ADD_SUB  = 3'b000;
localparam logic [2:0] F3_SLL      = 3'b001;
localparam logic [2:0] F3_SLT      = 3'b010;
localparam logic [2:0] F3_SLTU     = 3'b011;
localparam logic [2:0] F3_XOR      = 3'b100;
localparam logic [2:0] F3_SRL_SRA  = 3'b101;
localparam logic [2:0] F3_OR       = 3'b110;
localparam logic [2:0] F3_AND      = 3'b111;

// Branch
localparam logic [2:0] F3_BEQ      = 3'b000;
localparam logic [2:0] F3_BNE      = 3'b001;
localparam logic [2:0] F3_BLT      = 3'b100;
localparam logic [2:0] F3_BGE      = 3'b101;
localparam logic [2:0] F3_BLTU     = 3'b110;
localparam logic [2:0] F3_BGEU     = 3'b111;

// Load/Store Width
localparam logic [2:0] F3_BYTE     = 3'b000;
localparam logic [2:0] F3_HALF     = 3'b001;
localparam logic [2:0] F3_LWORD    = 3'b010;
localparam logic [2:0] F3_BYTEU    = 3'b100;
localparam logic [2:0] F3_HALFU    = 3'b101;

// System/Zicsr
localparam logic [2:0] F3_PRIV     = 3'b000; // ECALL, EBREAK, MRET
localparam logic [2:0] F3_CSRRW    = 3'b001;
localparam logic [2:0] F3_CSRRS    = 3'b010;
localparam logic [2:0] F3_CSRRC    = 3'b011;
localparam logic [2:0] F3_CSRRWI   = 3'b101;
localparam logic [2:0] F3_CSRRSI   = 3'b110;
localparam logic [2:0] F3_CSRRCI   = 3'b111;

/*---------------------------------------------------------------*/
/* ALU Operations                                                */
/*---------------------------------------------------------------*/
typedef enum logic [3:0] {
    ALU_ADD,
    ALU_SUB,
    ALU_SLL,
    ALU_SLT,
    ALU_SLTU,
    ALU_XOR,
    ALU_SRL,
    ALU_SRA,
    ALU_OR,
    ALU_AND
} alu_op_t;

/*---------------------------------------------------------------*/
/* WB Selection                                                  */
/*---------------------------------------------------------------*/
typedef enum logic [1:0] { 
    WB_ALU,
    WB_MEM,
    WB_PC4,
    WB_CSR
} wb_sel_t;

/*---------------------------------------------------------------*/
/* ALU Source A Selection                  		                 */
/*---------------------------------------------------------------*/
typedef enum logic [1:0] {
    ALU_A_RS1,
    ALU_A_PC,
    ALU_A_ZERO
} alu_a_sel_t;

/*---------------------------------------------------------------*/
/* CSR Operation Type                  		                     */
/*---------------------------------------------------------------*/
typedef enum logic [1:0] {
    CSR_OP_NONE,
    CSR_OP_RW,
    CSR_OP_RS,
    CSR_OP_RC
} csr_op_t;

/*---------------------------------------------------------------*/
/* Core Configuration 					                         */
/*---------------------------------------------------------------*/
localparam logic [31:0] RV_DEFAULT_RESET_ADDR = 32'h0000_0000;
localparam logic [31:0] RV_NOP_INSTR          = 32'h0000_0013; // ADDI x0, x0, 0

/*---------------------------------------------------------------*/
/* Privileged System Imm12 & Machine CSR Addresses               */
/*---------------------------------------------------------------*/
localparam logic [11:0] SYS_ECALL      = 12'h000;
localparam logic [11:0] SYS_EBREAK     = 12'h001;
localparam logic [11:0] SYS_MRET       = 12'h302;

localparam logic [11:0] CSR_MSTATUS    = 12'h300;
localparam logic [11:0] CSR_MIE        = 12'h304;
localparam logic [11:0] CSR_MTVEC      = 12'h305;
localparam logic [11:0] CSR_MISA       = 12'h301;
localparam logic [11:0] CSR_MVENDORID  = 12'hF11;
localparam logic [11:0] CSR_MARCHID    = 12'hF12;
localparam logic [11:0] CSR_MIMPID     = 12'hF13;
localparam logic [11:0] CSR_MHARTID    = 12'hF14;

localparam logic [11:0] CSR_MSCRATCH   = 12'h340;
localparam logic [11:0] CSR_MEPC       = 12'h341;
localparam logic [11:0] CSR_MCAUSE     = 12'h342;
localparam logic [11:0] CSR_MTVAL      = 12'h343;
localparam logic [11:0] CSR_MIP        = 12'h344;

localparam logic [11:0] CSR_MCYCLE    = 12'hB00;
localparam logic [11:0] CSR_MINSTRET  = 12'hB02;
localparam logic [11:0] CSR_MCYCLEH   = 12'hB80;
localparam logic [11:0] CSR_MINSTRETH = 12'hB82;

/*---------------------------------------------------------------*/
/* Synchronous Exception Cause Codes (mcause[3:0])               */
/*---------------------------------------------------------------*/
typedef enum logic [3:0] {
    EXC_INSTR_MISALIGNED = 4'd0,  // PC not 4-byte aligned
    EXC_ILLEGAL_INSTR    = 4'd2,  // Unknown opcode/funct3/CSR
    EXC_BREAKPOINT       = 4'd3,  // EBREAK instruction
    EXC_LOAD_MISALIGNED  = 4'd4,  // LH/LW address misaligned
    EXC_STORE_MISALIGNED = 4'd6,  // SH/SW address misaligned
    EXC_ECALL_M          = 4'd11  // ECALL from Machine mode
} exc_cause_t;

/*---------------------------------------------------------------*/
/* Pipeline Register Structs                                     */
/*---------------------------------------------------------------*/
typedef struct packed {
    logic        valid;
    logic [31:0] pc;
    logic [31:0] pc4;
    logic [31:0] instr;
    logic        exc_valid;
    exc_cause_t  exc_cause;
    logic [31:0] exc_tval;
} if_id_t;

typedef struct packed {
    logic        valid;
    logic [31:0] pc;
    logic [31:0] pc4;
    logic [31:0] rs1_data;
    logic [31:0] rs2_data;
    logic [31:0] imm;
    logic [4:0]  rs1_addr;
    logic [4:0]  rs2_addr;
    logic [4:0]  rd_addr;
    logic [2:0]  funct3;
    alu_op_t     alu_op;
    alu_a_sel_t  alu_src_a_sel;
    logic        alu_src_b_imm;
    logic        branch;
    logic        jump;
    logic        jalr;
    logic        mem_read;
    logic        mem_write;
    logic        reg_write;
    wb_sel_t     wb_sel;
    logic        csr_en;
    csr_op_t     csr_op;
    logic        csr_use_imm;
    logic [11:0] csr_addr;
    logic        mret;
    logic        exc_valid;
    exc_cause_t  exc_cause;
    logic [31:0] exc_tval;
} id_ex_t;

typedef struct packed {
    logic        valid;
    logic [31:0] pc;
    logic [31:0] pc4;
    logic [31:0] alu_result;
    logic [31:0] rs1_data;   // rs1 (for CSR write)
    logic [31:0] rs2_data;   // rs2 (for Store write)
    logic [4:0]  rs1_addr;   // Also 5-bit zimm for CSRRWI/SI/CI
    logic [4:0]  rd_addr;
    logic [2:0]  funct3;
    logic        mem_read;
    logic        mem_write;
    logic        reg_write;
    wb_sel_t     wb_sel;
    logic        csr_en;
    csr_op_t     csr_op;
    logic        csr_use_imm;
    logic [11:0] csr_addr;
    logic        mret;
    logic        exc_valid;
    exc_cause_t  exc_cause;
    logic [31:0] exc_tval;
} ex_mem_t;

typedef struct packed {
    logic        valid;
    logic [31:0] pc4;
    logic [31:0] alu_result;
    logic [31:0] mem_rdata;
    logic [31:0] csr_rdata;
    logic [4:0]  rd_addr;
    logic        reg_write;
    wb_sel_t     wb_sel;
} mem_wb_t;


endpackage