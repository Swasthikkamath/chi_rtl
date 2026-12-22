`ifndef CHISUBORDINATENODETX_INCLUDED
    `define CHISUBORDINATENODETX_INCLUDED

    class chiSubordinateNodeTx extends uvm_sequence_item;
            `uvm_object_utils(chiSubordinateNodeTx)

            bit [6:0] opcode;
            bit [ADDR_Width-1:0] addr;
            bit [2:0] size;
            bit [1:0] order;

            bit [NODEID_Width-1:0] srcId;
            bit [NODEID_Width-1:0] tgtId;
            bit [11:0] txnId;

            bit [DW-1:0] data;
            bit [DW/8-1:0] be;
            bit [1:0] dataId;

            bit [2:0] resp;
            bit [1:0] respErr;

            extern function new(string name="chiSubordinateNodeTx");

        endclass

          function chiSubordinateNodeTx :: new(string name="chiSubordinateNodeTx");
                  super.new(name);
              endfunction
`endif

