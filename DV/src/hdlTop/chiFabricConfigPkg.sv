`ifndef CHIFABRICCONFIGPKG_INCLUDED
`define CHIFABRICCONFIGPKG_INCLUDED

// Parameters for the RTL fabric (chi_interconnect_top) instantiated in hdlTop,
// derived from chiGlobalsPkg so the DV and the fabric agree.
package chiFabricConfigPkg;
  import chiGlobalsPkg::*;

  // ---- Node types: counted from RN_TYPE / SN_TYPE in chiGlobalsPkg --------
  function automatic int unsigned countRn(requestNodeTypeEnum t);
    int unsigned n;
    n = 0;
    for (int unsigned k = 0; k < NUMOFREQUESTNODE; k++)
      if (RN_TYPE[k] == t) n++;
    return n;
  endfunction
  function automatic int unsigned countSn(subordinateNodeTypeEnum t);
    int unsigned n;
    n = 0;
    for (int unsigned k = 0; k < NUMOFSUBORDINATENODE; k++)
      if (SN_TYPE[k] == t) n++;
    return n;
  endfunction
  // Port index of agent a within its own type: the agents of that type
  // before it. hdlTop wires agent a to that port.
  function automatic int unsigned rnPortIndex(int unsigned a);
    int unsigned n;
    n = 0;
    for (int unsigned k = 0; k < a; k++)
      if (RN_TYPE[k] == RN_TYPE[a]) n++;
    return n;
  endfunction
  function automatic int unsigned snPortIndex(int unsigned a);
    int unsigned n;
    n = 0;
    for (int unsigned k = 0; k < a; k++)
      if (SN_TYPE[k] == SN_TYPE[a]) n++;
    return n;
  endfunction

  // ---- Fabric configuration: the RTL default, with every width and node
  // count taken from chiGlobalsPkg. Change them there, not here.
  function automatic chi_cfg_pkg::chi_cfg_t makeCfg();
    chi_cfg_pkg::chi_cfg_t cfg;
    cfg             = chi_cfg_pkg::CHI_CFG_DEFAULT;
    cfg.nodeIdW     = NODEID_Width;
    cfg.addrW       = ADDRESSWIDTH;
    cfg.dataW       = DW;
    cfg.dataCheckEn = (DataCheck_W != 0);
    cfg.poisonEn    = (Poison_W != 0);
    cfg.numRnf      = countRn(RNF);
    cfg.numRnd      = countRn(RND);
    cfg.numRni      = countRn(RNI);
    cfg.numSnf      = countSn(SNF);
    cfg.numSni      = countSn(SNI);
    cfg.numHnf      = numOfHnf;
    cfg.numHni      = numOfHni;
    cfg.numMn       = numOfMn;
    cfg.hnfSnfMap   = chi_cfg_pkg::HNF_SNF_MAP_TABLE; // with HNF_TO_SNF below
    return cfg;
  endfunction
  localparam chi_cfg_pkg::chi_cfg_t FABRIC_CFG = makeCfg();

  // Interface-array sizes for hdlTop: the fabric keeps a one-element port
  // for a node type configured to 0, so the arrays never have 0 elements.
  localparam int unsigned RNF_PORTS = (FABRIC_CFG.numRnf > 0) ? FABRIC_CFG.numRnf : 1;
  localparam int unsigned RND_PORTS = (FABRIC_CFG.numRnd > 0) ? FABRIC_CFG.numRnd : 1;  // 1 = placeholder when there is no RN-D
  localparam int unsigned RNI_PORTS = (FABRIC_CFG.numRni > 0) ? FABRIC_CFG.numRni : 1;
  localparam int unsigned SNF_PORTS = (FABRIC_CFG.numSnf > 0) ? FABRIC_CFG.numSnf : 1;
  localparam int unsigned SNI_PORTS = (FABRIC_CFG.numSni > 0) ? FABRIC_CFG.numSni : 1;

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
