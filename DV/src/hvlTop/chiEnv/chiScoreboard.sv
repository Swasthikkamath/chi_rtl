`ifndef CHISCOREBOARD_INCLUDED
`define CHISCOREBOARD_INCLUDED

parameter int LCRD_DEPTH     = 8;                    // default buffer size, set from config if needed
parameter int FLITS_PER_LINE = CACHELINEWIDTH / DW;  // DW is the data bus width
parameter bit [NODEID_Width-1:0] HNI_NODE_ID = chiFabricConfigPkg::NODE_IDS[chiFabricConfigPkg::OFF_HNI][NODEID_Width-1:0]; //Extract HNI node ID from SAM config

// Table B13.14: RSP opcodes
typedef enum bit [4:0] {
  rspSnpResp      = 5'h01,
  rspCompAck      = 5'h02,
  rspRetryAck     = 5'h03,
  rspComp         = 5'h04,
  rspCompDbidResp = 5'h05,
  rspDbidResp     = 5'h06,
  rspPcrdGrant    = 5'h07,
  rspReadReceipt  = 5'h08,
  rspSnpRespFwded = 5'h09
} chiRspOpEnum;

// Snoop Resp[2:0] encodings (Tables B4.31 / B4.33)
parameter bit [2:0] SNPRESP_I     = 3'b000;
parameter bit [2:0] SNPRESP_SC    = 3'b001;
parameter bit [2:0] SNPRESP_U     = 3'b010;  // UC / UD / UDP share one encoding
parameter bit [2:0] SNPRESP_SD    = 3'b011;
parameter bit [2:0] SNPRESP_I_PD  = 3'b100;
parameter bit [2:0] SNPRESP_SC_PD = 3'b101;
parameter bit [2:0] SNPRESP_UC_PD = 3'b110;

// Table B13.16: DAT opcodes
typedef enum bit [3:0] {
  datSnpRespData      = 4'h1,
  datCopyBackWrData   = 4'h2,
  datNcbWrData        = 4'h3,
  datCompData         = 4'h4,
  datSnpRespDataPtl   = 4'h5,
  datSnpRespDataFwded = 4'h6,
  datDataSepResp      = 4'hB
} chiDatOpEnum;

// Snoop opcodes come from chiGlobalsPkg
typedef struct {
  bit [NODEID_Width-1:0] srcID;         // snoop SrcID, the response TgtID must match
  bit [ADDR_Width-7:0]   addrIdx;       // 64B line index = Addr[ADDR_Width-1:6]
  snpOpcodeEnum snpOp;
  bit retToSrc;
  bit doNotGoToSD;
  chiStateEnum stateBefore;   // modeled state when the snoop arrived
  int dataFlits;     // data beats of the response seen so far
  bit [2:0] dataResp;      // Resp of the first data beat
} activeSnpS;

typedef struct {
  bit [ADDR_Width-7:0] addrIdx;          // 64B aligned cache-line index
  bit expAck;           // ExpCompAck from the REQ
  int dataFlits;        // data beats received or sent
  chiStateEnum grantedState;
  bit Excl;
  int lpid;             // matches exclAddr[rnId][lpid]
  bit writeOrRead;      // 0 = read/load, 1 = write/store
  reqOpcodeEnum reqOp;
  bit gotComp;          // Comp or CompDBIDResp seen
  bit gotDbid;          // DBIDResp or CompDBIDResp seen
  bit gotReadReceipt;
  bit sepRespSeen;      // RespSepData seen
  bit ackSent;          // CompAck sent by the RN
  bit dbidValid;
  bit [11:0] dbid;             // HN-assigned DBID for write data or CompAck
  bit retryPending;     // RetryAck seen
  bit [3:0]  pcrdType;         // protocol credit type from RetryAck
} activeTxnS;

typedef struct {
  chiStateEnum cacheModel[bit [ADDR_Width-7:0]];
  bit          lineIsBusy[bit [ADDR_Width-7:0]];
  activeTxnS   activeTxns[int];                   // indexed by reqTxnID
  activeSnpS   activeSnps[int];                   // indexed by snpTxnID
  int          dbidToTxn[int];                    // HN DBID -> RN reqTxnID, used by CompAck
  int          pcrdGrants[int];
  int          txReqCredits;
  int          txRspCredits;
  int          txDatCredits;
  int          rxSnpCredits;
  int          rxRspCredits;
  int          rxDatCredits;
} rnState;

typedef struct {
  int rxReqCredits;   // interconnect sends REQ to the SN
  int txRspCredits;   // SN sends RSP
  int txDatCredits;   // SN sends DAT (read data)
} snState;

class chiScoreboard extends uvm_scoreboard;
  `uvm_component_utils(chiScoreboard)

  chiEnvConfig chiEnvConfigHandle;

  uvm_tlm_analysis_fifo#(chiRequestNodeTx) chiRnReqFifo[NUMOFREQUESTNODE];
  uvm_tlm_analysis_fifo#(chiRequestNodeTx) chiRnRspFifo[NUMOFREQUESTNODE];
  uvm_tlm_analysis_fifo#(chiRequestNodeTx) chiRnDatFifo[NUMOFREQUESTNODE];
  uvm_tlm_analysis_fifo#(chiRequestNodeTx) chiRnSnpFifo[NUMOFREQUESTNODE];
  uvm_tlm_analysis_fifo#(chiSubordinateNodeTx) chiSnReqFifo[NUMOFSUBORDINATENODE];
  uvm_tlm_analysis_fifo#(chiSubordinateNodeTx) chiSnRspFifo[NUMOFSUBORDINATENODE];
  uvm_tlm_analysis_fifo#(chiSubordinateNodeTx) chiSnDatFifo[NUMOFSUBORDINATENODE];

  rnState rnS[NUMOFREQUESTNODE];
  snState snS[NUMOFSUBORDINATENODE];
  longint exclAddr[NUMOFREQUESTNODE][int];      // [rnId][lpid]
  bit     exclSnoopable[NUMOFREQUESTNODE][int];

  function new(string name = "chiScoreboard", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(chiEnvConfig)::get(this, "", "chiEnvConfigHandle", chiEnvConfigHandle))
      `uvm_fatal("SCB_CFG", "Failed to get chiEnvConfig from config_db!")
    for (int i = 0; i < NUMOFREQUESTNODE; i++) begin
      chiRnReqFifo[i] = new($sformatf("chiRnReqFifo[%0d]", i), this);
      chiRnRspFifo[i] = new($sformatf("chiRnRspFifo[%0d]", i), this);
      chiRnDatFifo[i] = new($sformatf("chiRnDatFifo[%0d]", i), this);
      chiRnSnpFifo[i] = new($sformatf("chiRnSnpFifo[%0d]", i), this);
    end
    for (int i = 0; i < NUMOFSUBORDINATENODE; i++) begin
      chiSnReqFifo[i] = new($sformatf("chiSnReqFifo[%0d]", i), this);
      chiSnRspFifo[i] = new($sformatf("chiSnRspFifo[%0d]", i), this);
      chiSnDatFifo[i] = new($sformatf("chiSnDatFifo[%0d]", i), this);
    end
    initializeLinkCredits();
  endfunction

  function void initializeLinkCredits();
    for (int i = 0; i < NUMOFREQUESTNODE; i++) begin
      rnS[i].txReqCredits = 0;
      rnS[i].txRspCredits = 0;
      rnS[i].txDatCredits = 0;
      rnS[i].rxSnpCredits = 0;
      rnS[i].rxRspCredits = 0;
      rnS[i].rxDatCredits = 0;
    end
    for (int i = 0; i < NUMOFSUBORDINATENODE; i++) begin
      snS[i].rxReqCredits = 0;
      snS[i].txRspCredits = 0;
      snS[i].txDatCredits = 0;
    end
  endfunction

  task run_phase(uvm_phase phase);
    for (int i = 0; i < NUMOFREQUESTNODE; i++) begin
      automatic int rnId = i;  // each forked branch needs its own copy of the index
      fork
        // RN REQ channel
        forever begin
          chiRequestNodeTx tx;
          chiRnReqFifo[rnId].get(tx);
          updateReqCredits(1'b1, rnId, tx.TXREQFLITV, $countones(tx.TXREQLCRDV));
          if (tx.TXREQFLITV) begin
            checkRoutingAndSecurity(rnId, tx);
            processReqFlit(rnId, tx);
          end
        end
        // RN RSP channel (TX and RX)
        forever begin
          chiRequestNodeTx tx;
          chiRnRspFifo[rnId].get(tx);
          updateRspCredits(1'b1, rnId, tx.TXRSPFLITV, tx.TXRSPLCRDV);
          updateRxRspCredits(rnId, tx.RXRSPFLITV, tx.RXRSPLCRDV);
          if (tx.RXRSPFLITV) begin
            processRspFlit(rnId, tx);
          end
          if (tx.TXRSPFLITV) begin
            if (tx.rspOpcode == rspSnpResp) begin
              processSnpRspFlit(rnId, tx);
            end
            else begin
              processRspFlit(rnId, tx);
            end
          end
        end

        // RN DAT channel (TX and RX)
        forever begin
          chiRequestNodeTx tx;
          chiRnDatFifo[rnId].get(tx);
          updateDatCredits(1'b1, rnId, tx.TXDATFLITV, tx.TXDATLCRDV);
          updateRxDatCredits(rnId, tx.RXDATFLITV, tx.RXDATLCRDV);
          if (tx.RXDATFLITV) begin
            processDatFlit(rnId, tx);
          end
          if (tx.TXDATFLITV) begin
            chiDatOpEnum datOp;
            if ($cast(datOp, tx.dataOpcode) && (datOp == datSnpRespData || datOp == datSnpRespDataPtl)) begin
              processSnpDatFlit(rnId, tx, datOp);
            end
            else begin
              processDatFlit(rnId, tx);
            end
          end
        end

        // RN SNP channel (only RN-F has one, RN[4] is RN-I)
        if (RN_TYPE[rnId] == RNF) begin
          forever begin
            chiRequestNodeTx tx;
            chiRnSnpFifo[rnId].get(tx);
            updateSnpCredits(rnId, tx.RXSNPFLITV, $countones(tx.RXSNPLCRDV));
            if (tx.RXSNPFLITV) begin
              processSnpFlit(rnId, tx);
            end
          end
        end
      join_none
    end
/*
    for (int i = 0; i < NUMOFSUBORDINATENODE; i++) begin
      automatic int snId = i;
      fork
        // SN RX REQ channel (HN to SN)
        forever begin
          chiSubordinateNodeTx tx;
          chiSnReqFifo[snId].get(tx);
          updateReqCredits(1'b0, snId, tx.RXREQFLITV, tx.RXREQLCRDV);
        end

        // SN TX RSP channel
        forever begin
          chiSubordinateNodeTx tx;
          chiSnRspFifo[snId].get(tx);
          updateRspCredits(1'b0, snId, tx.TXRSPFLITV, tx.TXRSPLCRDV);
        end

        // SN TX DAT channel
        forever begin
          chiSubordinateNodeTx tx;
          chiSnDatFifo[snId].get(tx);
          updateDatCredits(1'b0, snId, tx.TXDATFLITV, tx.TXDATLCRDV);
        end
      join_none
    end*/
  endtask

  extern virtual function void check_phase(uvm_phase phase);

  // exclusive monitor
  extern virtual function bit  isExclLoadSnoopOp(reqOpcodeEnum op);
  extern virtual function bit  isExclStoreSnoopOp(reqOpcodeEnum op);
  extern virtual function bit  isExclLoadNoSnpOp(reqOpcodeEnum op);
  extern virtual function bit  isExclStoreNoSnpOp(reqOpcodeEnum op);
  extern virtual function bit  isExclLoadOp(reqOpcodeEnum op);
  extern virtual function bit  isExclStoreOp(reqOpcodeEnum op);
  extern virtual function void checkExclusive(int rnId, chiRequestNodeTx tx);

  // request checks
  extern virtual function void checkProtocolHazard(int rnId, chiRequestNodeTx tx);
  extern virtual function void checkRoutingAndSecurity(int rnId, chiRequestNodeTx tx);
  extern virtual function bit  getTlbConfig(input bit [ADDR_Width-1:0] addr, output tlbConfigStruct tlbCfg, output bit isTlbWalk);

  // snoops
  extern virtual function void processSnpFlit(int rnId, chiRequestNodeTx tx);
  extern virtual function void processSnpRspFlit(int rnId, chiRequestNodeTx tx);
  extern virtual function void processSnpDatFlit(int rnId, chiRequestNodeTx tx, chiDatOpEnum datOp);
  extern virtual function bit  isSnpRespLegal(activeSnpS snp, bit isData, bit isPtl, bit [2:0] resp);
  extern virtual function void completeSnoop(int rnId, int txnId, bit [2:0] resp);

  // transactions and cache state
  extern virtual function void processReqFlit(int rnId, chiRequestNodeTx tx);
  extern virtual function void processDatFlit(int rnId, chiRequestNodeTx tx);
  extern virtual function void processRspFlit(int rnId, chiRequestNodeTx tx);
  extern virtual function void checkCoherency(bit [ADDR_Width-7:0] addrIdx);
  extern virtual function chiStateEnum getCacheState(int rnId, bit [ADDR_Width-7:0] addrIdx);

  // credits
  extern virtual function int applyCredit(input int cnt, string nodeType, int id, channelNameEnum ch, logic flitv, int numLcrd);
  extern virtual function void updateReqCredits(bit isRN, int id, logic flitv, int numLcrd);
  extern virtual function void updateRspCredits(bit isRN, int id, logic flitv, int numLcrd);
  extern virtual function void updateDatCredits(bit isRN, int id, logic flitv, int numLcrd);
  extern virtual function void updateRxRspCredits(int id, logic flitv, int numLcrd);
  extern virtual function void updateRxDatCredits(int id, logic flitv, int numLcrd);
  extern virtual function void updateSnpCredits(int id, logic flitv, int numLcrd);
endclass

function int chiScoreboard::applyCredit(int cnt,string nodeType,int id,channelNameEnum ch, logic flitv,int numLcrd);
  bit underflow = 1'b0;
  // a credit arriving this cycle cannot be spent in the same cycle
  if (flitv === 1'b1 && cnt == 0) begin
    `uvm_error("SCB_CRD", $sformatf("%s[%0d] %s flit sent without an L-credit", nodeType, id, ch.name()))
    underflow = 1'b1;
  end
  // check before decrementing so a same-cycle flit cannot mask an extra credit
  if (numLcrd > 0 && (cnt + numLcrd) > LCRD_DEPTH) begin
    `uvm_error("SCB_CRD", $sformatf("%s[%0d] %s credits (%0d) exceeded max %0d", nodeType, id, ch.name(), cnt + numLcrd, LCRD_DEPTH))
  end
  // every valid flit costs one credit, including *LCrdReturn flits
  if (flitv === 1'b1 && !underflow) begin
    cnt--;
  end
  if (numLcrd > 0) begin
    cnt += numLcrd;
    if (cnt > LCRD_DEPTH) begin
      cnt = LCRD_DEPTH;  // clamp so one overflow does not cascade
    end
  end
  return cnt;
endfunction

function void chiScoreboard::updateReqCredits(bit isRN, int id, logic flitv, int numLcrd);
  if (isRN) begin
    rnS[id].txReqCredits = applyCredit(rnS[id].txReqCredits, "RN", id, txReq, flitv, numLcrd);
  end
  else begin
    snS[id].rxReqCredits = applyCredit(snS[id].rxReqCredits, "SN", id, txReq, flitv, numLcrd);  // channelNameEnum has no rxReq literal
  end
endfunction

function void chiScoreboard::updateRspCredits(bit isRN, int id, logic flitv, int numLcrd);
  if (isRN) begin
    rnS[id].txRspCredits = applyCredit(rnS[id].txRspCredits, "RN", id, txResp, flitv, numLcrd);
  end
  else begin
    snS[id].txRspCredits = applyCredit(snS[id].txRspCredits, "SN", id, txResp, flitv, numLcrd);
  end
endfunction

function void chiScoreboard::updateDatCredits(bit isRN, int id, logic flitv, int numLcrd);
  if (isRN) begin
    rnS[id].txDatCredits = applyCredit(rnS[id].txDatCredits, "RN", id, txData, flitv, numLcrd);
  end
  else begin
    snS[id].txDatCredits = applyCredit(snS[id].txDatCredits, "SN", id, txData, flitv, numLcrd);
  end
endfunction

function void chiScoreboard::updateRxRspCredits(int id, logic flitv, int numLcrd);
  rnS[id].rxRspCredits = applyCredit(rnS[id].rxRspCredits, "RN", id, rxResp, flitv, numLcrd);
endfunction

function void chiScoreboard::updateRxDatCredits(int id, logic flitv, int numLcrd);
  rnS[id].rxDatCredits = applyCredit(rnS[id].rxDatCredits, "RN", id, rxData, flitv, numLcrd);
endfunction

function void chiScoreboard::updateSnpCredits(int id, logic flitv, int numLcrd);
  rnS[id].rxSnpCredits = applyCredit(rnS[id].rxSnpCredits, "RN", id, rxSnp, flitv, numLcrd);  // only RN-F nodes have RXSNP
endfunction


function void chiScoreboard::checkRoutingAndSecurity(int rnId, chiRequestNodeTx tx);
  bit              isIoAddress;
  bit              isTlbWalk;      // PA is a level 0-2 page-table fetch
  bit              foundLeafPage;  // PA matched a level 3 translated page
  tlbConfigStruct  tlbCfg;
  bit [7:0]        mairAttr;
  // credit-return and DVM flits carry no memory PA
  if (tx.reqOpcode == reqLcrdReturn || tx.reqOpcode == pcrdReturn || tx.reqOpcode == dvmOp) begin
    return;
  end
  foundLeafPage = getTlbConfig(tx.reqAddr, tlbCfg, isTlbWalk);
  if (isTlbWalk) begin // page-table walk fetches live in main memory and must go to HN-F
    if (tx.reqTgtID == HNI_NODE_ID) begin
      `uvm_error("SCB_ROUTE_ERR", $sformatf("RN[%0d] TLB walk addr 0x%0h routed to HN-I (ID %0d), expected HN-F",rnId, tx.reqAddr, tx.reqTgtID))
    end
    return;
  end

  if (foundLeafPage) begin
    if (!tlbCfg.VALID) begin
      `uvm_error("SCB_TLB_INV", $sformatf("RN[%0d] Access to invalid TLB page (VALID=0) at Addr 0x%0h",rnId, tx.reqAddr))
    end

    mairAttr = MAIR[(tlbCfg.ATTRINDX * 8) +: 8];
    if (mairAttr[7:4] == 4'b0000) begin  // upper nibble 0 means Device memory
      if (tx.MemAttr != 4'b0000) begin
        `uvm_error("SCB_MAIR", $sformatf("RN[%0d] MMU Bug: TLB maps Addr 0x%0h as Device (MAIR=0x%0h), but RN sent MemAttr=0b%04b",rnId, tx.reqAddr, mairAttr, tx.MemAttr))
      end
    end

    if (tlbCfg.NS == 1'b0 && tx.reqPAS == 3'b000) begin
      `uvm_error("SCB_PAS", $sformatf("RN[%0d] TrustZone Violation: Non-Secure request (PAS=0b000) accessing Secure TLB page (NS=0) at Addr 0x%0h",rnId, tx.reqAddr))
    end
  end
  else begin
    `uvm_warning("SCB_TLB_MISS", $sformatf("RN[%0d] Physical addr 0x%0h not found in any walker level (Levels 0 to %0d)",rnId, tx.reqAddr, level - 1))
  end

  // IO addresses and Device requests must target HN-I, everything else HN-F
  isIoAddress = (longint'(tx.reqAddr) >= ioAddressMapStartingAddress) &&(longint'(tx.reqAddr) <= ioAddressMapEndingAddress);
  if (isIoAddress || tx.MemAttr == 4'b0000) begin
    if (tx.reqTgtID != HNI_NODE_ID) begin
      `uvm_error("SCB_ROUTE_ERR", $sformatf("RN[%0d] Device/IO addr 0x%0h (MemAttr=0b%04b) went to TgtID %0d, must go to HN-I",rnId, tx.reqAddr, tx.MemAttr, tx.reqTgtID))
    end
  end
  else begin
    if (tx.reqTgtID == HNI_NODE_ID) begin
      `uvm_error("SCB_ROUTE_ERR", $sformatf("RN[%0d] Normal addr 0x%0h (MemAttr=0b%04b) went to HN-I (ID %0d), expected HN-F",rnId, tx.reqAddr, tx.MemAttr, tx.reqTgtID))
    end
  end
endfunction

function bit chiScoreboard::getTlbConfig(input bit [ADDR_Width-1:0] addr, output tlbConfigStruct tlbCfg, output bit isTlbWalk);
  chiSubordinateNodeAgentConfig sub;
  longint pageSizeBytes;
  longint pageBaseAddr;
  longint vaKey;
  tlbCfg    = '0;
  isTlbWalk = 1'b0;
  pageSizeBytes = longint'(pageSize) * 1024;
  pageBaseAddr  = longint'(addr) & ~(pageSizeBytes - 1);

  foreach (chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[s]) begin
    sub = chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[s];
    if (sub.mainMemory != 1) begin
      continue;
    end
    for (int p = 0; p < numOfProcess; p++) begin    // level 0 root page-table base addresses
      if (pageBaseAddr == sub.programBasedBaseAddress[p]) begin
        isTlbWalk = 1'b1;
        return 1'b0;
      end
    end

    foreach (sub.addressRangeTlbInfoStructHandle[t]) begin
      for (int p = 0; p < numOfProcess; p++) begin
        if (sub.addressRangeTlbInfoStructHandle[t].walkerLevelAddress[p].first(vaKey)) begin
          do begin
            // final level 3 leaf page
            if (pageBaseAddr == sub.addressRangeTlbInfoStructHandle[t].walkerLevelAddress[p][vaKey][level - 1]) begin
              tlbCfg = sub.addressRangeTlbInfoStructHandle[t].tlbConfigStructHandle;
              return 1'b1;
            end
            for (int l = 0; l < (level - 1); l++) begin // intermediate level 0 -> (level-2) page-table pages
              if (pageBaseAddr == sub.addressRangeTlbInfoStructHandle[t].walkerLevelAddress[p][vaKey][l]) begin
                isTlbWalk = 1'b1;
                return 1'b0;
              end
            end
          end while (sub.addressRangeTlbInfoStructHandle[t].walkerLevelAddress[p].next(vaKey));
        end
      end
    end
  end
  return 1'b0;
endfunction

function void chiScoreboard::checkProtocolHazard(int rnId, chiRequestNodeTx tx);
  bit [ADDR_Width-7:0] addrIdx = tx.reqAddr[ADDR_Width-1:6];
  if (RN_TYPE[rnId] != RNF) begin // only RN-F nodes hold coherent line locks (RN[4] is RN-I)
    return;
  end
  if (tx.reqOpcode == reqLcrdReturn || tx.reqOpcode == pcrdReturn || tx.reqOpcode == dvmOp) begin // no cache-line address on these, avoid locking line 0 forever
    return;
  end

  if (rnS[rnId].lineIsBusy.exists(addrIdx) && rnS[rnId].lineIsBusy[addrIdx]) begin
    `uvm_error("SCB_HAZARD", $sformatf("RN[%0d] multiple outstanding requests to line 0x%0h (addr 0x%0h)",rnId, addrIdx, tx.reqAddr))
  end
  rnS[rnId].lineIsBusy[addrIdx] = 1'b1;
endfunction

// CHI B6.3 exclusive opcode lists
function bit chiScoreboard::isExclLoadSnoopOp(reqOpcodeEnum op);
  case (op)
    readClean, readNotSharedDirty, readShared, readPreferUnique: return 1'b1;
    default: return 1'b0;
  endcase
endfunction

function bit chiScoreboard::isExclStoreSnoopOp(reqOpcodeEnum op);
  case (op)
    cleanUnique, makeReadUnique: return 1'b1;
    default: return 1'b0;
  endcase
endfunction

function bit chiScoreboard::isExclLoadNoSnpOp(reqOpcodeEnum op);
  return (op == readNoSnp);
endfunction

function bit chiScoreboard::isExclStoreNoSnpOp(reqOpcodeEnum op);
  case (op)
    writeNoSnpPtl, writeNoSnpFull: return 1'b1;
    default: return 1'b0;
  endcase
endfunction

function bit chiScoreboard::isExclLoadOp(reqOpcodeEnum op);
  return isExclLoadSnoopOp(op) || isExclLoadNoSnpOp(op);
endfunction

function bit chiScoreboard::isExclStoreOp(reqOpcodeEnum op);
  return isExclStoreSnoopOp(op) || isExclStoreNoSnpOp(op);
endfunction

function void chiScoreboard::checkExclusive(int rnId, chiRequestNodeTx tx);
  int           lpid = tx.reqLPID;
  reqOpcodeEnum op;

  if (!tx.Excl) begin
    return;
  end

  if (!$cast(op, tx.reqOpcode)) begin
    `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Excl is set on unknown opcode 0x%0h",rnId, lpid, tx.reqOpcode))
    return;
  end

  if (isExclLoadOp(op)) begin
    exclAddr[rnId][lpid]      = longint'(tx.reqAddr);
    exclSnoopable[rnId][lpid] = isExclLoadSnoopOp(op);
  end
  else if (isExclStoreOp(op)) begin
    if (!exclAddr[rnId].exists(lpid)) begin
      `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: exclusive store (%s) at 0x%0h with no earlier exclusive load",rnId, lpid, op.name(), tx.reqAddr))
    end
    else begin
      if (exclSnoopable[rnId][lpid] != isExclStoreSnoopOp(op)) begin
        `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: exclusive store %s does not match snoopable type of earlier exclusive load",rnId, lpid, op.name()))
      end

      if (exclSnoopable[rnId][lpid]) begin
        // snoopable: match on the 64B line
        if ((exclAddr[rnId][lpid] & ~64'h3F) != (longint'(tx.reqAddr) & ~64'h3F)) begin
          `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: snoopable exclusive store line 0x%0h differs from load line 0x%0h",rnId, lpid, tx.reqAddr, exclAddr[rnId][lpid]))
        end
      end
      else begin
        // non-snoopable: match on the exact address
        if (exclAddr[rnId][lpid] != longint'(tx.reqAddr)) begin
          `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: non-snoopable exclusive store addr 0x%0h differs from load addr 0x%0h",rnId, lpid, tx.reqAddr, exclAddr[rnId][lpid]))
        end
      end

      exclAddr[rnId].delete(lpid);
      exclSnoopable[rnId].delete(lpid);
    end
  end
  else begin
    `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Excl is set on opcode %s, which cannot be exclusive",rnId, lpid, op.name()))
  end
endfunction

function void chiScoreboard::processReqFlit(int rnId, chiRequestNodeTx tx);
  bit [ADDR_Width-7:0] addrIdx;
  reqOpcodeEnum reqOp;
  activeTxnS newTxn;  // declared here so every field starts at 0

  if (tx.reqOpcode == reqLcrdReturn || tx.reqOpcode == pcrdReturn) begin
    return;
  end
  if (!$cast(reqOp, tx.reqOpcode)) begin
    `uvm_info("SCB_REQ", $sformatf("RN[%0d] Unknown REQ opcode 0x%0h, skipping", rnId, tx.reqOpcode), UVM_MEDIUM)
    return;
  end
  if (!(reqOp inside {readShared, writeNoSnpFull})) begin // add new opcodes here as they get modelled
    `uvm_info("SCB_REQ", $sformatf("RN[%0d] REQ opcode %s not modelled yet, skipping", rnId, reqOp.name()), UVM_MEDIUM)
    return;
  end

  checkExclusive(rnId, tx);
  addrIdx = tx.reqAddr[ADDR_Width-1:6];

  if (rnS[rnId].activeTxns.exists(tx.reqTxnID)) begin
    `uvm_error("SCB_TXNID", $sformatf("RN[%0d] reused active TxnID 0x%0h", rnId, tx.reqTxnID))
    return;
  end

  checkProtocolHazard(rnId, tx);

  newTxn.addrIdx      = addrIdx;
  newTxn.reqOp        = reqOp;
  newTxn.expAck       = tx.ExpCompAck;
  newTxn.grantedState = chiStateI;
  newTxn.Excl         = tx.Excl;
  newTxn.lpid         = tx.reqLPID;
  rnS[rnId].activeTxns[tx.reqTxnID] = newTxn;

  case (reqOp)
    readShared: begin
      if (tx.reqSize != 3'b110) begin  // ReadShared must request a full 64B line
        `uvm_error("SCB_SPEC", $sformatf("RN[%0d] ReadShared (TxnID 0x%0h) has illegal Size 0b%03b. Must be 64B (3'b110)",rnId, tx.reqTxnID, tx.reqSize))
      end
      if (tx.MemAttr[3:2] == 2'b00) begin  // must be cacheable and snoopable
        `uvm_error("SCB_SPEC", $sformatf("RN[%0d] ReadShared requires Snoopable MemAttr, got 0b%04b", rnId, tx.MemAttr))
      end
      rnS[rnId].activeTxns[tx.reqTxnID].writeOrRead = 1'b0;
      `uvm_info("SCB_REQ", $sformatf("RN[%0d] started ReadShared for TxnID 0x%0h (Excl=%0b)",rnId, tx.reqTxnID, tx.Excl), UVM_HIGH)
    end

    writeNoSnpFull: begin
      rnS[rnId].activeTxns[tx.reqTxnID].writeOrRead = 1'b1;
      `uvm_info("SCB_REQ", $sformatf("RN[%0d] started WriteNoSnpFull for TxnID 0x%0h", rnId, tx.reqTxnID), UVM_HIGH)
    end

    default: begin
    end
  endcase
endfunction

function void chiScoreboard::processDatFlit(int rnId, chiRequestNodeTx tx);
  bit [ADDR_Width-7:0] addrIdx;
  bit [4:0] lpid;
  chiDatOpEnum datOp;

  // DataLCrdReturn
  if (tx.dataOpcode == 4'h0) begin
    return;
  end

  if (!$cast(datOp, tx.dataOpcode)) begin
    `uvm_info("SCB_DAT", $sformatf("RN[%0d] Unmapped DAT opcode 0x%0h, skipping", rnId, tx.dataOpcode), UVM_MEDIUM)
    return;
  end
  case (datOp)
    // read data beat, HN to RN
    datCompData: begin
      if (!rnS[rnId].activeTxns.exists(tx.dataTxnID)) begin
        `uvm_error("SCB_DAT", $sformatf("RN[%0d] CompData received for unknown TxnID 0x%0h", rnId, tx.dataTxnID))
        return;
      end

      if (rnS[rnId].activeTxns[tx.dataTxnID].writeOrRead) begin
        `uvm_error("SCB_PROTOCOL", $sformatf("RN[%0d] TxnID 0x%0h: Received CompData, but original request was a WRITE", rnId, tx.dataTxnID))
        return;
      end
      addrIdx = rnS[rnId].activeTxns[tx.dataTxnID].addrIdx;
      lpid    = rnS[rnId].activeTxns[tx.dataTxnID].lpid;
      // first beat: exclusive result, DBID and granted state
      if (rnS[rnId].activeTxns[tx.dataTxnID].dataFlits == 0) begin
        if (rnS[rnId].activeTxns[tx.dataTxnID].expAck) begin
          rnS[rnId].dbidToTxn[tx.dataDBID] = tx.dataTxnID;
        end
        if (rnS[rnId].activeTxns[tx.dataTxnID].Excl) begin
          if (tx.dataRespErr == 2'b01) begin  // ExOK: exclusive load granted
            `uvm_info("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Exclusive Load GRANTED", rnId, lpid), UVM_HIGH)
          end
          else if (tx.dataRespErr == 2'b00) begin  // OK: exclusive load rejected
            `uvm_info("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Exclusive Load REJECTED by HN-F", rnId, lpid), UVM_HIGH)
            if (exclAddr[rnId].exists(lpid)) begin
              exclAddr[rnId].delete(lpid);
              exclSnoopable[rnId].delete(lpid);
            end
          end
        end
        case (tx.dataResp)
          3'b000: rnS[rnId].activeTxns[tx.dataTxnID].grantedState = chiStateI;
          3'b001: rnS[rnId].activeTxns[tx.dataTxnID].grantedState = chiStateSC;
          3'b010: rnS[rnId].activeTxns[tx.dataTxnID].grantedState = chiStateUC;
          3'b110: rnS[rnId].activeTxns[tx.dataTxnID].grantedState = chiStateUD;  // pass dirty
          3'b111: rnS[rnId].activeTxns[tx.dataTxnID].grantedState = chiStateSD;  // pass dirty
          default: begin
            `uvm_error("SCB_STATE", $sformatf("RN[%0d] Reserved CompData Resp 0b%03b", rnId, tx.dataResp))
          end
        endcase
      end

      rnS[rnId].activeTxns[tx.dataTxnID].dataFlits++;
      if (rnS[rnId].activeTxns[tx.dataTxnID].dataFlits == FLITS_PER_LINE) begin // whole line received: retire now if no CompAck is expected
        if (!rnS[rnId].activeTxns[tx.dataTxnID].expAck) begin
          if (RN_TYPE[rnId] == RNF) begin
            rnS[rnId].cacheModel[addrIdx] = rnS[rnId].activeTxns[tx.dataTxnID].grantedState;
            checkCoherency(addrIdx);
            rnS[rnId].lineIsBusy[addrIdx] = 1'b0;
          end
          rnS[rnId].activeTxns.delete(tx.dataTxnID);
          `uvm_info("SCB_DAT", $sformatf("RN[%0d] finished TxnID 0x%0h, updated line 0x%0h to %s",rnId, tx.dataTxnID, addrIdx, getCacheState(rnId, addrIdx).name()), UVM_MEDIUM)
        end
      end
    end
    // write data beat, RN to HN (TxnID carries the HN DBID)
    datNcbWrData: begin
      `uvm_info("SCB_DAT", $sformatf("RN[%0d] sent NonCopyBackWrData (DBID 0x%0h)", rnId, tx.dataTxnID), UVM_HIGH)
    end
    default: begin
      `uvm_info("SCB_DAT", $sformatf("RN[%0d] DAT opcode %s not modelled yet, skipping", rnId, datOp.name()), UVM_MEDIUM)
    end
  endcase
endfunction

function void chiScoreboard::processRspFlit(int rnId, chiRequestNodeTx tx);
  chiRspOpEnum rspOp;
  activeTxnS   t;
  chiStateEnum st;
  int          id;
  bit          isRx;  // 1 = HN to RN (RXRSP), 0 = RN to HN (TXRSP)
  isRx = tx.RXRSPFLITV;
  // RespLCrdReturn
  if (tx.rspOpcode == 5'h00) begin
    return;
  end

  if (!$cast(rspOp, tx.rspOpcode)) begin
    `uvm_info("SCB_RSP", $sformatf("RN[%0d] Unmapped RSP opcode 0x%0h, skipping", rnId, tx.rspOpcode), UVM_MEDIUM)
    return;
  end

  if (isRx && tx.rspRespErr[1]) begin  // DERR or NDERR
    `uvm_warning("SCB_RSP", $sformatf("RN[%0d] %s received with RespErr=0b%02b", rnId, rspOp.name(), tx.rspRespErr))
  end

  if (isRx) begin
    case (rspOp)
      // write completion
      rspComp, rspCompDbidResp: begin
        id = tx.rspTxnID;

        if (!rnS[rnId].activeTxns.exists(id)) begin
          `uvm_error("SCB_RSP", $sformatf("RN[%0d] %s for unknown TxnID 0x%0h", rnId, rspOp.name(), id))
          return;
        end
        t = rnS[rnId].activeTxns[id];
        // reads complete with CompData on DAT, not Comp on RSP
        if (!t.writeOrRead) begin
          `uvm_error("SCB_RSP", $sformatf("RN[%0d] TxnID 0x%0h: %s received for read (%s)",rnId, id, rspOp.name(), t.reqOp.name()))
        end
        if (t.Excl) begin
          if (tx.rspRespErr == 2'b01) begin  // ExOK: exclusive store succeeded
            `uvm_info("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Store Exclusive SUCCESSFUL", rnId, t.lpid), UVM_HIGH)
            if (isExclStoreSnoopOp(t.reqOp) && RN_TYPE[rnId] == RNF) begin
              case (tx.rspResp)
                3'b000: st = chiStateI;
                3'b001: st = chiStateSC;
                3'b010: st = chiStateUC;
                3'b110: st = chiStateUD;
                3'b111: st = chiStateSD;
                default: begin
                  st = chiStateI;
                  `uvm_error("SCB_STATE", $sformatf("RN[%0d] Reserved RSP Resp 0b%03b", rnId, tx.rspResp))
                end
              endcase
              rnS[rnId].cacheModel[t.addrIdx] = st;
              if (st == chiStateUC || st == chiStateUD) begin
                checkCoherency(t.addrIdx);
              end
            end
          end
          else if (tx.rspRespErr == 2'b00) begin  // OK: exclusive store failed
            `uvm_info("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Store Exclusive FAILED (Lock Lost)", rnId, t.lpid), UVM_HIGH)
          end
        end
        // ExpCompAck == 0 is the normal case for WriteNoSnpFull
        if (!t.expAck) begin
          if (RN_TYPE[rnId] == RNF) begin
            rnS[rnId].lineIsBusy[t.addrIdx] = 1'b0;
          end
          rnS[rnId].activeTxns.delete(id);
        end
        else begin
          rnS[rnId].dbidToTxn[tx.rspDBID] = id;
        end
      end
      rspRetryAck: begin// release the line lock so the RN retry does not trigger a false hazard
        id = tx.rspTxnID;
        if (!rnS[rnId].activeTxns.exists(id)) begin
          `uvm_error("SCB_RSP", $sformatf("RN[%0d] RetryAck for unknown TxnID 0x%0h", rnId, id))
          return;
        end
        t = rnS[rnId].activeTxns[id];
        if (RN_TYPE[rnId] == RNF) begin
          rnS[rnId].lineIsBusy[t.addrIdx] = 1'b0;
        end
        rnS[rnId].activeTxns.delete(id);  // PCrdGrant tracking still to be added
        `uvm_info("SCB_RSP", $sformatf("RN[%0d] RetryAck received for TxnID 0x%0h, cleared active entry", rnId, id), UVM_MEDIUM)
      end
      rspDbidResp, rspReadReceipt, rspPcrdGrant: begin
        `uvm_info("SCB_RSP", $sformatf("RN[%0d] RX %s not modelled yet, skipping", rnId, rspOp.name()), UVM_MEDIUM)
      end
      default: begin
        `uvm_error("SCB_RSP", $sformatf("RN[%0d] %s is not a legal RXRSP flit for RN", rnId, rspOp.name()))
      end
    endcase
  end
  else begin
    case (rspOp)
      rspCompAck: begin
        // the CompAck TxnID carries the DBID, so look up the original request
        if (!rnS[rnId].dbidToTxn.exists(tx.rspTxnID)) begin
          `uvm_warning("SCB_RSP", $sformatf("RN[%0d] CompAck DBID 0x%0h matches no saved DBID", rnId, tx.rspTxnID))
          return;
        end
        id = rnS[rnId].dbidToTxn[tx.rspTxnID];
        if (!rnS[rnId].activeTxns.exists(id)) begin
          rnS[rnId].dbidToTxn.delete(tx.rspTxnID);
          return;
        end
        t = rnS[rnId].activeTxns[id];
        if (!t.expAck) begin
          `uvm_error("SCB_RSP", $sformatf("RN[%0d] TxnID 0x%0h: CompAck sent but ExpCompAck was 0", rnId, id))
        end

        // for reads, every CompData beat must arrive before CompAck
        if (!t.writeOrRead && (t.dataFlits < FLITS_PER_LINE)) begin
          `uvm_error("SCB_RSP", $sformatf("RN[%0d] TxnID 0x%0h: CompAck sent before all %0d CompData beats arrived (got %0d)",rnId, id, FLITS_PER_LINE, t.dataFlits))
        end
        if (!t.writeOrRead && RN_TYPE[rnId] == RNF) begin
          rnS[rnId].cacheModel[t.addrIdx] = t.grantedState;
          checkCoherency(t.addrIdx);
        end
        if (RN_TYPE[rnId] == RNF) begin
          rnS[rnId].lineIsBusy[t.addrIdx] = 1'b0;
        end
        rnS[rnId].dbidToTxn.delete(tx.rspTxnID);
        rnS[rnId].activeTxns.delete(id);
        `uvm_info("SCB_RSP", $sformatf("RN[%0d] CompAck retired TxnID 0x%0h (line 0x%0h -> %s)",rnId, id, t.addrIdx, getCacheState(rnId, t.addrIdx).name()), UVM_MEDIUM)
      end
      // snoop responses are routed to processSnpRspFlit from run_phase
      rspSnpResp, rspSnpRespFwded: begin
      end
      default: begin
        `uvm_error("SCB_RSP", $sformatf("RN[%0d] %s is not a legal TXRSP flit for RN", rnId, rspOp.name()))
      end
    endcase
  end
endfunction

function void chiScoreboard::processSnpFlit(int rnId, chiRequestNodeTx tx);
  snpOpcodeEnum         snpOp;
  activeSnpS           snp;
  bit [ADDR_Width-7:0] addrIdx;

  // SnpLCrdReturn
  if (tx.snpOpcode == 5'h00) begin
    return;
  end
  if (!$cast(snpOp, tx.snpOpcode)) begin
    `uvm_info("SCB_SNP", $sformatf("RN[%0d] Unmapped snoop opcode 0x%0h, skipping", rnId, tx.snpOpcode), UVM_MEDIUM)
    return;
  end
  // add SnpOnce, SnpCleanInvalid, etc. here as they get modelled
  if (!(snpOp inside {snpShared, snpUnique})) begin
    `uvm_info("SCB_SNP", $sformatf("RN[%0d] Snoop opcode %s not modelled yet, skipping", rnId, snpOp.name()), UVM_MEDIUM)
    return;
  end
  if (rnS[rnId].activeSnps.exists(tx.snpTxnID)) begin
    `uvm_error("SCB_SNP_TXNID", $sformatf("RN[%0d] snoop TxnID 0x%0h reused while previous snoop is unanswered",rnId, tx.snpTxnID))
    return;
  end
  addrIdx = tx.snpAddr[ADDR_Width-4:3];  // SNP address starts at Addr[3]
  snp.srcID       = tx.snpSrcID;
  snp.addrIdx     = addrIdx;
  snp.snpOp       = snpOp;
  snp.retToSrc    = tx.RetToSrc;
  snp.doNotGoToSD = tx.DoNotGoToSD;
  snp.stateBefore = getCacheState(rnId, addrIdx);
  snp.dataFlits   = 0;
  snp.dataResp    = '0;
  rnS[rnId].activeSnps[tx.snpTxnID] = snp;
  `uvm_info("SCB_SNP", $sformatf("RN[%0d] snoop %s TxnID 0x%0h line 0x%0h state %s RetToSrc=%0b DoNotGoToSD=%0b",rnId, snpOp.name(), tx.snpTxnID, addrIdx, snp.stateBefore.name(), tx.RetToSrc, tx.DoNotGoToSD), UVM_MEDIUM)
endfunction

function void chiScoreboard::processSnpRspFlit(int rnId, chiRequestNodeTx tx);
  if (tx.rspOpcode != rspSnpResp) begin
    return;
  end
  if (!rnS[rnId].activeSnps.exists(tx.rspTxnID)) begin
    `uvm_error("SCB_SNP_RSP", $sformatf("RN[%0d] SnpResp for unknown snoop TxnID 0x%0h", rnId, tx.rspTxnID))
    return;
  end
  if (tx.rspTgtID != rnS[rnId].activeSnps[tx.rspTxnID].srcID) begin
    `uvm_error("SCB_SNP_RSP", $sformatf("RN[%0d] SnpResp TxnID 0x%0h TgtID %0d != snoop SrcID %0d",rnId, tx.rspTxnID, tx.rspTgtID, rnS[rnId].activeSnps[tx.rspTxnID].srcID))
  end
  if (!isSnpRespLegal(rnS[rnId].activeSnps[tx.rspTxnID], 1'b0, 1'b0, tx.rspResp)) begin
    `uvm_error("SCB_SNP_RSP", $sformatf("RN[%0d] illegal SnpResp Resp=0b%03b for %s from state %s (RetToSrc=%0b)",rnId, tx.rspResp, rnS[rnId].activeSnps[tx.rspTxnID].snpOp.name(),rnS[rnId].activeSnps[tx.rspTxnID].stateBefore.name(), rnS[rnId].activeSnps[tx.rspTxnID].retToSrc))
  end
  completeSnoop(rnId, tx.rspTxnID, tx.rspResp);
endfunction

function void chiScoreboard::processSnpDatFlit(int rnId, chiRequestNodeTx tx, chiDatOpEnum datOp);
  bit isPtl = (datOp == datSnpRespDataPtl);
  int txnId = tx.dataTxnID;
  if (!rnS[rnId].activeSnps.exists(txnId)) begin
    `uvm_error("SCB_SNP_DAT", $sformatf("RN[%0d] %s for unknown snoop TxnID 0x%0h", rnId, datOp.name(), txnId))
    return;
  end
  // first beat: check target and response legality
  if (rnS[rnId].activeSnps[txnId].dataFlits == 0) begin
    if (tx.dataTgtID != rnS[rnId].activeSnps[txnId].srcID) begin
      `uvm_error("SCB_SNP_DAT", $sformatf("RN[%0d] %s TxnID 0x%0h TgtID %0d != snoop SrcID %0d",rnId, datOp.name(), txnId, tx.dataTgtID, rnS[rnId].activeSnps[txnId].srcID))
    end
    if (!isSnpRespLegal(rnS[rnId].activeSnps[txnId], 1'b1, isPtl, tx.dataResp)) begin
      `uvm_error("SCB_SNP_DAT", $sformatf("RN[%0d] illegal %s Resp=0b%03b for %s from state %s (RetToSrc=%0b DoNotGoToSD=%0b)",
                 rnId, datOp.name(), tx.dataResp, rnS[rnId].activeSnps[txnId].snpOp.name(),
                 rnS[rnId].activeSnps[txnId].stateBefore.name(), rnS[rnId].activeSnps[txnId].retToSrc,
                 rnS[rnId].activeSnps[txnId].doNotGoToSD))
    end
    rnS[rnId].activeSnps[txnId].dataResp = tx.dataResp;
  end
  else if (tx.dataResp != rnS[rnId].activeSnps[txnId].dataResp) begin // all beats of one response must carry the same Resp
    `uvm_error("SCB_SNP_DAT", $sformatf("RN[%0d] snoop TxnID 0x%0h Resp changed between beats (0b%03b -> 0b%03b)",rnId, txnId, rnS[rnId].activeSnps[txnId].dataResp, tx.dataResp))
  end
  if (!isPtl && tx.BE != '1) begin // full SnpRespData must have every byte enable set
    `uvm_error("SCB_SNP_DAT", $sformatf("RN[%0d] SnpRespData TxnID 0x%0h BE=0x%0h, all BE bits must be 1",rnId, txnId, tx.BE))
  end
  rnS[rnId].activeSnps[txnId].dataFlits++;
  if (rnS[rnId].activeSnps[txnId].dataFlits == FLITS_PER_LINE) begin
    completeSnoop(rnId, txnId, rnS[rnId].activeSnps[txnId].dataResp);
  end
endfunction

// Permitted responses for the modelled snoops (Tables B4.47 and B4.48)
function bit chiScoreboard::isSnpRespLegal(activeSnpS snp, bit isData, bit isPtl, bit [2:0] resp);
  chiStateEnum st   = snp.stateBefore;
  bit          rts  = snp.retToSrc;
  bit          noSD = snp.doNotGoToSD;
  // SnpRespDataPtl is only legal from UDP
  if (isPtl) begin
    return (st == chiStateUDP && resp == SNPRESP_I_PD);
  end
  // UDP cannot answer with full data or a dataless response
  if (st == chiStateUDP) begin
    return 1'b0;
  end
  case (snp.snpOp)
    snpShared: begin  // Table B4.47
      case (st)
        chiStateI, chiStateUCE: return (!isData && resp == SNPRESP_I);
        chiStateUC: return (resp == SNPRESP_SC || resp == SNPRESP_I);
        chiStateUD, chiStateSD: return (isData && ((resp == SNPRESP_SD && !noSD) ||resp == SNPRESP_SC_PD || resp == SNPRESP_I_PD));
        chiStateSC: begin
          if (!rts) begin
            return (!isData && (resp == SNPRESP_SC || resp == SNPRESP_I));
          end
          else begin  // RetToSrc=1: data if still cached, SnpResp_I if silently evicted
            return ((isData && (resp == SNPRESP_SC || resp == SNPRESP_I)) || (!isData && resp == SNPRESP_I));
          end
        end
        default: return 1'b0;
      endcase
    end
    snpUnique: begin  // Table B4.48
      case (st)
        chiStateI, chiStateUCE: return (!isData && resp == SNPRESP_I);
        chiStateUC: return (resp == SNPRESP_I);
        chiStateUD, chiStateSD: return (isData && resp == SNPRESP_I_PD);
        chiStateSC: begin
          if (!rts) begin
            return (!isData && resp == SNPRESP_I);
          end
          else begin  // data with I, or SnpResp_I on silent eviction
            return (resp == SNPRESP_I);
          end
        end
        default: return 1'b0;
      endcase
    end
    default: return 1'b0;  // other snoops are filtered out in processSnpFlit
  endcase
endfunction

function void chiScoreboard::completeSnoop(int rnId, int txnId, bit [2:0] resp);
  activeSnpS   snp = rnS[rnId].activeSnps[txnId];
  chiStateEnum finalSt;
  case (resp)
    SNPRESP_I, SNPRESP_I_PD: finalSt = chiStateI;
    SNPRESP_SC, SNPRESP_SC_PD: finalSt = chiStateSC;
    SNPRESP_SD:finalSt = chiStateSD;
    SNPRESP_UC_PD:finalSt = chiStateUC;
    SNPRESP_U: finalSt = snp.stateBefore;  // keeps its existing Unique state
    default: finalSt = snp.stateBefore;
  endcase
  rnS[rnId].cacheModel[snp.addrIdx] = finalSt;
  checkCoherency(snp.addrIdx);
  `uvm_info("SCB_SNP", $sformatf("RN[%0d] snoop %s TxnID 0x%0h done: line 0x%0h %s-> %s",rnId, snp.snpOp.name(), txnId, snp.addrIdx, snp.stateBefore.name(), finalSt.name()), UVM_MEDIUM)
  rnS[rnId].activeSnps.delete(txnId);
endfunction

function void chiScoreboard::check_phase(uvm_phase phase);
  super.check_phase(phase);
  for (int i = 0; i < NUMOFREQUESTNODE; i++) begin
    if (rnS[i].activeTxns.num() != 0) begin
      `uvm_error("SCB_EOT", $sformatf("RN[%0d] ended simulation with %0d incomplete REQ transaction(s)",i, rnS[i].activeTxns.num()))
    end
    if (rnS[i].activeSnps.num() != 0) begin
      `uvm_error("SCB_EOT", $sformatf("RN[%0d] ended simulation with %0d unanswered snoop(s)",i, rnS[i].activeSnps.num()))
    end
  end
endfunction

function void chiScoreboard::checkCoherency(bit [ADDR_Width-7:0] addrIdx);
  int uniqueCount = 0;  // UC, UD, UCE, UDP
  int sharedCount = 0;  // SC, SD
  int dirtyCount  = 0;  // UD, SD, UDP
  chiStateEnum st;
  for (int i = 0; i < NUMOFREQUESTNODE; i++) begin
    if (RN_TYPE[i] != RNF) begin  // RN[4] is RN-I and has no cache
      continue;
    end
    st = getCacheState(i, addrIdx);
    if (st == chiStateUC || st == chiStateUD || st == chiStateUCE || st == chiStateUDP) begin
      uniqueCount++;
    end
    if (st == chiStateSC || st == chiStateSD) begin
      sharedCount++;
    end
    if (st == chiStateUD || st == chiStateSD || st == chiStateUDP) begin
      dirtyCount++;
    end
  end

  if (uniqueCount > 1) begin
    `uvm_error("SCB_COH", $sformatf("Coherency Violation! Line 0x%0h held Unique by %0d RNs", addrIdx, uniqueCount))
  end
  if (uniqueCount == 1 && sharedCount > 0) begin
    `uvm_error("SCB_COH", $sformatf("Coherency Violation! Line 0x%0h held Unique while %0d other RNs hold it Shared",addrIdx, sharedCount))
  end
  if (dirtyCount > 1) begin
    `uvm_error("SCB_COH", $sformatf("Coherency Violation! Line 0x%0h has multiple (%0d) Dirty owners", addrIdx, dirtyCount))
  end
endfunction

function chiStateEnum chiScoreboard::getCacheState(int rnId, bit [ADDR_Width-7:0] addrIdx);
  if (rnS[rnId].cacheModel.exists(addrIdx)) begin
    return rnS[rnId].cacheModel[addrIdx];
  end
  else begin
    return chiStateI;
  end
endfunction

`endif
