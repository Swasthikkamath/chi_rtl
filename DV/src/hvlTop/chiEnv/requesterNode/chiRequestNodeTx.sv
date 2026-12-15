`ifndef CHIREQUESTNODETX_INCLUDED
`define CHIREQUESTNODETX_INCLUDED

class chiRequestNodeTx extends uvm_sequence_item;
  `uvm_object_utils(chiRequestNodeTx) 
  //define all the properties if needed use field macros for automation   
  extern function new(string name="chiRequestNodeTx");
  transTypeEnum                  transTypeEnumHandle;
  int                             LPID; 
  int                             pas;
  bit[CACHELINEWIDTH-1:0]         data; // SIM-FIX: a full cache line, the same width as the local processor's dataCache (was 6 bits)
  longint addr;
  bit[15:0]selectedAsid;
//REQ Flit

  bit [3:0]                 reqQoS;

  bit [NODEID_Width-1:0]    reqTgtID;
  bit [NODEID_Width-1:0]    reqSrcID;
  bit [11:0]                reqTxnID;

  bit [NODEID_Width-1:0]    reqReturnNID;
  bit [NODEID_Width-1:0]    reqStashNID;

  bit [6:0]                 reqData_Target; // {(NodeID_Width - 7)’b0, DataTarget[6:0]}

  bit                       StashNIDValid;
  bit                       Endian;
  bit                       Deep;
  bit                       PrefetchTgtHint;

  bit [11:0]                reqReturnTxnID;

  // {6’b0, StashLPIDValid, StashLPID[4:0]}
  bit                       reqStashLPIDValid;
  bit [4:0]                 reqStashLPID;

  reqOpcodeEnum                 reqOpcode;

  bit                       MultiReq;
  bit [5:0]                 NumReq;

  bit [2:0]                 reqSize; //{3’b0, Size}
  bit [ADDR_Width-1:0]      reqAddr;

  bit [2:0]                 reqPAS;
  bit                       LikelyShared;
  bit                       AllowRetry;
  bit [1:0]                 Order;
  bit [3:0]                 reqPCrdType;
  bit [3:0]                 MemAttr;
  bit                       SnpAttr;
  bit                       DoDWT;

  bit [7:0]                 reqPGroupID;
  bit [7:0]                 reqStashGroupID;
  bit [7:0]                 reqTagGroupID;

  bit [4:0]                 reqLPID; //{3’b0, LPID[4:0]}

  bit                       Excl;
  bit                       SnoopMe;
  bit                       reqCAH;
  bit                       ExpCompAck;

  bit [1:0]                 reqTagOp;
  bit                       reqTraceTag;

  bit [MPAM_WIDTH-1:0]      reqMPAM;
  bit [PBHA_WIDTH-1:0]      reqPBHA;
  bit [MECID_WIDTH-1:0]     reqMECID;
  bit [STREAM_WIDTH-1:0]    StreamID;
  bit                       SecSID1;

  bit [RSVDC_WIDTH-1:0]     reqRSVDC;


  //Data Flit

  bit [3:0]                 dataQoS;

  bit [NODEID_Width-1:0]    dataTgtID;
  bit [NODEID_Width-1:0]    dataSrcID;
  bit [11:0]                dataTxnID;
  bit [NODEID_Width-1:0]    HomeNID;

  //{(NodeID_Width - 5)’b0, MismatchedMECID, PBHA[3:0]}
  bit                       MismatchedMECID;
  bit [3:0]                 dataPBHA;

  bit [3:0]                 dataOpcode;

  bit [1:0]                 dataRespErr;
  bit [2:0]                 dataResp;

  bit [7:0]                 DataSource;
  bit [2:0]                 dataFwdState; //{5’b0,FwdState[2:0]}

  bit                       dataDataPull;
  bit [2:0]                 dataCBusy;

  bit [MECID_WIDTH-1:0]     dataMECID;
  bit [11:0]                dataDBID; //{4’b0, DBID[11:0]}

  bit [1:0]                 CCID;
  bit [1:0]                 DataID;
  bit [5:0]                 dataCacheLineID;
  bit [1:0]                 dataTagOp;

  bit [DW/32-1:0]           Tag;
  bit [DW/128-1:0]          TU;

  bit                       dataTraceTag;
  bit                       dataCAH;
  bit [1:0]                 NumDat;
  bit                       Replicate;

  bit [RSVDC_WIDTH-1:0]     dataRSVDC;

  bit [DW/8-1:0]            BE;
  bit [DW-1:0]              Data;

  bit [DataCheck_Width-1:0] DataCheck; //0 or DW/8 = 16, 32, 64
  bit [Poison_Width-1:0]    Poison; // 0 or DW/64 = 2, 4, 8


  //Response Flit

  bit [3:0]                 rspQoS;

  bit [NODEID_Width-1:0]    rspTgtID;
  bit [NODEID_Width-1:0]    rspSrcID;
  bit [11:0]                rspTxnID;

  bit [4:0]                 rspOpcode;

  bit [1:0]                 rspRespErr;
  bit [2:0]                 rspResp;

  bit [2:0]                 rspFwdState;
  bit                       rspDataPull; // {2'b0, DataPull}
  bit [2:0]                 rspCBusy;

  bit [11:0]                rspDBID;

  bit [7:0]                 rspPGroupID; // {4’b0, PGroupID[7:0]}
  bit [7:0]                 rspStashGroupID; // {4’b0, StashGroupID[7:0]}
  bit [7:0]                 rspTagGroupID; // {4’b0, TagGroupID[7:0]}

  bit [3:0]                 rspPCrdType;
  bit [1:0]                 rspTagOp;
  bit                       rspTraceTag;
  bit [5:0]                 rspCacheLineID;


  //Snoop Flit

  bit [3:0]                 snpQoS;

  bit [NODEID_Width-1:0]    snpSrcID;
  bit [11:0]                snpTxnID;
  bit [NODEID_Width-1:0]    FwdNID;

  bit [3:0]                 snpPBHA; // {(NodeID_Width - 4)’0, PBHA[3:0]}

  bit [11:0]                FwdTxnID;

  // {6’b0, StashLPIDValid, StashLPID[4:0]}
  bit                       snpStashLPIDValid;
  bit [4:0]                 snpStashLPID;

  bit [7:0]                 VMIDExt; // {4’b0, VMIDExt[7:0]}

  bit [4:0]                 snpOpcode;

  bit [(ADDR_Width-3)-1:0]  snpAddr; // 41 to 49

  bit [2:0]                 snpPAS;
  bit                       DoNotGoToSD;
  bit                       RetToSrc;
  bit                       snpTraceTag;

  bit [MPAM_WIDTH-1:0]      snpMPAM;
  bit [MECID_WIDTH-1:0]     snpMECID;




    logic TXLINKACTIVEREQ;
    logic TXLINKACTIVEACK;

    logic RXLINKACTIVEREQ;
    logic RXLINKACTIVEACK;

    logic TXSACTIVE;
    logic RXSACTIVE;



    // --------------------------------
    // Transmitter side
    // --------------------------------

    // TX REQ
    logic                          TXREQFLITPEND;
    logic                          TXREQFLITV;
    logic [REQ_FLIT_WIDTH-1:0]     TXREQFLIT;
    logic [REQ_RP_WIDTH-1:0]       TXREQFLITRP;
    logic                          TXREQSHAREDCRD;
    logic [NUM_RP_REQ-1:0]         TXREQLCRDV;
    logic                          TXREQLCRDSHV;


    // TX RSP
    logic                          TXRSPFLITPEND;
    logic                          TXRSPFLITV;
    logic [RSP_FLIT_WIDTH-1:0]     TXRSPFLIT;
    logic                          TXRSPLCRDV;



    // TX DAT
    logic                          TXDATFLITPEND;
    logic                          TXDATFLITV;
    logic [DAT_FLIT_WIDTH-1:0]     TXDATFLIT;
    logic                          TXDATLCRDV;



    // --------------------------------
    // Receiver side
    // --------------------------------

    // RX RSP
    logic                          RXRSPFLITPEND;
    logic                          RXRSPFLITV;
    logic [RSP_FLIT_WIDTH-1:0]     RXRSPFLIT;
    logic                          RXRSPLCRDV;

    // RX SNP
    logic                          RXSNPFLITPEND;
    logic                          RXSNPFLITV;
    logic [SNP_FLIT_WIDTH-1:0]     RXSNPFLIT;
    logic [SNP_RP_WIDTH-1:0]       RXSNPFLITRP;
    logic                          RXSNPSHAREDCRD;
    logic [NUM_RP_SNP-1:0]         RXSNPLCRDV;
    logic                          RXSNPLCRDSHV;

    // RX DAT
    logic                          RXDATFLITPEND;
    logic                          RXDATFLITV;
    logic [DAT_FLIT_WIDTH-1:0]     RXDATFLIT;
    logic                          RXDATLCRDV;

  extern virtual function void do_pack(uvm_packer packer); // COMPILE-FIX: no "=null" default, to match uvm_object::do_pack exactly
  
endclass

function void chiRequestNodeTx::do_pack(uvm_packer packer); // COMPILE-FIX: class scope was missing, so this was a stray package function
  super.do_pack(packer);
  packer.pack_field_int(reqQoS,$bits(reqQoS));
  packer.pack_field_int(reqTgtID,$bits(reqTgtID));
  packer.pack_field_int(reqSrcID,$bits(reqSrcID));
  packer.pack_field_int(reqTxnID,$bits(reqTxnID));
  packer.pack_field_int(reqStashNID,$bits(reqStashNID));
  if(reqOpcode == stashOnceShared || reqOpcode == stashOnceUnique || reqOpcode == writeUniqueFullStash || reqOpcode == stashOnceSepShared || reqOpcode == stashOnceSepUnique ) begin 
     packer.pack_field_int(StashNIDValid,$bits(StashNIDValid)); 
  end 
  else if(reqOpcode == cleanSharedPersistSep || reqOpcode == cleanSharedPersist || reqOpcode == writeNoSnpFullCleanShPerSep || reqOpcode == writeUniqueFullCleanShPerSep || reqOpcode == writeBackFullCleanShPerSep || reqOpcode == writeCleanFullCleanShPerSep )begin // COMPILE-FIX: *CleanSharedPerSep -> *CleanShPerSep (the reqOpcodeEnum names)
    packer.pack_field_int(Deep,$bits(Deep));
  end 
  else if(reqOpcode == prefetchTgt) begin // COMPILE-FIX: was PrefetchTgt 
    packer.pack_field_int(PrefetchTgtHint,$bits(PrefetchTgtHint));
  end 
  else begin 
    packer.pack_field_int(Endian,$bits(Endian));
  end 
 
  packer.pack_field_int({6'b0,reqStashLPIDValid,reqStashLPID},$bits({6'b0,reqStashLPIDValid,reqStashLPID}));
  packer.pack_field_int(reqOpcode,$bits(reqOpcode));
  packer.pack_field_int(MultiReq,$bits(MultiReq));
  if(MultiReq == 1) begin 
    packer.pack_field_int(NumReq,$bits(NumReq));
  end 
  else begin 
    packer.pack_field_int({3'b0,reqSize},$bits({3'b0,reqSize}));
  end 
  packer.pack_field_int(reqAddr,$bits(reqAddr));
  packer.pack_field_int(reqPAS,$bits(reqPAS));
  packer.pack_field_int(LikelyShared,$bits(LikelyShared));
  packer.pack_field_int(AllowRetry,$bits(AllowRetry));
  packer.pack_field_int(Order,$bits(Order));
  packer.pack_field_int(reqPCrdType,$bits(reqPCrdType));
  packer.pack_field_int(MemAttr,$bits(MemAttr));
  packer.pack_field_int(SnpAttr,$bits(SnpAttr));
  if(reqOpcode == cleanSharedPersistSep || reqOpcode == cleanSharedPersist || reqOpcode == writeNoSnpFullCleanShPerSep || reqOpcode == writeUniqueFullCleanShPerSep || reqOpcode == writeBackFullCleanShPerSep || reqOpcode == writeCleanFullCleanShPerSep)begin // COMPILE-FIX: enum names, and "writeBackF    ullClean..." was split by spaces
    packer.pack_field_int(reqPGroupID,$bits(reqPGroupID));
  end
  else if(reqOpcode == stashOnceShared || reqOpcode == stashOnceUnique || reqOpcode == writeUniqueFullStash || reqOpcode == stashOnceSepShared || reqOpcode == stashOnceSepUnique )begin
    packer.pack_field_int(reqStashGroupID,$bits(reqStashGroupID));
  end
  else if(reqTagOp == Match || reqTagOp == Fetch)begin
    packer.pack_field_int(reqTagGroupID,$bits(reqTagGroupID));
  end
  else begin
    packer.pack_field_int({3'b0,reqLPID},$bits({3'b0,reqLPID}));
  end
  
  if(Excl == 1)begin
    packer.pack_field_int(Excl,$bits(Excl));
  end
  else if(reqOpcode inside{writeEvictFull,evict,writeBackFull,writeCleanFull}) begin 
    packer.pack_field_int(reqCAH,$bits(reqCAH));
  end 
  else begin
    packer.pack_field_int(SnoopMe,$bits(SnoopMe));
  end
  packer.pack_field_int(ExpCompAck,$bits(ExpCompAck));
  packer.pack_field_int(reqTagOp,$bits(reqTagOp));
  packer.pack_field_int(reqTraceTag,$bits(reqTraceTag));
  if(M != 0)begin
    packer.pack_field_int(reqMPAM,$bits(reqMPAM));
  end
  if(PB != 0)begin
    packer.pack_field_int(reqPBHA,$bits(reqPBHA));
  end
  if(E != 0)begin
    packer.pack_field_int(reqMECID,$bits(reqMECID));
  end
  if(R != 0)begin
    packer.pack_field_int(StreamID,$bits(StreamID));
  end
  if(S != 0)begin
    packer.pack_field_int(SecSID1,$bits(SecSID1));
  end
  if(Y != 0)begin
    packer.pack_field_int(reqRSVDC,$bits(reqRSVDC));
  end

// data
  packer.pack_field_int(dataQoS,$bits(dataQoS));
  packer.pack_field_int(dataTgtID,$bits(dataTgtID));
  packer.pack_field_int(dataSrcID,$bits(dataSrcID));
  packer.pack_field_int(dataTxnID,$bits(dataTxnID));
  packer.pack_field_int(HomeNID,$bits(HomeNID));

  //added

  if(PB != 0)begin
    // COMPILE-FIX: NodeID_Width -> NODEID_Width; "(expr)'b0" is not a literal, "(expr)'(1'b0)" is the sized cast
    packer.pack_field_int({(NODEID_Width - 5)'(1'b0),MismatchedMECID,dataPBHA},$bits({(NODEID_Width - 5)'(1'b0),MismatchedMECID,dataPBHA})); //d
  end
  
  packer.pack_field_int(dataOpcode,$bits(dataOpcode));
  packer.pack_field_int(dataRespErr,$bits(dataRespErr));
  packer.pack_field_int(dataResp,$bits(dataResp));
  packer.pack_field_int(DataSource,$bits(DataSource));
  packer.pack_field_int({5'b0,dataFwdState},$bits({5'b0,dataFwdState}));//d  COMPILE-FIX: missing ')'
  packer.pack_field_int(dataDataPull,$bits(dataDataPull));
  packer.pack_field_int(dataCBusy,$bits(dataCBusy));

  if (E != 0) begin
    packer.pack_field_int(dataMECID,$bits(dataMECID));
  end

  packer.pack_field_int({4'b0,dataDBID},$bits({4'b0,dataDBID})); // COMPILE-FIX: missing '}'
  packer.pack_field_int(CCID,$bits(CCID));
  packer.pack_field_int(DataID,$bits(DataID));
  packer.pack_field_int(dataCacheLineID,$bits(dataCacheLineID));
  packer.pack_field_int(dataTagOp,$bits(dataTagOp));
  packer.pack_field_int(Tag,$bits(Tag));//d
  packer.pack_field_int(TU,$bits(TU));//d

  packer.pack_field_int(dataTraceTag,$bits(dataTraceTag));

  if(dataOpcode inside{writeEvictFull,evict,writeBackFull,writeCleanFull}) begin 
    packer.pack_field_int(dataCAH, $bits(dataCAH));//d 
  end 
  
  packer.pack_field_int(NumDat, $bits(NumDat));
  packer.pack_field_int(Replicate, $bits(Replicate));

  if (Y != 0) begin
    packer.pack_field_int(dataRSVDC, $bits(dataRSVDC));
  end

  packer.pack_field_int(BE, $bits(BE));
  packer.pack_field(Data, $bits(Data));
  if (DataCheck_W != 0) begin
    packer.pack_field_int(DataCheck, $bits(DataCheck));
  end

  if (Poison_W != 0) begin
    packer.pack_field_int(Poison, $bits(Poison));
  end

  //response
  packer.pack_field_int(rspQoS,$bits(rspQoS));
  packer.pack_field_int(rspTgtID,$bits(rspTgtID));
  packer.pack_field_int(rspSrcID,$bits(rspSrcID));
  packer.pack_field_int(rspTxnID,$bits(rspTxnID));

  packer.pack_field_int(rspOpcode,$bits(rspOpcode));
  packer.pack_field_int(rspRespErr,$bits(rspRespErr));
  packer.pack_field_int(rspResp,$bits(rspResp));
  packer.pack_field_int(rspFwdState,$bits(rspFwdState));

  packer.pack_field_int({2'b0,rspDataPull},$bits({2'b0,rspDataPull}));

  packer.pack_field_int(rspCBusy, $bits(rspCBusy));
  packer.pack_field_int(rspDBID, $bits(rspDBID));

   if(rspOpcode == cleanSharedPersistSep || rspOpcode == cleanSharedPersist || rspOpcode == writeNoSnpFullCleanShPerSep || rspOpcode == writeUniqueFullCleanShPerSep || rspOpcode == writeBackFullCleanShPerSep || rspOpcode == writeCleanFullCleanShPerSep)begin // COMPILE-FIX: enum names
      packer.pack_field_int({4'b0,rspPGroupID},$bits({4'b0,rspPGroupID})); // COMPILE-FIX: missing ')'
  end
  else if(rspOpcode == stashOnceShared || rspOpcode == stashOnceUnique || rspOpcode == writeUniqueFullStash || rspOpcode == stashOnceSepShared || rspOpcode == stashOnceSepUnique )begin
      packer.pack_field_int({4'b0,rspStashGroupID},$bits({4'b0,rspStashGroupID})); 
 end
  else if(rspTagOp == Match |rspTagOp == Fetch)begin
      packer.pack_field_int({4'b0,rspTagGroupID},$bits({4'b0,rspTagGroupID})); // COMPILE-FIX: missing ')'
  end

  packer.pack_field_int(rspPCrdType, $bits(rspPCrdType));
  packer.pack_field_int(rspTagOp, $bits(rspTagOp));
  packer.pack_field_int(rspTraceTag, $bits(rspTraceTag));
  packer.pack_field_int(rspCacheLineID, $bits(rspCacheLineID));

/*
  //snoop
  packer.pack_field_int(snpQoS,$bits(snpQoS));
  packer.pack_field_int(snpSrcID,$bits(snpSrcID));
  packer.pack_field_int(snpTxnID,$bits(snpTxnID));
  packer.pack_field_int(FwdNID,$bits(FwdNID)); //d

  if(PB != 0)begin
    packer.pack_field_int({{(NODEID_Width-4)'b},snpPBHA},$bits({{(NODEID_Width-4)'b},snpPBHA}));
  end

  packer.pack_field_int(FwdTxnID,$bits(FwdTxnID));//d

  packer.pack_field_int({6'b0,snpStashLPIDValid,snpStashLPID},$bits({6'b0,snpStashLPIDValid,snpStashLPID}));

  packer.pack_field_int({4'b0,VMIDExt},$bits({4'b0,VMIDExt});

  packer.pack_field_int(snpOpcode, $bits(snpOpcode));

  packer.pack_field_int(snpAddr, $bits(snpAddr));

  packer.pack_field_int(snpPAS, $bits(snpPAS));
  packer.pack_field_int(DoNotGoToSD, $bits(DoNotGoToSD));
  packer.pack_field_int(RetToSrc, $bits(RetToSrc));
  packer.pack_field_int(snpTraceTag, $bits(snpTraceTag));

  if (M != 0) begin
    packer.pack_field_int(snpMPAM, $bits(snpMPAM));
  end

  if (E != 0) begin
    packer.pack_field_int(snpMECID, $bits(snpMECID));
  end
*/
  

endfunction
function chiRequestNodeTx :: new(string name="chiRequestNodeTx");
  super.new(name);
endfunction 
`endif 
