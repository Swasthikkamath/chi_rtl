`ifndef HDLTOP_INCLUDED
`define HDLTOP_INCLUDED

module hdlTop;
  timeunit 1ns;
  timeprecision 1ps;

  import chiGlobalsPkg::*;
  import chiFabricConfigPkg::*;   // fabric config, node IDs, address map

  bit clk;
  bit reset = 1'b1;               // active high, released after 10 clocks

  always #5 clk = ~clk;
  initial begin
    repeat (10) @(posedge clk);
    reset = 1'b0;
  end

  // One set of interfaces, shared by the BFMs and the fabric, grouped by the
  // fabric's port type and declared [N-1:0] like its ports.
  chiInterface #(REQ_FLIT_WIDTH, RSP_FLIT_WIDTH, SNP_FLIT_WIDTH, DAT_FLIT_WIDTH)
    rnfIf [FABRIC_CFG.numRnf-1:0] (clk, reset),
    rndIf [0:0]                   (clk, reset),   // no RN-D; the port still needs one
    rniIf [FABRIC_CFG.numRni-1:0] (clk, reset),
    snfIf [FABRIC_CFG.numSnf-1:0] (clk, reset),
    sniIf [FABRIC_CFG.numSni-1:0] (clk, reset);

  // Request node i -> RN-F i, the last one -> RN-I.
  // Subordinate node j -> SN-F j, the last one -> SN-I.
  generate
    for (genvar i = 0; i < NUMOFREQUESTNODE; i++) begin : rn
      if (i < FABRIC_CFG.numRnf) begin : rnf
        chiRequestNodeAgentBfm#(i) chiRequestNodeAgentBfmHandle(rnfIf[i]);
      end else begin : rni
        chiRequestNodeAgentBfm#(i) chiRequestNodeAgentBfmHandle(rniIf[i - FABRIC_CFG.numRnf]);
      end
    end
    for (genvar j = 0; j < NUMOFSUBORDINATENODE; j++) begin : sn
      if (j < FABRIC_CFG.numSnf) begin : snf
        chiSubordinateNodeAgentBfm#(j) chiSubordinateNodeAgentBfmHandle(snfIf[j]);
      end else begin : sni
        chiSubordinateNodeAgentBfm#(j) chiSubordinateNodeAgentBfmHandle(sniIf[j - FABRIC_CFG.numSnf]);
      end
    end
  endgenerate

  chi_interconnect_top #(
    .CFG(FABRIC_CFG),
    .NODE_IDS(NODE_IDS),
    .HNF_TO_SNF(HNF_TO_SNF),
    .NUM_REGIONS(NUM_REGIONS),
    .USE_DEFAULT_REGIONS(1'b0),
    .REGION_BASE(REGION_BASE),
    .REGION_LIMIT(REGION_LIMIT),
    .REGION_TARGET(REGION_TARGET),
    .REGION_ATTRIBUTES(REGION_ATTRIBUTES)
  ) dut (
    .clk(clk), .resetn(!reset),
    .rnf(rnfIf), .rnd(rndIf), .rni(rniIf), .snf(snfIf), .sni(sniIf),
    // APB configuration port unused
    .PADDR('0), .PSEL(1'b0), .PENABLE(1'b0), .PWRITE(1'b0), .PWDATA('0),
    .PSTRB('0), .PPROT('0), .PNSE(1'b0),
    .PRDATA(), .PREADY(), .PSLVERR(),
    .linkUp(), .linkParityError(), .linkCreditError(),
    .rasIrq(), .gpcRasIrq()
  );
endmodule
`endif
