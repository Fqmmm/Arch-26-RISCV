`ifdef VERILATOR
`include "include/common.sv"
`endif

module PipelineReg import common::*; import pipeline::*;
#(type T = logic) (
    input  logic clk, reset,
    input  logic stall,
    input  logic flush,
    input  T     in,
    output T     out
);
    always_ff @(posedge clk) begin
        if (reset || flush)
            out <= '0;
        else if (!stall)
            out <= in;
    end
endmodule
