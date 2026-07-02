`ifndef __VTOP_SV
`define __VTOP_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/pipeline.sv"
`include "../cvfpu/src/fpnew_pkg.sv"
`include "src/Fetch/BranchPredictor.sv"
`include "src/Fetch/Decompressor.sv"
`include "src/Fetch/Fetch.sv"
`include "src/Decode/Control.sv"
`include "src/Decode/ImmGen.sv"
`include "src/Decode/Decode.sv"
`include "src/Decode/FRegFile.sv"
`include "src/Execute/Arithmetic/ALU.sv"
`include "src/Execute/Arithmetic/Multiplier.sv"
`include "src/Execute/Arithmetic/Divider.sv"
`include "src/Execute/Arithmetic/MDU.sv"
`include "src/Execute/Arithmetic/FpuCvfpu.sv"
`include "src/Execute/ControlFlow/BranchUnit.sv"
`include "src/Execute/ControlFlow/JumpUnit.sv"
`include "src/Execute/ControlFlow/BranchPredictorUpdate.sv"
`include "src/Execute/Trap/AsyncTrapSync.sv"
`include "src/Execute/Trap/InterruptFrontEnd.sv"
`include "src/Execute/Trap/ExceptionUnit.sv"
`include "src/Execute/Trap/TrapUnit.sv"
`include "src/Execute/Execute.sv"
`include "src/Execute/CsrFile.sv"
`include "src/Memory/Memory.sv"
`include "src/Decode/RegFile.sv"
`include "src/WriteBack/WriteBack.sv"
`include "src/Hazard/StallUnit.sv"
`include "src/Hazard/HazardUnit.sv"
`include "src/Hazard/ForwardingUnit.sv"
`include "src/PipelineReg.sv"
`include "src/core.sv"
`include "util/IBusToCBus.sv"
`include "util/DBusToCBus.sv"
`include "util/CBusArbiter.sv"

`endif
module VTop
    import common::*;(
    input logic clk, reset,

    output cbus_req_t  oreq,
    input  cbus_resp_t oresp,
    input logic trint, swint, exint
);

    ibus_req_t  ireq;
    ibus_resp_t iresp;
    dbus_req_t  dreq;
    dbus_resp_t dresp;
    cbus_req_t  icreq,  dcreq;
    cbus_resp_t icresp, dcresp;

    u64  satp;
    u64  pmpaddr0;
    u64  pmpcfg0;
    u2   priv_mode;
    logic skip;
    mmu_fault_t mmu_fault;

    core core(
        .clk, .reset,
        .ireq, .iresp,
        .dreq, .dresp,
        .trint, .swint, .exint,
        .satp(satp),
        .priv_mode(priv_mode),
        .pmpaddr0(pmpaddr0),
        .pmpcfg0(pmpcfg0),
        .skip(skip),
        .mmu_fault(mmu_fault)
    );

    IBusToCBus icvt(.*);
    DBusToCBus dcvt(.*);

    CBusArbiter mux(
        .clk(clk), .reset,
        .satp(satp),
        .pmpaddr0(pmpaddr0),
        .pmpcfg0(pmpcfg0),
        .priviledge_mode(priv_mode),
        .ireqs({icreq, dcreq}),
        .iresps({icresp, dcresp}),
        .oreq(oreq),
        .oresp(oresp),
        .skip(skip),
        .fault(mmu_fault)
    );

endmodule

`endif
