`ifndef __CBUSARBITER_SV
`define __CBUSARBITER_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "util/MMU.sv"
`endif

module CBusArbiter
    import common::*;(
    input logic clk, reset,
    input u64 satp,
    input u64 pmpaddr0,
    input u64 pmpcfg0,
    input u2  priviledge_mode,

    input  cbus_req_t  [1:0] ireqs,
    output cbus_resp_t [1:0] iresps,
    output cbus_req_t  oreq,
    input  cbus_resp_t oresp,

    output logic skip,
    output mmu_fault_t fault
);

    cbus_req_t  req_virt;
    cbus_resp_t resp_virt;
    logic       req_is_fetch;

    MMU mmu_inst (
        .clk(clk),
        .reset(reset),
        .req_virt(req_virt),
        .req_phys(oreq),
        .resp_phys(oresp),
        .resp_virt(resp_virt),
        .satp(satp),
        .pmpaddr0(pmpaddr0),
        .pmpcfg0(pmpcfg0),
        .priviledge_mode(priviledge_mode),
        .is_fetch(req_is_fetch),
        .skip(skip),
        .fault(fault)
    );
    logic busy;
    int index, select;
    cbus_req_t saved_req, selected_req;

    assign req_virt = busy ? ireqs[index] : '0;
    assign req_is_fetch = busy && (index == 1);
    assign selected_req = ireqs[select];

    always_comb begin
        select = 0;
        for (int i = 0; i < 2; i++) begin
            if (ireqs[i].valid) begin
                select = i;
                break;
            end
        end
    end

    always_comb begin
        iresps = '0;
        if (busy) begin
            for (int i = 0; i < 2; i++) begin
                if (index == i)
                    iresps[i] = resp_virt;
            end
        end
    end

    always_ff @(posedge clk)
    if (~reset) begin
        if (busy) begin
            if (resp_virt.last)
                {busy, saved_req} <= '0;
        end else begin
            busy <= selected_req.valid;
            index <= select;
            saved_req <= selected_req;
        end
    end else begin
        {busy, index, saved_req} <= '0;
    end

    `UNUSED_OK({saved_req});
endmodule



`endif
