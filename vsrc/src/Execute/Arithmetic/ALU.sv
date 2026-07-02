`ifdef VERILATOR
`include "include/common.sv"
`endif

module ALU import common::*; import pipeline::*;(
    input  u64      a,
    input  u64      b,
    input  alu_op_t op,
    input  logic    is_word,
    output u64      result
);
    logic [31:0] res32;     // 32位运算的结果
    logic [63:0] res64;     // 64位运算的结果

    function automatic logic [6:0] clz64(input logic [63:0] value);
        logic found;
        logic [6:0] idx;
        begin
            clz64 = 7'd64;
            found = 1'b0;
            for (idx = 7'd0; idx < 7'd64; idx++) begin
                if (!found && value[6'd63 - idx[5:0]]) begin
                    clz64 = idx;
                    found = 1'b1;
                end
            end
        end
    endfunction

    function automatic logic [5:0] clz32(input logic [31:0] value);
        logic found;
        logic [5:0] idx;
        begin
            clz32 = 6'd32;
            found = 1'b0;
            for (idx = 6'd0; idx < 6'd32; idx++) begin
                if (!found && value[5'd31 - idx[4:0]]) begin
                    clz32 = idx;
                    found = 1'b1;
                end
            end
        end
    endfunction

    function automatic logic [6:0] ctz64(input logic [63:0] value);
        logic found;
        logic [6:0] idx;
        begin
            ctz64 = 7'd64;
            found = 1'b0;
            for (idx = 7'd0; idx < 7'd64; idx++) begin
                if (!found && value[idx[5:0]]) begin
                    ctz64 = idx;
                    found = 1'b1;
                end
            end
        end
    endfunction

    function automatic logic [5:0] ctz32(input logic [31:0] value);
        logic found;
        logic [5:0] idx;
        begin
            ctz32 = 6'd32;
            found = 1'b0;
            for (idx = 6'd0; idx < 6'd32; idx++) begin
                if (!found && value[idx[4:0]]) begin
                    ctz32 = idx;
                    found = 1'b1;
                end
            end
        end
    endfunction

    function automatic logic [6:0] cpop64(input logic [63:0] value);
        begin
            cpop64 = '0;
            for (int i = 0; i < 64; i++) begin
                cpop64 = cpop64 + {6'b0, value[i]};
            end
        end
    endfunction

    function automatic logic [5:0] cpop32(input logic [31:0] value);
        begin
            cpop32 = '0;
            for (int i = 0; i < 32; i++) begin
                cpop32 = cpop32 + {5'b0, value[i]};
            end
        end
    endfunction

    function automatic logic [63:0] rol64(input logic [63:0] value, input logic [5:0] shamt);
        begin
            rol64 = (shamt == 6'd0) ? value : ((value << shamt) | (value >> (7'd64 - {1'b0, shamt})));
        end
    endfunction

    function automatic logic [63:0] ror64(input logic [63:0] value, input logic [5:0] shamt);
        begin
            ror64 = (shamt == 6'd0) ? value : ((value >> shamt) | (value << (7'd64 - {1'b0, shamt})));
        end
    endfunction

    function automatic logic [31:0] rol32(input logic [31:0] value, input logic [4:0] shamt);
        begin
            rol32 = (shamt == 5'd0) ? value : ((value << shamt) | (value >> (6'd32 - {1'b0, shamt})));
        end
    endfunction

    function automatic logic [31:0] ror32(input logic [31:0] value, input logic [4:0] shamt);
        begin
            ror32 = (shamt == 5'd0) ? value : ((value >> shamt) | (value << (6'd32 - {1'b0, shamt})));
        end
    endfunction

    function automatic logic [63:0] orc_b(input logic [63:0] value);
        begin
            for (int i = 0; i < 8; i++) begin
                orc_b[i*8 +: 8] = (|value[i*8 +: 8]) ? 8'hff : 8'h00;
            end
        end
    endfunction

    always_comb begin
        res32 = '0;
        res64 = '0;
        
        if (is_word) begin  // 32位操作
            case (op)
                ALU_ADD: res32 = a[31:0] + b[31:0];
                ALU_SUB: res32 = a[31:0] - b[31:0];
                ALU_SLL: res32 = a[31:0] << b[4:0];
                ALU_SRL: res32 = a[31:0] >> b[4:0];
                ALU_SRA: res32 = $signed(a[31:0]) >>> b[4:0];
                ALU_SLT:  res32 = $signed(a[31:0]) < $signed(b[31:0]) ? 1 : 0;  // 有符号比较
                ALU_SLTU: res32 = a[31:0] < b[31:0] ? 1 : 0;                    // 无符号比较
                ALU_CLZ:  res32 = {26'b0, clz32(a[31:0])};
                ALU_CTZ:  res32 = {26'b0, ctz32(a[31:0])};
                ALU_CPOP: res32 = {26'b0, cpop32(a[31:0])};
                ALU_ROL:  res32 = rol32(a[31:0], b[4:0]);
                ALU_ROR:  res32 = ror32(a[31:0], b[4:0]);
                default: res32 = '0;
            endcase
        end else begin      // 64位操作
            case (op)
                ALU_ADD:  res64 = a + b;
                ALU_SUB:  res64 = a - b;
                ALU_AND:  res64 = a & b;
                ALU_OR:   res64 = a | b;
                ALU_XOR:  res64 = a ^ b;
                ALU_SLL:  res64 = a << b[5:0];
                ALU_SRL:  res64 = a >> b[5:0];
                ALU_SRA:  res64 = $signed(a) >>> b[5:0];
                ALU_SLT:  res64 = $signed(a) < $signed(b) ? 1 : 0;  // 有符号比较
                ALU_SLTU: res64 = a < b ? 1 : 0;                    // 无符号比较
                ALU_SH1ADD:    res64 = (a << 1) + b;
                ALU_SH2ADD:    res64 = (a << 2) + b;
                ALU_SH3ADD:    res64 = (a << 3) + b;
                ALU_ADD_UW:    res64 = {32'b0, a[31:0]} + b;
                ALU_SH1ADD_UW: res64 = ({32'b0, a[31:0]} << 1) + b;
                ALU_SH2ADD_UW: res64 = ({32'b0, a[31:0]} << 2) + b;
                ALU_SH3ADD_UW: res64 = ({32'b0, a[31:0]} << 3) + b;
                ALU_SLLI_UW:   res64 = {32'b0, a[31:0]} << b[5:0];
                ALU_ANDN:      res64 = a & ~b;
                ALU_ORN:       res64 = a | ~b;
                ALU_XNOR:      res64 = ~(a ^ b);
                ALU_CLZ:       res64 = {57'b0, clz64(a)};
                ALU_CTZ:       res64 = {57'b0, ctz64(a)};
                ALU_CPOP:      res64 = {57'b0, cpop64(a)};
                ALU_MIN:       res64 = ($signed(a) < $signed(b)) ? a : b;
                ALU_MAX:       res64 = ($signed(a) > $signed(b)) ? a : b;
                ALU_MINU:      res64 = (a < b) ? a : b;
                ALU_MAXU:      res64 = (a > b) ? a : b;
                ALU_SEXT_B:    res64 = {{56{a[7]}}, a[7:0]};
                ALU_SEXT_H:    res64 = {{48{a[15]}}, a[15:0]};
                ALU_ZEXT_H:    res64 = {48'b0, a[15:0]};
                ALU_ROL:       res64 = rol64(a, b[5:0]);
                ALU_ROR:       res64 = ror64(a, b[5:0]);
                ALU_ORC_B:    res64 = orc_b(a);
                ALU_REV8:      res64 = {a[7:0], a[15:8], a[23:16], a[31:24],
                                         a[39:32], a[47:40], a[55:48], a[63:56]};
                ALU_BSET:      res64 = a | (64'b1 << b[5:0]);
                ALU_BCLR:      res64 = a & ~(64'b1 << b[5:0]);
                ALU_BINV:      res64 = a ^ (64'b1 << b[5:0]);
                ALU_BEXT:      res64 = {63'b0, a[b[5:0]]};
                default:  res64 = '0;
            endcase
        end
    end

    assign result = is_word ? {{32{res32[31]}}, res32} : res64;     // res32 需要符号位扩展
endmodule
