`ifndef HDLTOP_INCLUDED
`define HDLTOP_INCLUDED

module hdlTop;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*; // DUT-CONNECT: uvm_config_db, to publish the fabric node IDs
  import chiGlobalsPkg::*;

  bit clk;
  bit reset = 1'b1; // DUT-CONNECT: active high, released below (the RTL needs a reset; it was never asserted)

  always #5 clk = ~clk;

  initial begin // DUT-CONNECT
    repeat (10) @(posedge clk);
    reset = 1'b0;
  end

  // ===========================================================================
  // DUT-CONNECT: the CHI fabric (rtl/top/chi_interconnect_top.sv)
  // ===========================================================================

  // ---- Configuration: the RTL default, with the widths the DV uses ----------
  function automatic chi_cfg_pkg::chi_cfg_t makeDutCfg();
    chi_cfg_pkg::chi_cfg_t cfg;
    cfg = chi_cfg_pkg::CHI_CFG_DEFAULT;  // 4 RN-F, 1 RN-I, 2 SN-F, 1 SN-I, 4 HN-F, 1 HN-I, 1 MN, 3x3 mesh
    cfg.nodeIdW     = NODEID_Width;      // 7
    cfg.addrW       = ADDRESSWIDTH;      // 48
    cfg.dataW       = DW;                // 128
    cfg.dataCheckEn = (DataCheck_W != 0);
    cfg.poisonEn    = (Poison_W != 0);
    cfg.numHnf      = numOfHnf;
    cfg.numHni      = numOfHni;
    cfg.numMn       = numOfMn;
    // Every HN-F keeps its memory on SN-F 0: the DV main memory
    // (subordinate 0, mainMemory = 1) holds all data and page tables.
    cfg.hnfSnfMap   = chi_cfg_pkg::HNF_SNF_MAP_TABLE;
    return cfg;
  endfunction
  localparam chi_cfg_pkg::chi_cfg_t DUT_CFG = makeDutCfg();

  // Node ordinals, in the RTL's order: RN-F, RN-D, RN-I, SN-F, SN-I, HN-F, HN-I, MN.
  localparam int unsigned DUT_NUM_REQ  = DUT_CFG.numRnf + DUT_CFG.numRnd + DUT_CFG.numRni;
  localparam int unsigned DUT_NUM_SUB  = DUT_CFG.numSnf + DUT_CFG.numSni;
  localparam int unsigned DUT_NUM_NODES = DUT_NUM_REQ + DUT_NUM_SUB
                                          + DUT_CFG.numHnf + DUT_CFG.numHni + DUT_CFG.numMn;
  localparam int unsigned OFF_SNF = DUT_NUM_REQ;
  localparam int unsigned OFF_SNI = OFF_SNF + DUT_CFG.numSnf;
  localparam int unsigned OFF_HNF = OFF_SNI + DUT_CFG.numSni;
  localparam int unsigned OFF_HNI = OFF_HNF + DUT_CFG.numHnf;
  localparam int unsigned OFF_MN  = OFF_HNI + DUT_CFG.numHni;

  localparam int unsigned HNF_TO_SNF [DUT_CFG.numHnf-1:0] = '{default:0};

  // ---- Node IDs: the ones the RTL would pick itself -------------------------
  // The RTL routes on fields inside each NodeID (crosspoint, device port) and
  // refuses IDs that do not match the node's mesh position, so the DV's own
  // IDs (8, 1289, 266, ...) cannot be used. These are computed exactly as
  // chi_interconnect_top computes its automatic IDs, passed to it explicitly,
  // and published to the DV below.
  typedef logic [chi_cfg_pkg::CHI_MAX_NODEID_W-1:0] dut_node_ids_t [DUT_NUM_NODES-1:0];
  function automatic dut_node_ids_t makeDutNodeIds();
    dut_node_ids_t ids;
    chi_pkg::chi_hnf_snf_table_t hnfSnfTable;
    chi_pkg::chi_placement_table_t placements;
    foreach (hnfSnfTable[k]) hnfSnfTable[k] = '0;   // HNF_TO_SNF, all zero
    placements = chi_pkg::autoPlacements(DUT_CFG, hnfSnfTable);
    for (int unsigned n = 0; n < DUT_NUM_NODES; n++)
      ids[n] = chi_pkg::encodeXpNodeId(DUT_CFG,
                 chi_pkg::xpIndexOfPlacement(DUT_CFG, placements[n]),
                 int'(placements[n].devicePort), n);
    return ids;
  endfunction
  localparam dut_node_ids_t DUT_NODE_IDS = makeDutNodeIds();

  // ---- System Address Map (HN partitioning) --------------------------------
  // Region 0 (checked first): the io window      -> DIRECT to the HN-I
  // Region 1: normal pages + page tables (tlb)   -> HASH over the 4 HN-Fs
  //   normal 0x000_0000 - 0x09F_FFFF, io 0x0A0_0000 - 0x13F_FFFF,
  //   tlb    0x140_0000 - 0xD1F_FFFF (chiGlobalsPkg, numOfProcess = 10)
  // A limit must end in 0x3F (whole 64-byte lines), so the tlb end is rounded up.
  localparam int unsigned DUT_NUM_REGIONS = 2;
  localparam logic [ADDRESSWIDTH-1:0] REGION_BASE [DUT_NUM_REGIONS-1:0] = '{
    0: ADDRESSWIDTH'(ioAddressMapStartingAddress),
    1: ADDRESSWIDTH'(normalMemAddressMapStartingAddress)};
  localparam logic [ADDRESSWIDTH-1:0] REGION_LIMIT [DUT_NUM_REGIONS-1:0] = '{
    0: ADDRESSWIDTH'(ioAddressMapEndingAddress),
    1: ADDRESSWIDTH'(tlbAddressMapEndingAddress | 'h3F)};
  localparam logic [chi_cfg_pkg::CHI_NODEID_SLOT_W-1:0] REGION_TARGET [DUT_NUM_REGIONS-1:0] = '{
    0: DUT_NODE_IDS[OFF_HNI],
    1: '0};                                    // ignored by a HASH region
  localparam logic [chi_cfg_pkg::CHI_SAM_ATTR_W-1:0] REGION_ATTRIBUTES [DUT_NUM_REGIONS-1:0] = '{
    0: chi_cfg_pkg::samAttributes(chi_cfg_pkg::SAM_REGION_DIRECT,
                                  chi_pkg::pasLegalMask(DUT_CFG), 1'b1),
    1: chi_cfg_pkg::samAttributes(chi_cfg_pkg::SAM_REGION_HNF_HASH,
                                  chi_pkg::pasLegalMask(DUT_CFG), 1'b1)};

  // ---- One set of interfaces, shared by the BFMs and the fabric -------------
  // Grouped by the fabric's port type and declared [N-1:0] like its ports
  // (interface arrays connect by position).
  // DV request node i     -> RN-F i (i < numRnf), then RN-I.
  // DV subordinate node j -> SN-F j (j < numSnf), then SN-I.
  `define CHI_DUT_IF chiInterface #(.REQ_FLIT_WIDTH(REQ_FLIT_WIDTH), .RSP_FLIT_WIDTH(RSP_FLIT_WIDTH), \
                                    .SNP_FLIT_WIDTH(SNP_FLIT_WIDTH), .DAT_FLIT_WIDTH(DAT_FLIT_WIDTH))
  `CHI_DUT_IF rnfIf [DUT_CFG.numRnf-1:0] (clk, reset);
  `CHI_DUT_IF rndIf [0:0]                (clk, reset); // numRnd = 0: placeholder the port needs
  `CHI_DUT_IF rniIf [DUT_CFG.numRni-1:0] (clk, reset);
  `CHI_DUT_IF snfIf [DUT_CFG.numSnf-1:0] (clk, reset);
  `CHI_DUT_IF sniIf [DUT_CFG.numSni-1:0] (clk, reset);
  `undef CHI_DUT_IF

  generate
    for (genvar i = 0; i < NUMOFREQUESTNODE; i++) begin : rn
      if (i < DUT_CFG.numRnf) begin : rnf
        chiRequestNodeAgentBfm#(i) chiRequestNodeAgentBfmHandle(rnfIf[i]);
      end else begin : rni
        chiRequestNodeAgentBfm#(i) chiRequestNodeAgentBfmHandle(rniIf[i - DUT_CFG.numRnf]);
      end
    end
    for (genvar j = 0; j < NUMOFSUBORDINATENODE; j++) begin : sn
      if (j < DUT_CFG.numSnf) begin : snf
        chiSubordinateNodeAgentBfm#(j) chiSubordinateNodeAgentBfmHandle(snfIf[j]);
      end else begin : sni
        chiSubordinateNodeAgentBfm#(j) chiSubordinateNodeAgentBfmHandle(sniIf[j - DUT_CFG.numSnf]);
      end
    end
  endgenerate

  chi_interconnect_top #(
    .CFG(DUT_CFG),
    .NUM_REGIONS(DUT_NUM_REGIONS),
    .NODE_IDS(DUT_NODE_IDS),
    .HNF_TO_SNF(HNF_TO_SNF),
    .USE_DEFAULT_REGIONS(1'b0),
    .REGION_BASE(REGION_BASE),
    .REGION_LIMIT(REGION_LIMIT),
    .REGION_TARGET(REGION_TARGET),
    .REGION_ATTRIBUTES(REGION_ATTRIBUTES)
  ) dut (
    .clk(clk),
    .resetn(!reset),
    .rnf(rnfIf), .rnd(rndIf), .rni(rniIf), .snf(snfIf), .sni(sniIf),
    // APB configuration port unused (cfgAccess = CFG_PARAM_ONLY)
    .PADDR('0), .PSEL(1'b0), .PENABLE(1'b0), .PWRITE(1'b0), .PWDATA('0),
    .PSTRB('0), .PPROT('0), .PNSE(1'b0),
    .PRDATA(), .PREADY(), .PSLVERR(),
    .linkUp(), .linkParityError(), .linkCreditError(),
    .rasIrq(), .gpcRasIrq()
  );

  // ---- Checks and node IDs for the DV ----------------------------------------
  initial begin
    if (NUMOFREQUESTNODE != DUT_NUM_REQ)
      $fatal(1, "DUT-CONNECT: NUMOFREQUESTNODE = %0d but the fabric has %0d request ports",
             NUMOFREQUESTNODE, DUT_NUM_REQ);
    if (NUMOFSUBORDINATENODE != DUT_NUM_SUB)
      $fatal(1, "DUT-CONNECT: NUMOFSUBORDINATENODE = %0d but the fabric has %0d subordinate ports",
             NUMOFSUBORDINATENODE, DUT_NUM_SUB);

    // chiBaseTest reads these and uses them in place of its own node IDs.
    for (int n = 0; n < DUT_NUM_REQ; n++)
      uvm_config_db#(int)::set(null, "*", $sformatf("chiFabricRnNodeId[%0d]", n), int'(DUT_NODE_IDS[n]));
    for (int n = 0; n < DUT_CFG.numHnf; n++)
      uvm_config_db#(int)::set(null, "*", $sformatf("chiFabricHnfNodeId[%0d]", n), int'(DUT_NODE_IDS[OFF_HNF+n]));
    uvm_config_db#(int)::set(null, "*", "chiFabricHniNodeId", int'(DUT_NODE_IDS[OFF_HNI]));
    uvm_config_db#(int)::set(null, "*", "chiFabricMnNodeId",  int'(DUT_NODE_IDS[OFF_MN]));
  end
endmodule
`endif
