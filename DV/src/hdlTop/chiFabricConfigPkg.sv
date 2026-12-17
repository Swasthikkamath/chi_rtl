`ifndef CHIFABRICCONFIGPKG_INCLUDED
`define CHIFABRICCONFIGPKG_INCLUDED

// Parameters for the RTL fabric (chi_interconnect_top) instantiated in hdlTop,
// derived from chiGlobalsPkg so the DV and the fabric agree.
package chiFabricConfigPkg;
  import chiGlobalsPkg::*;

  // ---- Fabric configuration: the RTL default with the DV's widths/counts ----
  // Default: 4 RN-F, 1 RN-I, 2 SN-F, 1 SN-I, 4 HN-F, 1 HN-I, 1 MN, 3x3 mesh.
  function automatic chi_cfg_pkg::chi_cfg_t makeCfg();
    chi_cfg_pkg::chi_cfg_t cfg;
    cfg             = chi_cfg_pkg::CHI_CFG_DEFAULT;
    cfg.nodeIdW     = NODEID_Width;
    cfg.addrW       = ADDRESSWIDTH;
    cfg.dataW       = DW;
    cfg.dataCheckEn = (DataCheck_W != 0);
    cfg.poisonEn    = (Poison_W != 0);
    cfg.numHnf      = numOfHnf;
    cfg.numHni      = numOfHni;
    cfg.numMn       = numOfMn;
    cfg.hnfSnfMap   = chi_cfg_pkg::HNF_SNF_MAP_TABLE; // with HNF_TO_SNF below
    return cfg;
  endfunction
  localparam chi_cfg_pkg::chi_cfg_t FABRIC_CFG = makeCfg();

  // Every HN-F keeps its memory on SN-F 0 (the DV main memory, subordinate 0).
  localparam int unsigned HNF_TO_SNF [FABRIC_CFG.numHnf-1:0] = '{default:0};

  // ---- Node IDs --------------------------------------------------------------
  // Node ordinals in the fabric: RN-F, RN-D, RN-I, SN-F, SN-I, HN-F, HN-I, MN.
  localparam int unsigned NUM_NODES =
    FABRIC_CFG.numRnf + FABRIC_CFG.numRnd + FABRIC_CFG.numRni
    + FABRIC_CFG.numSnf + FABRIC_CFG.numSni
    + FABRIC_CFG.numHnf + FABRIC_CFG.numHni + FABRIC_CFG.numMn;
  localparam int unsigned OFF_HNI = NUM_NODES - FABRIC_CFG.numMn - FABRIC_CFG.numHni;

  // The fabric's own automatic NodeIDs, computed the way chi_interconnect_top
  // computes them. Needed here only because the io region below must name
  // the HN-I by its NodeID.
  typedef logic [chi_cfg_pkg::CHI_MAX_NODEID_W-1:0] node_ids_t [NUM_NODES-1:0];
  function automatic node_ids_t makeNodeIds();
    node_ids_t ids;
    chi_pkg::chi_hnf_snf_table_t hnfSnfTable;
    chi_pkg::chi_placement_table_t placements;
    foreach (hnfSnfTable[k]) hnfSnfTable[k] = '0;  // = HNF_TO_SNF
    placements = chi_pkg::autoPlacements(FABRIC_CFG, hnfSnfTable);
    for (int unsigned n = 0; n < NUM_NODES; n++)
      ids[n] = chi_pkg::encodeXpNodeId(FABRIC_CFG,
                 chi_pkg::xpIndexOfPlacement(FABRIC_CFG, placements[n]),
                 int'(placements[n].devicePort), n);
    return ids;
  endfunction
  localparam node_ids_t NODE_IDS = makeNodeIds();

  // ---- System Address Map: HN partitioning ---------------------------------
  // Region 0 is checked first: the io window -> DIRECT to the HN-I.
  // Region 1: normal pages + page tables (tlb) -> hashed over the HN-Fs.
  // A limit must cover whole 64-byte lines, so the tlb end is rounded up.
  localparam int unsigned NUM_REGIONS = 2;
  localparam logic [ADDRESSWIDTH-1:0] REGION_BASE [NUM_REGIONS-1:0] = '{
    0: ADDRESSWIDTH'(ioAddressMapStartingAddress),
    1: ADDRESSWIDTH'(normalMemAddressMapStartingAddress)};
  localparam logic [ADDRESSWIDTH-1:0] REGION_LIMIT [NUM_REGIONS-1:0] = '{
    0: ADDRESSWIDTH'(ioAddressMapEndingAddress),
    1: ADDRESSWIDTH'(tlbAddressMapEndingAddress | 64'h3F)};
  localparam logic [chi_cfg_pkg::CHI_NODEID_SLOT_W-1:0] REGION_TARGET [NUM_REGIONS-1:0] = '{
    0: NODE_IDS[OFF_HNI],
    1: '0};                                  // a HASH region ignores its target
  localparam logic [chi_cfg_pkg::CHI_SAM_ATTR_W-1:0] REGION_ATTRIBUTES [NUM_REGIONS-1:0] = '{
    0: chi_cfg_pkg::samAttributes(chi_cfg_pkg::SAM_REGION_DIRECT,
                                  chi_pkg::pasLegalMask(FABRIC_CFG), 1'b1),
    1: chi_cfg_pkg::samAttributes(chi_cfg_pkg::SAM_REGION_HNF_HASH,
                                  chi_pkg::pasLegalMask(FABRIC_CFG), 1'b1)};
endpackage

`endif
