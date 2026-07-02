`ifdef VERILATOR
`include "include/common.sv"
`endif

module Decompressor import common::*;(
    input  u32   raw_instr,
    output u32   instr,
    output logic is_rvc,
    output logic illegal
);
    u16 c;
    u2  quadrant;
    u3  funct3;
    u5  rd_rs1;
    u5  rs2;
    u5  rd_p;
    u5  rs1_p;
    u5  rs2_p;

    assign c = raw_instr[15:0];
    assign quadrant = c[1:0];
    assign funct3 = c[15:13];
    assign rd_rs1 = c[11:7];
    assign rs2 = c[6:2];
    assign rd_p = {2'b01, c[4:2]};
    assign rs1_p = {2'b01, c[9:7]};
    assign rs2_p = {2'b01, c[4:2]};
    assign is_rvc = raw_instr[1:0] != 2'b11;

    function automatic u32 r_type(input u7 funct7, input u5 rs2_i, input u5 rs1_i,
                                  input u3 funct3_i, input u5 rd_i, input u7 opcode);
        r_type = {funct7, rs2_i, rs1_i, funct3_i, rd_i, opcode};
    endfunction

    function automatic u32 i_type(input logic [11:0] imm, input u5 rs1_i,
                                  input u3 funct3_i, input u5 rd_i, input u7 opcode);
        i_type = {imm, rs1_i, funct3_i, rd_i, opcode};
    endfunction

    function automatic u32 s_type(input logic [11:0] imm, input u5 rs2_i,
                                  input u5 rs1_i, input u3 funct3_i, input u7 opcode);
        s_type = {imm[11:5], rs2_i, rs1_i, funct3_i, imm[4:0], opcode};
    endfunction

    function automatic u32 b_type(input logic [12:0] imm, input u5 rs2_i,
                                  input u5 rs1_i, input u3 funct3_i);
        b_type = {imm[12], imm[10:5], rs2_i, rs1_i, funct3_i, imm[4:1], imm[11], 7'b1100011};
    endfunction

    function automatic u32 u_type(input logic [19:0] imm, input u5 rd_i, input u7 opcode);
        u_type = {imm, rd_i, opcode};
    endfunction

    function automatic u32 j_type(input logic [20:0] imm, input u5 rd_i);
        j_type = {imm[20], imm[10:1], imm[11], imm[19:12], rd_i, 7'b1101111};
    endfunction

    logic [11:0] imm12;
    logic [12:0] imm13;
    logic [20:0] imm21;

    always_comb begin
        instr = raw_instr;
        illegal = 1'b0;
        imm12 = '0;
        imm13 = '0;
        imm21 = '0;

        if (is_rvc) begin
            instr = 32'b0; // illegal instruction unless a case below overwrites it.
            unique case (quadrant)
                2'b00: begin
                    unique case (funct3)
                        3'b000: begin // C.ADDI4SPN
                            imm12 = {2'b0, c[10:7], c[12:11], c[5], c[6], 2'b00};
                            if (imm12 == 12'b0) illegal = 1'b1;
                            instr = i_type(imm12, 5'd2, 3'b000, rd_p, 7'b0010011);
                        end
                        3'b001: begin // C.FLD
                            imm12 = {4'b0, c[6:5], c[12:10], 3'b000};
                            instr = i_type(imm12, rs1_p, 3'b011, rd_p, 7'b0000111);
                        end
                        3'b010: begin // C.LW
                            imm12 = {5'b0, c[5], c[12:10], c[6], 2'b00};
                            instr = i_type(imm12, rs1_p, 3'b010, rd_p, 7'b0000011);
                        end
                        3'b011: begin // C.LD
                            imm12 = {4'b0, c[6:5], c[12:10], 3'b000};
                            instr = i_type(imm12, rs1_p, 3'b011, rd_p, 7'b0000011);
                        end
                        3'b101: begin // C.FSD
                            imm12 = {4'b0, c[6:5], c[12:10], 3'b000};
                            instr = s_type(imm12, rs2_p, rs1_p, 3'b011, 7'b0100111);
                        end
                        3'b110: begin // C.SW
                            imm12 = {5'b0, c[5], c[12:10], c[6], 2'b00};
                            instr = s_type(imm12, rs2_p, rs1_p, 3'b010, 7'b0100011);
                        end
                        3'b111: begin // C.SD
                            imm12 = {4'b0, c[6:5], c[12:10], 3'b000};
                            instr = s_type(imm12, rs2_p, rs1_p, 3'b011, 7'b0100011);
                        end
                        default: illegal = 1'b1;
                    endcase
                end

                2'b01: begin
                    unique case (funct3)
                        3'b000: begin // C.NOP/C.ADDI
                            imm12 = {{6{c[12]}}, c[12], c[6:2]};
                            instr = i_type(imm12, rd_rs1, 3'b000, rd_rs1, 7'b0010011);
                        end
                        3'b001: begin // C.ADDIW (RV64)
                            imm12 = {{6{c[12]}}, c[12], c[6:2]};
                            if (rd_rs1 == 5'b0) illegal = 1'b1;
                            instr = i_type(imm12, rd_rs1, 3'b000, rd_rs1, 7'b0011011);
                        end
                        3'b010: begin // C.LI
                            imm12 = {{6{c[12]}}, c[12], c[6:2]};
                            if (rd_rs1 == 5'b0) illegal = 1'b1;
                            instr = i_type(imm12, 5'd0, 3'b000, rd_rs1, 7'b0010011);
                        end
                        3'b011: begin
                            if (rd_rs1 == 5'd2) begin // C.ADDI16SP
                                imm12 = {{2{c[12]}}, c[12], c[4:3], c[5], c[2], c[6], 4'b0000};
                                if (imm12 == 12'b0) illegal = 1'b1;
                                instr = i_type(imm12, 5'd2, 3'b000, 5'd2, 7'b0010011);
                            end else begin // C.LUI
                                if (rd_rs1 == 5'b0 || {c[12], c[6:2]} == 6'b0) illegal = 1'b1;
                                instr = u_type({{14{c[12]}}, c[12], c[6:2]}, rd_rs1, 7'b0110111);
                            end
                        end
                        3'b100: begin
                            unique case (c[11:10])
                                2'b00: begin // C.SRLI
                                    imm12 = {6'b000000, c[12], c[6:2]};
                                    instr = i_type(imm12, rs1_p, 3'b101, rs1_p, 7'b0010011);
                                end
                                2'b01: begin // C.SRAI
                                    imm12 = {6'b010000, c[12], c[6:2]};
                                    instr = i_type(imm12, rs1_p, 3'b101, rs1_p, 7'b0010011);
                                end
                                2'b10: begin // C.ANDI
                                    imm12 = {{6{c[12]}}, c[12], c[6:2]};
                                    instr = i_type(imm12, rs1_p, 3'b111, rs1_p, 7'b0010011);
                                end
                                default: begin
                                    unique case ({c[12], c[6:5]})
                                        3'b000: instr = r_type(7'b0100000, rs2_p, rs1_p, 3'b000, rs1_p, 7'b0110011); // C.SUB
                                        3'b001: instr = r_type(7'b0000000, rs2_p, rs1_p, 3'b100, rs1_p, 7'b0110011); // C.XOR
                                        3'b010: instr = r_type(7'b0000000, rs2_p, rs1_p, 3'b110, rs1_p, 7'b0110011); // C.OR
                                        3'b011: instr = r_type(7'b0000000, rs2_p, rs1_p, 3'b111, rs1_p, 7'b0110011); // C.AND
                                        3'b100: instr = r_type(7'b0100000, rs2_p, rs1_p, 3'b000, rs1_p, 7'b0111011); // C.SUBW
                                        3'b101: instr = r_type(7'b0000000, rs2_p, rs1_p, 3'b000, rs1_p, 7'b0111011); // C.ADDW
                                        default: illegal = 1'b1;
                                    endcase
                                end
                            endcase
                        end
                        3'b101: begin // C.J
                            imm21 = {{9{c[12]}}, c[12], c[8], c[10:9], c[6], c[7], c[2], c[11], c[5:3], 1'b0};
                            instr = j_type(imm21, 5'd0);
                        end
                        3'b110, 3'b111: begin // C.BEQZ/C.BNEZ
                            imm13 = {{4{c[12]}}, c[12], c[6:5], c[2], c[11:10], c[4:3], 1'b0};
                            instr = b_type(imm13, 5'd0, rs1_p, funct3[0] ? 3'b001 : 3'b000);
                        end
                    endcase
                end

                2'b10: begin
                    unique case (funct3)
                        3'b000: begin // C.SLLI
                            imm12 = {6'b000000, c[12], c[6:2]};
                            if (rd_rs1 == 5'b0) illegal = 1'b1;
                            instr = i_type(imm12, rd_rs1, 3'b001, rd_rs1, 7'b0010011);
                        end
                        3'b001: begin // C.FLDSP
                            imm12 = {3'b0, c[4:2], c[12], c[6:5], 3'b000};
                            if (rd_rs1 == 5'b0) illegal = 1'b1;
                            instr = i_type(imm12, 5'd2, 3'b011, rd_rs1, 7'b0000111);
                        end
                        3'b010: begin // C.LWSP
                            imm12 = {4'b0, c[3:2], c[12], c[6:4], 2'b00};
                            if (rd_rs1 == 5'b0) illegal = 1'b1;
                            instr = i_type(imm12, 5'd2, 3'b010, rd_rs1, 7'b0000011);
                        end
                        3'b011: begin // C.LDSP
                            imm12 = {3'b0, c[4:2], c[12], c[6:5], 3'b000};
                            if (rd_rs1 == 5'b0) illegal = 1'b1;
                            instr = i_type(imm12, 5'd2, 3'b011, rd_rs1, 7'b0000011);
                        end
                        3'b100: begin
                            if (!c[12] && rs2 == 5'b0) begin // C.JR
                                if (rd_rs1 == 5'b0) illegal = 1'b1;
                                instr = i_type(12'b0, rd_rs1, 3'b000, 5'd0, 7'b1100111);
                            end else if (!c[12]) begin // C.MV
                                if (rd_rs1 == 5'b0) illegal = 1'b1;
                                instr = r_type(7'b0000000, rs2, 5'd0, 3'b000, rd_rs1, 7'b0110011);
                            end else if (rs2 == 5'b0 && rd_rs1 == 5'b0) begin // C.EBREAK
                                instr = 32'h0010_0073;
                            end else if (rs2 == 5'b0) begin // C.JALR
                                instr = i_type(12'b0, rd_rs1, 3'b000, 5'd1, 7'b1100111);
                            end else begin // C.ADD
                                if (rd_rs1 == 5'b0) illegal = 1'b1;
                                instr = r_type(7'b0000000, rs2, rd_rs1, 3'b000, rd_rs1, 7'b0110011);
                            end
                        end
                        3'b101: begin // C.FSDSP
                            imm12 = {3'b0, c[9:7], c[12:10], 3'b000};
                            instr = s_type(imm12, rs2, 5'd2, 3'b011, 7'b0100111);
                        end
                        3'b110: begin // C.SWSP
                            imm12 = {4'b0, c[8:7], c[12:9], 2'b00};
                            instr = s_type(imm12, rs2, 5'd2, 3'b010, 7'b0100011);
                        end
                        3'b111: begin // C.SDSP
                            imm12 = {3'b0, c[9:7], c[12:10], 3'b000};
                            instr = s_type(imm12, rs2, 5'd2, 3'b011, 7'b0100011);
                        end
                        default: illegal = 1'b1;
                    endcase
                end

                default: illegal = 1'b1;
            endcase

            if (illegal) instr = 32'b0;
        end
    end
endmodule
