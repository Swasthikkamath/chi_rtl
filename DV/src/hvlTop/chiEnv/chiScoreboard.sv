
`ifndef CHISCOREBOARD_INCLUDED
`define CHISCOREBOARD_INCLUDED

parameter int LCRD_DEPTH=8;   // default buffer size, set from config if needed
parameter int FLITS_PER_LINE=512/DW; //DW is the bus width
parameter int ADDR_Width=44;

typedef enum bit [2:0] {
  chiStateI   = 3'b000,
  chiStateUC  = 3'b001,
  chiStateUD  = 3'b010,
  chiStateSC  = 3'b011,
  chiStateSD  = 3'b100,
  chiStateUCE = 3'b101,
  chiStateUDP = 3'b110
} chiStateEnum;

typedef enum {
  channelREQ,
  channelRSP,
  channelDAT,
  channelSNP
} chiChannel;

typedef enum{
  RN_NODE,
  SN_NODE
} chiNodeType;

//table B13.12
typedef enum bit [6:0] {
  reqReadShared     = 7'h01,
  reqReadClean      = 7'h02,
  reqReadOnce       = 7'h03,
  reqReadNoSnp      = 7'h04,
  reqReadUnique     = 7'h07,
  reqCleanShared    = 7'h08,
  reqMakeUnique     = 7'h0C,
  reqWriteNoSnpPtl  = 7'h1C,
  reqWriteNoSnpFull = 7'h1D,
  reqWriteBackFull  = 7'h1B,
  reqMakeReadUnique = 7'h41,
  reqReadPreferUnique = 7'h4C,
  reqReadNotSharedDirty = 7'h26
  // Later additions
} chiReqOpEnum;

//table B13.14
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

//table 13.15
typedef enum bit [3:0] {
  datSnpRespData      = 4'h1,
  datCopyBackWrData   = 4'h2,
  datNcbWrData        = 4'h3,
  datCompData         = 4'h4,
  datSnpRespDataPtl   = 4'h5,
  datSnpRespDataFwded = 4'h6,
  datDataSepResp      = 4'hB
} chiDatOpEnum;

//table 13.16
typedef enum bit [4:0] {
  snpShared         = 5'h01,
  snpClean          = 5'h02,
  snpOnce           = 5'h03,
  snpNotSharedDirty = 5'h04,
  snpUnique         = 5'h07,
  snpCleanShared    = 5'h08,
  snpCleanInvalid   = 5'h09,
  snpMakeInvalid    = 5'h0A,
  snpDvmOp          = 5'h0D
} chiSnpOpEnum;

typedef struct {
  bit [ADDR_Width-7:0] addrIdx; // 64-byte aligned cache line address
  bit expAck; // Stores ExpCompAck from the request like if it is high it will expect a CompAck
  int dataFlits; // Counts received CompData beats
  chiStateEnum grantedState; // Target state decoded from first CompData beat
  bit Excl; // Tracks if the transaction is exclusive
  int lpid; //logical processor id that initiated the process
  bit writeOrRead; // 0=Load (expects CompData) and 1=Store (expects DBID/COmp)
  chiReqOpEnum reqOp; //Fix this
} activeTxnS;

typedef struct {
  chiStateEnum cacheModel[bit [ADDR_Width-7:0]]; // Cache Model directory
  bit lineIsBusy[bit [ADDR_Width-7:0]]; // Per-line outstanding lock
  activeTxnS activeTxns[int];  // In-flight requests indexed by TxnID
  int txReqCredits;   // RN sends REQ, interconnect gives credits
  int txRspCredits;   // RN sends RSP
  int txDatCredits;   // RN sends DAT
  int rxSnpCredits;   // interconnect sends SNP, RN gives credits
  int rxRspCredits;   // interconnect sends RSP
  int rxDatCredits;   // interconnect sends DAT
} rnState;

typedef struct {
  int rxReqCredits;   // interconnect sends REQ, SN gives credits
  int txRspCredits;   // SN sends RSP, interconnect gives credits
  int txDatCredits;   // SN sends DAT (read data)
} snState;

class chiScoreboard extends uvm_scoreboard;
  `uvm_component_utils(chiScoreboard)

  chiEnvConfig envCfg;

  uvm_tlm_analysis_fifo#(chiRequestNodeTx) chiRnReqFifo[NUMOFREQUESTNODE];
  uvm_tlm_analysis_fifo#(chiRequestNodeTx) chiRnRspFifo[NUMOFREQUESTNODE];
  uvm_tlm_analysis_fifo#(chiRequestNodeTx) chiRnDatFifo[NUMOFREQUESTNODE];
  uvm_tlm_analysis_fifo#(chiRequestNodeTx) chiRnSnpFifo[NUMOFREQUESTNODE];
  uvm_tlm_analysis_fifo #(chiSubordinateNodeTx) chiSnReqFifo[NUMOFSUBORDINATENODE];
  uvm_tlm_analysis_fifo #(chiSubordinateNodeTx) chiSnRspFifo[NUMOFSUBORDINATENODE];
  uvm_tlm_analysis_fifo #(chiSubordinateNodeTx) chiSnDatFifo[NUMOFSUBORDINATENODE];
  
  rnState rnS[NUMOFREQUESTNODE];//Arrays to track state
  snState snS[NUMOFSUBORDINATENODE];
  longint exclAddr[NUMOFREQUESTNODE][int]; //Addr:[rnid][lpid]
  bit exclSnoopable[NUMOFREQUESTNODE][int];// Is snoopable or not

  function new(string name = "chiScoreboard", uvm_component parent = null);
    super.new(name, parent);
  endfunction

/*  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(chiEnvConfig)::get(this, "", "envCfg", envCfg))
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
    // -------------------------------------------------------------------------
    // Request Node (RN-F) Parallel Processing Threads
    // -------------------------------------------------------------------------
    for (int i = 0; i < NUMOFREQUESTNODE; i++) begin
      automatic int rnId = i;
      fork
        // Thread 1: REQ Channel
        forever begin
          chiRequestNodeTx e;
          chiRnReqFifo[rnId].get(e);
          updateReqCredits(RN_NODE, rnId, e.TXREQFLITV, e.TXREQLCRDV);
          
          if (e.TXREQFLITV) begin
            checkRoutingAndSecurity(rnId, e);
            // Protocol Hazard & Exclusive checks are inside processReqFlit
            processReqFlit(rnId, e); 
          end
        end
        
        // Thread 2: RSP Channel
        forever begin
          chiRequestNodeTx e;
          chiRnRspFifo[rnId].get(e);
          updateRspCredits(RN_NODE, rnId, e.TXRSPFLITV, e.TXRSPLCRDV); // RN sends
          updateRxRspCredits(rnId, e.RXRSPFLITV, e.RXRSPLCRDV);        // RN receives
          
          // If the interconnect sent a valid response to the RN
          if (e.RXRSPFLITV) begin
            processRspFlit(rnId, e);
          end
        end
        
        // Thread 3: DAT Channel
        forever begin
          chiRequestNodeTx e;
          chiRnDatFifo[rnId].get(e);
          updateDatCredits(RN_NODE, rnId, e.TXDATFLITV, e.TXDATLCRDV); // RN sends
          updateRxDatCredits(rnId, e.RXDATFLITV, e.RXDATLCRDV);        // RN receives
          
          // Process data arriving TO the RN (e.g. CompData) or leaving the RN (e.g. WriteData)
          if (e.RXDATFLITV || e.TXDATFLITV) begin
            processDatFlit(rnId, e);
          end
        end
        
        // Thread 4: SNP Channel
        forever begin
          chiRequestNodeTx e;
          chiRnSnpFifo[rnId].get(e);
          updateSnpCredits(rnId, e.RXSNPFLITV, e.RXSNPLCRDV);
          
          if (e.RXSNPFLITV) begin
             // TODO: processSnpFlit(rnId, e);
          end
        end
      join_none
    end

    // -------------------------------------------------------------------------
    // Subordinate Node (SN-F) Parallel Processing Threads
    // -------------------------------------------------------------------------
    for (int i = 0; i < NUMOFSUBORDINATENODE; i++) begin
      automatic int snId = i;
      fork
        forever begin
          chiSubordinateNodeTx tx;
          chiSnReqFifo[snId].get(tx);
          updateReqCredits(SN_NODE, snId, e.RXREQFLITV, e.RXREQLCRDV);
          // TODO: processSnReqFlit
        end
        forever begin
          chiSubordinateNodeTx e;
          chiSnRspFifo[snId].get(e);
          updateRspCredits(SN_NODE, snId, e.TXRSPFLITV, e.TXRSPLCRDV);
          // TODO: processSnRspFlit
        end
        forever begin
          chiSubordinateNodeTx e;
          chiSnDatFifo[snId].get(e);
          updateDatCredits(SN_NODE, snId, e.TXDATFLITV, e.TXDATLCRDV);
          // TODO: processSnDatFlit
        end
      join_none
    end
  endtask

  //Exclusive access check
  extern virtual function bit isExclLoadSnoopOp(chiReqOpEnum op);
  extern virtual function bit isExclStoreSnoopOp(chiReqOpEnum op);
  extern virtual function bit isExclLoadNoSnpOp(chiReqOpEnum op);
  extern virtual function bit isExclStoreNoSnpOp(chiReqOpEnum op);
  extern virtual function bit isExclLoadOp(chiReqOpEnum op);
  extern virtual function bit isExclStoreOp(chiReqOpEnum op);
  extern virtual function void checkExclusive(int rnId,chiRequestNodeTx tx);

  extern virtual function void processReqFlit(int rnId, chiRequestNodeTx tx);
  extern virtual function void processDatFlit(int rnId, chiRequestNodeTx tx);
  extern virtual function void processRspFlit(int rnId, chiRequestNodeTx tx);
  extern virtual function void checkCoherency(int rnId, chiRequestNodeTx tx); 
  extern virtual function chiStateEnum getCacheState(int rnId, bit [ADDR_Width-7:0] addrIdx);

  //Link Layer Credit Updaters
  extern virtual function void applyCredit(ref int cnt, string who, int id, string chName, logic flitv, logic lcrdv);
  extern virtual function void updateReqCredits(int rnId, bit flitv, bit lcrdv);
  extern virtual function void updateRsqCredits(int rnId, bit flitv, bit lcrdv);
  extern virtual function void updateDatCredits(int rnId, bit flitv, bit lcrdv);
*/
endclass
/*
function void chiScoreboard::applyCredit(ref int cnt, string nodeType, int id, string chName, logic flitv, logic lcrdv);
  if (flitv) begin //If the Tx send Valid Flit decrement the count
    cnt--;
    if (cnt < 0) begin
      `uvm_error("SCB_CRD", $sformatf("%s[%0d] %s flit sent without an L-credit", who, id, chName))
      cnt = 0;   // prevent runaway negative numbers
    end
  end
  if (lcrdv) begin //Rx finished processing old packet the buffer is freed  so increment the counter
    cnt++;
    if (cnt > LCRD_DEPTH)
      `uvm_error("SCB_CRD", $sformatf("%s[%0d] %s credits above %0d", who, id, chName, LCRD_DEPTH))
  end
endfunction

function void chiScoreboard::updateReqCredits(chiNodeType t, int id, logic flitv, logic lcrdv);
  if (t == RN_NODE) 
    applyCredit(rnS[id].txReqCredits,"RN",id,"REQ",flitv,lcrdv);
  else              
    applyCredit(snS[id].rxReqCredits,"SN",id,"REQ",flitv,lcrdv);
endfunction

function void chiScoreboard::updateRspCredits(chiNodeType t, int id, logic flitv, logic lcrdv);
  if (t == RN_NODE) 
    applyCredit(rnS[id].txRspCredits,"RN",id,"RSP",flitv,lcrdv);
  else              
    applyCredit(snS[id].txRspCredits,"SN",id,"RSP",flitv,lcrdv);
endfunction

function void chiScoreboard::updateDatCredits(chiNodeType t, int id, logic flitv, logic lcrdv);
  if (t == RN_NODE) 
    applyCredit(rnS[id].txDatCredits,"RN",id,"DAT",flitv,lcrdv);
  else              
    applyCredit(snS[id].txDatCredits,"SN",id,"DAT",flitv,lcrdv);
endfunction

function void chiScoreboard::checkRoutingAndSecurity(int rnId, chiRequestNodeTx tx);
  bit isIoAddress;
  isIoAddress = (tx.reqAddr>=ioAddressMapStartingAddress) && (tx.reqAddr<=ioAddressMapEndingAddress);//checks if the physical address requested by the RN falls inside a hardcoded memory
  if (isIoAddress || tx.MemAttr == 4'b0000) begin //A Memory Attribute of 4'b0000 defines the transaction as Device Memory(Non cacheable),
    if (tx.reqTgtID != HNI_NODE_ID)
      `uvm_error("SCB_ROUTE_ERR", $sformatf("RN[%0d] Device/IO addr %0h (MemAttr=%0b) went to TgtID %0d, must go to HN-I",rnId, tx.reqAddr, tx.MemAttr, tx.reqTgtID))
  end
  else begin //Normal address so route it to HNF
    if (tx.reqTgtID == HNI_NODE_ID)
      `uvm_error("SCB_ROUTE_ERR", $sformatf("RN[%0d] Normal addr %0h (MemAttr=%0b) went to HN-I (ID %0d), expected HN-F",rnId, tx.reqAddr, tx.MemAttr, tx.reqTgtID))
  end
  // Add PAS Secure access/Non secure access check rxPAS=3'b000 check in the global config bit NS
endfunction

function void chiScoreboard::checkProtocolHazard(int rnId, chiRequestNodeTx tx);
  bit [ADDR_Width-7:0] addrIdx = tx.reqAddr[ADDR_Width-1:6]; //Check the base cache line address
  if (rnS[rnId].lineIsBusy.exists(addrIdx) && rnS[rnId].lineIsBusy[addrIdx])
    `uvm_error("SCB_HAZARD", $sformatf("RN[%0d] multiple outstanding requests to line %0h (addr %0h)", rnId, addrIdx, tx.reqAddr))
  rnS[rnId].lineIsBusy[addrIdx] = 1'b1;
endfunction

function bit chiScoreboard::isExclLoadSnoopOp(chiReqOpEnum op); //From B6.3 Exclusive transactions
  case (op)
    reqReadClean, reqReadNotSharedDirty, reqReadShared, reqReadPreferUnique: return 1;
    default: return 0;
  endcase
endfunction

function bit chiScoreboard::isExclStoreSnoopOp(chiReqOpEnum op);
  case (op)
    reqCleanUnique, reqMakeReadUnique: return 1;
    default: return 0;
  endcase
endfunction

function bit chiScoreboard::isExclLoadNoSnpOp(chiReqOpEnum op);
  return (op == reqReadNoSnp);
endfunction

function bit chiScoreboard::isExclStoreNoSnpOp(chiReqOpEnum op);
  case (op)
    reqWriteNoSnpPtl, reqWriteNoSnpFull: return 1;
    default: return 0;
  endcase
endfunction

function bit chiScoreboard::isExclLoadOp(chiReqOpEnum op);
  return isExclLoadSnoopOp(op) || isExclLoadNoSnpOp(op);
endfunction

function bit chiScoreboard::isExclStoreOp(chiReqOpEnum op);
  return isExclStoreSnoopOp(op) || isExclStoreNoSnpOp(op);
endfunction

function void chiScoreboard::checkExclusive(int rnId, chiRequestNodeTx tx);
  int lpid = tx.reqLPID;
  if (!tx.Excl) return;                  
  if (isExclLoadOp(tx.reqOpcode)) begin
    //If Exclusive load set remember the address for this RN and LPID
    exclAddr[rnId][lpid]      = longint'(tx.reqAddr);
    exclSnoopable[rnId][lpid] = isExclLoadSnoopOp(tx.reqOpcode);
  end
  else if (isExclStoreOp(tx.reqOpcode)) begin
    if (!(exclAddr.exists(rnId) && exclAddr[rnId].exists(lpid))) begin
      `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: exclusive store (%s) at %0h with no earlier exclusive load",rnId, lpid, tx.reqOpcode.name(), tx.reqAddr))
    end
    else begin
      if (exclAddr[rnId][lpid] != longint'(tx.reqAddr))
        `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: exclusive store at %0h differs from the load at %0h (check the spec rule)",rnId, lpid, tx.reqAddr, exclAddr[rnId][lpid]))
      if (exclSnoopable[rnId][lpid] != isExclStoreSnoopOp(tx.reqOpcode))
        `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: exclusive store %s does not match the type of the exclusive load",rnId, lpid, tx.reqOpcode.name()))
      exclAddr[rnId].delete(lpid);       // the store uses up the load
      exclSnoopable[rnId].delete(lpid);
    end
  end
  else begin
    `uvm_error("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Excl is set on opcode %s, which cannot be exclusive",rnId, lpid, tx.reqOpcode.name()))
  end
endfunction


function void chiScoreboard::processReqFlit(int rnId, chiRequestNodeTx tx);
  bit [ADDR_Width-7:0] addrIdx; //Addr width=44 then 44-6=38 i.e [37:0]
  chiReqOpEnum reqOp;

  if(!$cast(reqOp,tx.reqOpcode)) begin //13.9.1 REQ Flit
    `uvm_info("SCB",$sformatf("Unmapped REQ opcode 0x%0h, skipping",tx.reqOpcode),UVM_MEDIUM)
    return;
  end
  checkExclusive(rnId,tx); //Check for exclusive access 
  addrIdx=tx.reqAddr[ADDR_Width-1:6];//Addr[43:6] discard lower 6 bits
  if(rnState[rnId].activeTxns.exists(tx.reqTxnID)) begin
    `uvm_error("SCB_TXNID", $sformatf("RN[%0d] reused active TxnID 0x%0h", rnId, tx.reqTxnID))
    return;
  end
  if (rnState[rnId].lineIsBusy.exists(addrIdx) && rnState[rnId].lineIsBusy[addrIdx]) begin
    `uvm_error("SCB_HAZARD", $sformatf("RN[%0d] multiple outstanding requests to line 0x%0h", rnId, addrIdx))
  end
  rnState[rnId].lineIsBusy[addrIdx]=1'b1;
  rnState[rnId].activeTxns[tx.reqTxnID].addrIdx=addrIdx;
  rnState[rnId].activeTxns[tx.reqTxnID].reqOp=reqOp; //Store the req Opcode for Processing the Response
  rnState[rnId].activeTxns[tx.reqTxnID].expAck=tx.ExpCompAck;
  rnState[rnId].activeTxns[tx.reqTxnID].dataFlits=0;
  rnState[rnId].activeTxns[tx.reqTxnID].grantedState=chiStateI;
  rnState[rnId].activeTxns[tx.reqTxnID].Excl=tx.Excl;
  rnState[rnId].activeTxns[tx.reqTxnID].lpid=tx.lpid;
  case (reqOp)
    reqReadShared: begin
      if(tx.reqSize!=3'b110) begin //B13.10.65 Size field 64 Bytes to be discussed
        `uvm_error("SCB_SPEC", $sformatf("RN[%0d] ReadShared (TxnID 0x%0h) has illegal Size %0b. Must be 64B (3'b110)", rnId, tx.reqTxnID, tx.reqSize))
      end
      if(tx.MemAttr[3:2]==2'b00) begin
        `uvm_error("SCB_SPEC", $sformatf("RN[%0d] ReadShared requires Snoopable MemAttr, got %0b", rnId, tx.MemAttr))
      end
      rnState[rnId].activeTxns[tx.reqTxnId].writeOrRead=1'b0; // HN-> RN
      `uvm_info("SCB_REQ", $sformatf("RN[%0d] started ReadShared for TxnID 0x%0h (Excl=%0b)", rnId, tx.reqTxnID, tx.Excl), UVM_HIGH)
    end
    
    reqWriteNoSnpFull: begin
      rnS[rnId].activeTxns[tx.reqTxnID].writeOrRead = 1'b1; // 1 = Write/Store RN->HN
      `uvm_info("SCB_REQ", $sformatf("RN[%0d] started WriteNoSnpFull for TxnID 0x%0h", rnId, tx.reqTxnID), UVM_HIGH)
    end

    // Add reqMakeUnique, reqCleanShared etc
    default: ; 
  endcase

endfunction

function void chiScoreboard::processDatFlit(int rnId,chiRequestNodeTx tx);
  bit [ADDR_Width-1:0] addrIdx;
  chiDatOpEnum datOp;

  if (!$cast(datOp, tx.dataOpcode)) begin //B13.9.4
    `uvm_info("SCB_DAT", $sformatf("Unmapped DAT opcode 0x%0h", tx.dataOpcode),UVM_MEDIUM)
    return;
  end

  case(datOp)
    datCompData:begin
      if(!rnState[rnId].ativeTxns.exists(tx.dataTxnId)) begin
        'uvm_error("SCB",$sformatf($sformatf("RN[%0d] CompData received for unknown TxnID 0x%0h", rnId, tx.dataTxnID))
        return;
      end
      if (rnS[rnId].activeTxns[tx.dataTxnID].writeOrRead) begin //Check Direction HN->RN 
         `uvm_error("SCB_PROTOCOL", $sformatf("RN[%0d] TxnID 0x%0h: Received CompData, but original request was a WRITE.", rnId, tx.dataTxnID))
         return; 
      end
      addrIdx=rnState[rnId].activeTxns[tx.dataTxnId].addrIdx;
      lpid=rnState[rnId].activeTxns[tx.dataTxnID].lpid;

      if (rnState[rnId].activeTxns[tx.dataTxnID].dataFlits == 0) begin
        if(rnState[rnId].activeTxns[tx.dataTxnID].Excl) begin
          if(tx.dataRespErr==2'b01) begin //Exclusive Okay
            `uvm_info("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Exclusive Load GRANTED", rnId, lpid), UVM_HIGH)
          end
          else if(tx.dataRespErr==2'b00) begin //Normal Okay
            `uvm_info("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Exclusive Load REJECTED by HN-F", rnId, lpid), UVM_HIGH)
            if(exclAddr[rnId].exists(lpid)) begin
              exclAddr[rnId].delete(lpid);
              exclSnoopable[rnId].delete(lpid);
            end
          end
        end
        case (tx.dataResp)
          3'b000: rnState[rnId].activeTxns[tx.dataTxnID].grantedState=chiStateI;
          3'b001: rnState[rnId].activeTxns[tx.dataTxnID].grantedState=chiStateSC;
          3'b010: rnState[rnId].activeTxns[tx.dataTxnID].grantedState=chiStateUC;
          3'b110: rnState[rnId].activeTxns[tx.dataTxnID].grantedState=chiStateUD; 
          3'b111: rnState[rnId].activeTxns[tx.dataTxnID].grantedState=chiStateSD;
          default: `uvm_error("SCB_STATE", $sformatf("RN[%0d] Reserved Resp 0b%03b", rnId, tx.dataResp))
        endcase
      end
      rnState[rnId].activeTxns[tx.dataTxnID].dataFlits++;
      if(rnState[rnId].activeTxns[tx.dataTxnID].dataFlits == FLITS_PER_LINE) begin
        if (!rnState[rnId].activeTxns[tx.dataTxnID].expAck) begin
          rnState[rnId].cacheModel[addrIdx] = rnState[rnId].activeTxns[tx.dataTxnID].grantedState;
          checkCoherency(addrIdx);
          rnState[rnId].lineIsBusy[addrIdx] = 1'b0;
          rnState[rnId].activeTxns.delete(tx.dataTxnID);
          `uvm_info("SCB_DAT", $sformatf("RN[%0d] finished TxnID 0x%0h, updated line 0x%0h to %s", rnId, tx.dataTxnID, addrIdx, rnState[rnId].cacheModel[addrIdx].name()), UVM_MEDIUM)
        end
      end
    end

    datSnpRespData: begin
      // Will update this
    end

    default: //Will update this ;
  endcase
endfunction

function void chiScoreboard::processRspFlit(int rnId, chiRequestNodeTx tx);
  chiRspOpEnum rspOp;
  int lpid;

  if(!$cast(rspOp,tx.rspOpcode)) begin
    `uvm_info("SCB_RSP", $sformatf("Unmapped RSP opcode 0x%0h, skipping...", tx.rspOpcode), UVM_HIGH)
    return;
  end
  case (rspOp)
    rspComp: begin
      if (!rnState[rnId].activeTxns.exists(tx.rspTxnID)) begin
        `uvm_error("SCB_RSP", $sformatf("RN[%0d] Comp for unknown TxnID 0x%0h", rnId, tx.rspTxnID))
        return;
      end
      lpid = rnState[rnId].activeTxns[tx.rspTxnID].lpid;
      // EXCLUSIVE STORE CHECK 
      if (rnState[rnId].activeTxns[tx.rspTxnID].Excl) begin
        if (tx.rspRespErr == 2'b01) begin //Exclusive Okay
          `uvm_info("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Store Exclusive SUCCESSFUL", rnId, lpid), UVM_HIGH)
          if (reqOp == reqCleanUnique) begin
            rnState[rnId].cacheModel[addrIdx] = chiStateUC;
          end 
          else if (reqOp == reqMakeUnique) begin
            rnState[rnId].cacheModel[addrIdx] = chiStateUD;
          end
          else if (reqOp == reqEvict || reqOp == reqCleanInvalid) begin
            rnState[rnId].cacheModel[addrIdx] = chiStateI;
          end
          if (rnState[rnId].cacheModel[addrIdx] == chiStateUC || rnState[rnId].cacheModel[addrIdx] == chiStateUD) begin
              checkCoherency(addrIdx); //If it is UC or UD we have to specifically check that no other RNs are holding the line in valid state
          end
        end 
        else if (tx.rspRespErr == 2'b00) begin
          `uvm_info("SCB_EXCL", $sformatf("RN[%0d] LPID %0d: Store Exclusive FAILED (Lock Stolen/Lost)", rnId, lpid), UVM_HIGH)
          // No update
        end
      end
      
      // If the transaction finishes here, unlock the protocol hazard line set the busy signal low
      if (!rnState[rnId].activeTxns[tx.rspTxnID].expAck) begin
        bit [ADDR_Width-7:0] addrIdx = rnState[rnId].activeTxns[tx.rspTxnID].addrIdx;
        rnState[rnId].lineIsBusy[addrIdx] = 1'b0;
        rnState[rnId].activeTxns.delete(tx.rspTxnID);
      end
    end
    
    rspCompAck: begin
       // Will update this
    end
    default: ;
  endcase
endfunction

function void chiScoreboard::checkCoherency(bit [ADDR_Width-7:0] addrIdx);
  int uniqueCount=0;
  int sharedCount=0;
  int dirtyCount=0;
  chiStateEnum st;
  for (int i = 0; i < NUMOFREQUESTNODE; i++) begin
    st = getCacheState(i,addrIdx);
    if (st == chiStateUC || st == chiStateUD) uniqueCount++;
    if (st == chiStateSC || st == chiStateSD) sharedCount++;
    if (st == chiStateUD || st == chiStateSD) dirtyCount++;
  end
  if (uniqueCount > 1) begin //Two RNs cannot have exclusive right to modify same data at the same time
    `uvm_error("SCB_COH", $sformatf("Coherency Violation! Line 0x%0h held Unique by %0d RNs", addrIdx, uniqueCount))
  end 
  if (uniqueCount == 1 && sharedCount > 0) begin //If one RN holds UC other cannot hold SC
    `uvm_error("SCB_COH", $sformatf("Coherency Violation! Line 0x%0h held Unique while %0d other RNs hold it Shared", addrIdx, sharedCount))
  end
  if (dirtyCount > 1) begin// Only one RN is allowed to hold the dirty state because only one RN can be responsible to write the modified data back to the HN
    `uvm_error("SCB_COH", $sformatf("Coherency Violation! Line 0x%0h has multiple (%0d) Dirty owners", addrIdx, dirtyCount))
  end
endfunction

function chiStateEnum chiScoreboard::getCacheState(int rnId, bit [ADDR_Width-7:0] addrIdx);
  if (rnState[rnId].cacheModel.exists(addrIdx)) begin
    return rnState[rnId].cacheModel[addrIdx];
  end
  else begin
    return chiStateI; //Default
  end
endfunction
*/
`endif
 
