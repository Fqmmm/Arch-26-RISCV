`ifdef VERILATOR
`include "include/common.sv"
`endif

module WriteBack import common::*; import pipeline::*;(
    input  mem_wb_t mem_wb_in,
    output u64      wb_data,
    output u5       wb_addr,
    output logic    reg_we
);
    assign wb_data = mem_wb_in.wb_data;
    assign wb_addr = mem_wb_in.wb_addr;
    assign reg_we  = mem_wb_in.ctrl.reg_we && mem_wb_in.valid;
endmodule
