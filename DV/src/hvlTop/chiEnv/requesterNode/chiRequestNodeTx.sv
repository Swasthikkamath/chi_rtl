`ifndef CHIREQUESTNODETX_INCLUDED
`define CHIREQUESTNODETX_INCLUDED

class chiRequestNodeTx extends uvm_sequence_item;
  `uvm_object_utils(chiRequestNodeTx) 
  //define all the properties if needed use field macros for automation   
  extern function new(string name="chiRequestNodeTx");
  bit                             writeOrRead;
  int                             LPID; 
  int                             pas;
  bit[MAXGRANULESIZE-1:0]         data;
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

endclass

function chiRequestNodeTx :: new(string name="chiRequestNodeTx");
  super.new(name);
endfunction 
`endif 
