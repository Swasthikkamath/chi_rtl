`ifndef CHIGLOBALSPKG_INCLUDED
`define CHIGLOBALSPKG_INCLUDED

package chiGlobalsPkg;
  
  parameter int NUMOFREQUESTNODE=5; // OR HAVE DEFINE 
  
  parameter int NUMOFSUBORDINATENODE=3;

  parameter int numOfHni = 1;

  parameter int numOfHnf = 4;;

  parameter int numOfMn = 1;

  parameter int NUMOFHOMENODE =  numOfHni + numOfHnf + numOfMn;
  
  parameter int ADDRESSWIDTH = 48;
  
  parameter int MAXGRANULESIZE= 6;
  // SIM-FIX: MAXGRANULESIZE is log2 of the line size in bytes (6 -> 64 B), but it
  // was used as the line width in bits, so each cached line held 6 bits.
  parameter int CACHELINEWIDTH = (2**MAXGRANULESIZE)*8;

  parameter int numOfCyclesPerCreditRelease =2;
  parameter int NUM_RP_SNP = 2;
  // COMPILE-FIX: the names below are used by chiRequestNodeTx, the driver proxy
  // and the seq-item converter but were never declared. Values are the
  // chiInterface parameter defaults so they match the wires hdlTop builds today.
  parameter int NUM_RP_REQ = 1;
  localparam int REQ_RP_WIDTH = (NUM_RP_REQ <= 1) ? 1 : $clog2(NUM_RP_REQ);
  localparam int SNP_RP_WIDTH = (NUM_RP_SNP <= 1) ? 1 : $clog2(NUM_RP_SNP);
  parameter int NUMOFOUTSTANGTRANSACTION = 1024;
  parameter int NODEID_Width = 7; // Legal values 7 - 16
  parameter int ADDR_Width = 44; // Legal values 44 - 52
  parameter int DW = 128; // Data_Width Legal values - 128, 256, 512 
  parameter int DataCheck_W = 0; // 0 for zero or other value for DW/8
  parameter int Poison_W = 0; // 0 for zero or other value for DW/64

  parameter int NUM_OF_CREDIT = 15;

  parameter int M  = 0; // Legal values 0, 12, 15
  parameter int PB = 0; // Legal values 0, 4
  parameter int E  = 0; // Legal values 0, 16
  parameter int R  = 0; // Legal values 0, 16
  parameter bit S  = 0; // Legal values 0, 1
  parameter int Y  = 0; // Legal values 0, 4, 8, 12, 16, 24, 32

  // Use minimum width of 1 when the configured field width is 0
  localparam int MPAM_WIDTH   = (M  == 0) ? 1 : M;
  localparam int PBHA_WIDTH   = (PB == 0) ? 1 : PB;
  localparam int MECID_WIDTH  = (E  == 0) ? 1 : E;
  localparam int STREAM_WIDTH = (R  == 0) ? 1 : R;
  localparam int RSVDC_WIDTH  = (Y  == 0) ? 1 : Y;
  parameter int REQ_FLIT_WIDTH = 72 + NODEID_Width + NODEID_Width +NODEID_Width +ADDRESSWIDTH+ M + PB+ E+ Y;
  // DUT-CONNECT: the Issue H widths (IHI 0050H B13.9), the same arithmetic as
  // the RTL (chi_pkg rspFlitWidth/snpFlitWidth/datFlitWidth). They were
  // placeholders (128/256/128) and could not connect to the fabric.
  // With NODEID_Width 7, ADDRESSWIDTH 48, DW 128: RSP 71, SNP 98, DAT 240.
  parameter int RSP_FLIT_WIDTH = 57 + 2*NODEID_Width;
  parameter int SNP_FLIT_WIDTH = 39 + 2*NODEID_Width + (ADDRESSWIDTH-3) + M + E;
  parameter int DAT_FLIT_WIDTH = 70 + 3*NODEID_Width + E + DW + DW/8 + DW/32 + DW/128 + Y
                                 + ((DataCheck_W != 0) ? DW/8 : 0) + ((Poison_W != 0) ? DW/64 : 0);

  // COMPILE-FIX: TagOp values compared against in chiRequestNodeTx::do_pack
  // (Match on writes, Fetch on reads; both encode as 2'b11, as in rtl chi_pkg).
  parameter bit [1:0] Match = 2'b11;
  parameter bit [1:0] Fetch = 2'b11;

  localparam int DataCheck_Width = (DataCheck_W == 0)? 1: DW/8;
  localparam int Poison_Width = (Poison_W == 0)? 1: DW/64; 
  parameter numOfProcess = 10; 
  parameter int pageSize = 4;//interms of kb

  parameter int level = (ADDRESSWIDTH - ($clog2(pageSize * 1024)))/($clog2(((pageSize * 1024)/8)));
  
  parameter longint normalMemAddressMapStartingAddress=0;

  parameter longint normalMemAddressMapEndingAddress = ((1<<20)*numOfProcess)-1; // or simple use (2**20)-1
  
  parameter longint ioAddressMapStartingAddress = (1<<20)*numOfProcess; //better to specify in hex  //32bit 

  parameter longint ioAddressMapEndingAddress = ioAddressMapStartingAddress + ((1<<20)*numOfProcess)-1;

  parameter longint tlbAddressMapStartingAddress = ioAddressMapEndingAddress +1;

  parameter longint tlbAddressMapEndingAddress = ioAddressMapStartingAddress + ((normalMemAddressMapEndingAddress-normalMemAddressMapStartingAddress)+(ioAddressMapEndingAddress-ioAddressMapStartingAddress))*numOfProcess;
  
  parameter int BUFFER_DEPTH = 16;
  
  parameter int MAX_LCREDIT = 15;

  typedef enum bit[2:0]{
    secure,
    nonSecure,
    root,
    realm,
    systemAgent,
    nonSecureProtected
  }securityLevelEnum;
 
  typedef enum bit[3:0]{
    hyPervisorGuesOs=0,
    EL3 =4,
    guestOs =8,
    hypervisor =12 
  }exceptionLevelEnum;
  typedef enum bit[1:0]{
    RNF,
    RNI,
    RND
  }requestNodeTypeEnum;
  
  typedef enum bit{
    SNF,
    SNI
  } subordinateNodeTypeEnum;

  // DUT-CONNECT: the CHI type of every agent, by agent index. This one list
  // decides the RTL fabric's port counts and which port each agent is wired
  // to (chiFabricConfigPkg, hdlTop), and chiBaseTest copies it into each
  // agent config's type field. RN-F has a cache and is snooped; RN-I has no
  // cache and no snoop channel. SN-F is memory, SN-I is io. The first SNF
  // agent is the fabric's SN-F 0, where every HN-F sends its memory traffic.
  parameter requestNodeTypeEnum     RN_TYPE [NUMOFREQUESTNODE]     = '{RNF, RNF, RNF, RNF, RNI};
  parameter subordinateNodeTypeEnum SN_TYPE [NUMOFSUBORDINATENODE] = '{SNF, SNF, SNI};
 
  typedef enum bit[1:0]{
    HNF,
    HNI,
    MN
  }homeNodeTypeEnum;
  typedef enum int {
    FOUREKILOBYTES,
    SIXTEENKILOBYTES,
    SIXTYFOUREKILOBUTES,
    TWOMEGABYTES,
    THIRTYTWOMEGABYTES,
    FIVEHUNDREADTWELFMEGABYTES,
    ONEGIGABYTES,
    SIXTEENGIGABYTES,
    SIXTYFOUREGIGABYTES,
    FIVEHUNDREADTWELFGIGABYTES
  }cacheSizeEnum;

  // SIM-FIX: createCache divided the enum (FOUREKILOBYTES = 0, ...) as if it were
  // a byte count, which gave 0 sets. This returns the size it names, in bytes.
  function automatic longint cacheSizeInBytes(cacheSizeEnum size);
    case(size)
      FOUREKILOBYTES             : return longint'(4)   << 10;
      SIXTEENKILOBYTES           : return longint'(16)  << 10;
      SIXTYFOUREKILOBUTES        : return longint'(64)  << 10;
      TWOMEGABYTES               : return longint'(2)   << 20;
      THIRTYTWOMEGABYTES         : return longint'(32)  << 20;
      FIVEHUNDREADTWELFMEGABYTES : return longint'(512) << 20;
      ONEGIGABYTES               : return longint'(1)   << 30;
      SIXTEENGIGABYTES           : return longint'(16)  << 30;
      SIXTYFOUREGIGABYTES        : return longint'(64)  << 30;
      FIVEHUNDREADTWELFGIGABYTES : return longint'(512) << 30;
      default                    : return 0;
    endcase
  endfunction

  parameter longint MAIR = 64'h bb_88_4F_44_FF_08_04_00; 

  typedef struct packed {
    bit reserved1;
    bit[3:0]PBHA;
    bit[6:0]reserved2;
    bit DBM;
    bit [2:0]reserved3;
    bit NG;
    bit reserved4;
    bit SH;
    bit[1:0]reserved5;
    bit NS;
    bit[2:0]ATTRINDX; //is used to determine the memattr using mair register 
    bit TYPE;
    bit VALID;
  }tlbConfigStruct;

  typedef struct{
    bit[ADDRESSWIDTH-1:0]startAddress;
    bit[ADDRESSWIDTH-1:0]endAddress;
    tlbConfigStruct tlbConfigStructHandle;
    longint walkerLevelAddress[numOfProcess][longint][level];
  }addressRangeTlbInfoStruct;

  // 10  (50)

  typedef struct{
    bit[ADDRESSWIDTH-1:0] physicalAddress;
    homeNodeTypeEnum homeNodeTypeEnumHandle;
  }samConfigureStruct;

  typedef enum bit[2:0]{
        chiStateI=3'b000,
        chiStateUC=3'b001,
        chiStateUD=3'b010,
        chiStateSC=3'b011,
        chiStateSD=3'b100,
        chiStateUCE=3'b101,
        chiStateUDP=3'b110
  }chiStateEnum;

  typedef enum{
   txReq,
   txData,
   txResp,
   rxSnp,
   rxResp,
   rxData
  }channelNameEnum;

  typedef enum bit[6:0]{
    reqLcrdReturn,
    readShared,
    readClean,
    readOnce,
    readNoSnp,
    pcrdReturn,
    readUnique = 'h7,
    cleanShared,
    cleanInvalid,
    makeInvalid,
    cleanUnique,
    makeUnique,
    evict,
    cleanInvalidStorage,
    readNoSnpSep ='h 11,
    cleanSharedPersistSep = 'h 13,
    dvmOp,
    writeEvictFull,
    writeCleanFull ='h17,
    writeUniquePtl,
    writeUniqueFull,
    writeBackPtl,
    writeBackFull,
    writeNoSnpPtl,
    writeNoSnpFull,
    writeUniqueFullStash = 'h 20,
    writeUniquePtlStash,
    stashOnceShared,
    stashOnceUnique,
    readOnceCleanInvalid,
    readOnceMakeInvalid,
    readNotSharedDirty,
    cleanSharedPersist,
    atomicStoreAdd,
    atomicStoreClr,
    atomicStoreEor,
    atomicStoreSet,
    atomicStoreSmax,
    atomicStoreSmin,
    atomicStoreMax,
    atomicStoreMin,
    
    atomicLoadAdd,
    atomicLoadClr,
    atomicLoadEor,
    atomicLoadSet,
    atomicLoadSmax,
    atomicLoadSmin,
    atomicLoadMax,
    atomicLoadMin,

    atomicSwap,

    atomicCompare,

    prefetchTgt,

    makeReadUnique = 'h 41,
    writeEvictOrEvict,
    writeUniqueZero,
    writeNoSnpZero,
    stashOnceSepShared = 'h47,
    stashOnceSepUnique,
    readPreferUnique = 'h4c, // COMPILE-FIX: was 'hc, the same value as makeUnique
    cleanInvalidPopa,
    writeNoSnpDef,
    writeNoSnpFullCleanSh = 'h 50,
    writeNoSnpFullCleanInv,
    writeNoSnpFullCleanShPerSep,
    writeUniqueFullCleanSh = 'h54,
    writeUniqueFullCleanShPerSep = 'h56,
    writeUniqueFullCleanInvStrg, // COMPILE-FIX: was a 2nd writeNoSnpFullCleanInvStrg (0x57 per rtl chi_pkg)
    writeBackFullCleanSh,
    writeBackFullCleanInv,
    writeBackFullCleanShPerSep,
    writeBackFullCleanInvStrg,
    writeCleanFullCleanSh,
    writeCleanFullCleanShPerSep = 'h 5e,
    writeNoSnpPtlCleanSh = 'h60,
    writeNoSnpPtlCleanInv,
    writeNoSnpPtlCleanShPerSep,
    writeUniquePtlCleanSh = 'h64, // COMPILE-FIX: '64 is not a legal literal
    writeUniquePtlCleanShPerSep = 'h 66,
    writeNoSnpPtlCleanInvPopa = 'h70,
    writeNoSnpFullCleanInvPopa,
    writeNoSnpFullCleanInvStrg,
    writeBackFullCleanInvPopa = 'h 79 // COMPILE-FIX: trailing comma removed

  }reqOpcodeEnum;
  
  typedef enum bit[3:0]{
    compData = 4'h4
  }datOpcodeEnum;
  
  typedef enum bit[4:0]{
    readReceipt = 5'h8
  }rspOpcodeEnum;

  // COMPILE-FIX: snoop opcodes compared against in the driver proxy's
  // implementSnoop were never declared. Values per IHI 0050H (rtl chi_pkg).
  typedef enum bit[4:0]{
    snpLcrdReturn        = 'h00,
    snpShared            = 'h01,
    snpClean             = 'h02,
    snpOnce              = 'h03,
    snpNotSharedDirty    = 'h04,
    snpUniqueStash       = 'h05,
    snpMakeInvalidStash  = 'h06,
    snpUnique            = 'h07,
    snpCleanShared       = 'h08,
    snpCleanInvalid      = 'h09,
    snpMakeInvalid       = 'h0a,
    snpStashUnique       = 'h0b,
    snpStashShared       = 'h0c,
    snpDvmOp             = 'h0d,
    snpQuery             = 'h10,
    snpSharedFwd         = 'h11,
    snpCleanFwd          = 'h12,
    snpOnceFwd           = 'h13,
    snpNotSharedDirtyFwd = 'h14,
    snpPreferUnique      = 'h15,
    snpPreferUniqueFwd   = 'h16,
    snpUniqueFwd         = 'h17
  }snpOpcodeEnum;
  //typedef struct{ bit[M-1:0]sharedField1  ,bit[3:0]reqQos}chiStruct;
  // COMPILE-FIX: packed, so chiRequestNodeSeqItemConverter can bit-index it
  // (chiStructHandle[i]); an unpacked struct cannot be indexed.
  typedef struct packed{
    // ================= RX SNP =================

    bit [MECID_WIDTH-1:0]     snpMECID;
    bit [MPAM_WIDTH-1:0]      snpMPAM;

    bit                       snpTraceTag;
    bit                       RetToSrc;
    bit                       DoNotGoToSD;
    bit [2:0]                 snpPAS;

    bit [(ADDR_Width-3)-1:0]  snpAddr; // 41 to 49

    bit [4:0]                 snpOpcode;

    bit [7:0]                 VMIDExt; // {4’b0, VMIDExt[7:0]}

    // {6’b0, StashLPIDValid, StashLPID[4:0]}
    bit [4:0]                 snpStashLPID;
    bit                       snpStashLPIDValid;

    bit [11:0]                FwdTxnID;

    bit [3:0]                 snpPBHA; // {(NodeID_Width - 4)’0, PBHA[3:0]}

    bit [NODEID_Width-1:0]    FwdNID;
    bit [11:0]                snpTxnID;
    bit [NODEID_Width-1:0]    snpSrcID;
    bit [3:0]                 snpQoS;

    // ================= RX RSP =================

    bit [5:0]                 rxRspCacheLineID;
    bit                       rxRspTraceTag;
    bit [1:0]                 rxRspTagOp;
    bit [3:0]                 rxRspPCrdType;

    // Conditional fields for group rspTagGroupID, rspStashGroupID, and rspPGroupID
    reqOpcodeEnum             rxRspGroupIDOp;

    bit [11:0]                rxRspDBID;
    bit [2:0]                 rxRspCBusy;
    bit                       rxRspDataPull; // {2'b0, DataPull}
    bit [2:0]                 rxRspFwdState;
    bit [2:0]                 rxRspResp;
    bit [1:0]                 rxRspRespErr;
    bit [4:0]                 rxRspOpcode;
    bit [11:0]                rxRspTxnID;
    bit [NODEID_Width-1:0]    rxRspSrcID;
    bit [NODEID_Width-1:0]    rxRspTgtID;
    bit [3:0]                 rxRspQoS;



    // ================= RX DATA ================

    // Conditional optional fields
    int                       rxPoisonOp;
    int                       rxDataCheckOp;

    bit [DW-1:0]              rxData;
    bit [DW/8-1:0]            rxBE;

    int                       rxDataRSVDCOp;

    bit                       rxReplicate;
    bit [1:0]                 rxNumDat;

    reqOpcodeEnum             rxDataCAHOp;

    bit                       rxDataTraceTag;
    bit [DW/128-1:0]          rxTU;
    bit [DW/32-1:0]           rxTag;
    bit [1:0]                 rxDataTagOp;
    bit [5:0]                 rxdataCacheLineID;
    bit [1:0]                 rxDataID;
    bit [1:0]                 rxCCID;
    bit [11:0]                rxDataDBID; //{4’b0, DBID[11:0]}

    int                       rxDataMECIDOp;

    bit [2:0]                 rxDataCBusy;
    bit                       rxDataDataPull;
    bit [2:0]                 rxDataFwdState; //{5’b0,FwdState[2:0]}
    bit [7:0]                 rxDataSource;
    bit [2:0]                 rxDataResp;
    bit [1:0]                 rxDataRespErr;
    bit [3:0]                 rxDataOpcode;

    int                       rxDataPBHAOp;

    bit [NODEID_Width-1:0]    rxHomeNID;
    bit [11:0]                rxDataTxnID;
    bit [NODEID_Width-1:0]    rxDataSrcID;
    bit [NODEID_Width-1:0]    rxDataTgtID;
    bit [3:0]                 rxDataQoS;



    // ================= TX RSP =================

    bit [5:0]                 txRspCacheLineID;
    bit                       txRspTraceTag;
    bit [1:0]                 txRspTagOp;
    bit [3:0]                 txRspPCrdType;

    // Conditional fields for group rspTagGroupID, rspStashGroupID, and rspPGroupID
    reqOpcodeEnum             txRspGroupIDOp;

    bit [11:0]                txRspDBID;
    bit [2:0]                 txRspCBusy;
    bit                       txRspDataPull; // {2'b0, DataPull}
    bit [2:0]                 txRspFwdState;
    bit [2:0]                 txRspResp;
    bit [1:0]                 txRspRespErr;
    bit [4:0]                 txRspOpcode;
    bit [11:0]                txRspTxnID;
    bit [NODEID_Width-1:0]    txRspSrcID;
    bit [NODEID_Width-1:0]    txRspTgtID;
    bit [3:0]                 txRspQoS;



    // ================= TX DATA ================

    // Conditional optional fields
    int                       txPoisonOp;
    int                       txDataCheckOp;

    bit [DW-1:0]              txData;
    bit [DW/8-1:0]            txBE;

    int                       txDataRSVDCOp;

    bit                       txReplicate;
    bit [1:0]                 txNumDat;

    reqOpcodeEnum             txDataCAHOp;

    bit                       txDataTraceTag;
    bit [DW/128-1:0]          txTU;
    bit [DW/32-1:0]           txTag;
    bit [1:0]                 txDataTagOp;
    bit [5:0]                 txdataCacheLineID;
    bit [1:0]                 txDataID;
    bit [1:0]                 txCCID;
    bit [11:0]                txDataDBID; //{4’b0, DBID[11:0]}

    int                       txDataMECIDOp;

    bit [2:0]                 txDataCBusy;
    bit                       txDataDataPull;
    bit [2:0]                 txDataFwdState; //{5’b0,FwdState[2:0]}
    bit [7:0]                 txDataSource;
    bit [2:0]                 txDataResp;
    bit [1:0]                 txDataRespErr;
    bit [3:0]                 txDataOpcode;

    int                       txDataPBHAOp;

    bit [NODEID_Width-1:0]    txHomeNID;
    bit [11:0]                txDataTxnID;
    bit [NODEID_Width-1:0]    txDataSrcID;
    bit [NODEID_Width-1:0]    txDataTgtID;
    bit [3:0]                 txDataQoS;


    // ================= TX REQ =================

    // Conditional optional fields
    int                       reqRSVDCOp;
    int                       secSID1Op;
    int                       streamIDOp;
    int                       reqMECIDOp;
    int                       reqPBHAOp;
    int                       reqMPAMOp;
    
    bit                       reqTraceTag;
    bit [1:0]                 reqTagOp;
    bit                       ExpCompAck;

    // Conditional fields for SnoopMe, reqCAH and Excl
    reqOpcodeEnum             reqSnoopmeCahOp;
    bit                       exclOp;

    // Conditional fields for group reqLPID, reqTagGroupID, reqStashGroupID, and reqPGroupID
    reqOpcodeEnum             reqGroupIDOp;

    bit                       SnpAttr;
    bit [3:0]                 MemAttr;
    bit [3:0]                 reqPCrdType;
    bit [1:0]                 Order;
    bit                       AllowRetry;
    bit                       LikelyShared;
    bit [2:0]                 reqPAS;
    bit [ADDR_Width-1:0]      reqAddr;

    // Conditional fields for reqSize and NumReq
    bit                       reqMultiReqOp;

    bit                       MultiReq;
    reqOpcodeEnum             reqOpcode;

    bit [4:0]                 reqStashLPID;
    bit                       reqStashLPIDValid;


    // Conditional Endian, PrefetchTgtHint, Deep, StashNIDValid
    reqOpcodeEnum             reqConditionalOp;

    bit [NODEID_Width-1:0]    reqStashNID;
    bit [11:0]                reqTxnID;
    bit [NODEID_Width-1:0]    reqSrcID;
    bit [NODEID_Width-1:0]    reqTgtID;
    bit [3:0]                 reqQoS;

    // ================= LINK LAYER =================
    // COMPILE-FIX: the driver BFM and the driver proxy read and write these
    // members, but chiStruct did not have them.
    bit [NUM_RP_REQ-1:0]      TXREQLCRDV;
    bit                       TXREQLCRDSHV;
    bit [REQ_RP_WIDTH-1:0]    TXREQFLITRP;
    bit                       TXREQSHAREDCRD;
    bit [REQ_FLIT_WIDTH-1:0]  TXREQFLIT;
    bit                       TXDATALCRDV;
    bit [DAT_FLIT_WIDTH-1:0]  TXDATAFLIT;
    bit                       TXRESPLCRDV;
    bit [RSP_FLIT_WIDTH-1:0]  TXRSPFLIT;
    bit [SNP_RP_WIDTH-1:0]    rxSnpFlitRp;
    bit                       rxSnpSharedCrd;
    bit [SNP_FLIT_WIDTH-1:0]  rxSnpFlit;
    bit [DAT_FLIT_WIDTH-1:0]  rxDataFlit;
    bit [RSP_FLIT_WIDTH-1:0]  rxRespFlit;
    bit [REQ_FLIT_WIDTH-1:0]  rxReqFlit;

  }chiStruct;
  

  typedef enum{
    write,
    read,
    atomic,
    stash,
    dvm,
    cmo
  }transTypeEnum;
  typedef struct{bit compile;}chiCfgStruct;

endpackage 

`endif

