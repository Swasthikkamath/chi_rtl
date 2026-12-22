`ifndef CHIREQUESTNODEDRIVERPROXY_INCLUDED
`define CHIREQUESTNODEDRIVERPROXY_INCLUDED 

class chiRequestNodeDriverProxy extends uvm_driver#(chiRequestNodeTx);
  `uvm_component_utils(chiRequestNodeDriverProxy)

  virtual chiRequestNodeDriverBfm chiRequestNodeDriverBfmHandle;

  longint tgtIdQueue[homeNodeTypeEnum][][$]; // SIM-FIX: not static; every RN has its own SAM, and a shared copy held only the last RN's addresses
  longint typeBasedAddressPartition[homeNodeTypeEnum][$];
  int numOfAddress[homeNodeTypeEnum];
  int numOfAddressPerType[homeNodeTypeEnum][numOfHnf];
  chiRequestNodeAgentConfig chiRequestNodeAgentConfigHandle;
  chiRequestNodeLocalProcessor chiRequestNodeLocalProcessorHandle[]; 
  semaphore chiTxDatChannelSemaphore,chiRxDatChannelSemaphore,chiTxRespChannelSemaphore,chiTxReqChannelSemaphore;
  semaphore chiRxRespChannelSemaphore;
  semaphore chiRxSnpChannelSemaphore; // COMPILE-FIX: created in build_phase and used by the snoop thread, never declared
  uvm_tlm_fifo #(chiRequestNodeTx) chiRequestNodeTxDataBuffer;
  int creditCountForOutboundLink[channelNameEnum];
  bit[1:0] writeThrough;
  bit evict;

  bit[CACHELINEWIDTH-1:0] evictionData; // SIM-FIX: a full cache line (was 6 bits)
  bit[ADDRESSWIDTH-1:0]evictionAddress;
  bit writeAllocate;
  bit innerWriteAllocate;
  bit readAllocateOnMiss;
  bit needAuthority;
  int missedWay; // COMPILE-FIX: was bit[$clog2(cfg...dataNumOfWays)-1:0], a non-constant width (the local processor takes it as int)
  process rxDataLcrdDistribution;
  process rxRespThread;
  process txReqLcrdThread,txRespLcrdThread,txDataLcrdThread;
  process respLcrdDistribution;
  process snpLcrdDistribution;
  process rxSnpThread;
  chiStateEnum snpDirectory[int][int][longint]; // COMPILE-FIX: [set][tag] named no type; set is an int and tag a longint in updateSnpDirectory
  chiRequestNodeTx chiRespQueue[$]; 
  bit creditReserve[channelNameEnum][NUM_RP_SNP][int]; //can use if is_exist to determine credit is given or not 
  typedef uvm_tlm_fifo#(int) reserveFifoType; //can hold upto 15 credits we need something blocking as process aint workign 

  reserveFifoType txReqFifo[NUM_RP_REQ];

  reserveFifoType rxSnpFifo[NUM_RP_SNP];

  reserveFifoType rxDataFifo,rxRespFifo,txDataFifo,txRespFifo;

  extern function new(string name="chiRequestNodeDriverProxy",uvm_component parent=null);
  extern virtual function void build_phase(uvm_phase phase);
  extern virtual task run_phase(uvm_phase phase);
  extern virtual function int  applyRnSam(longint physicalAddress,homeNodeTypeEnum homeNodeTypeEnumHandle);
  // COMPILE-FIX: prototype now matches the definition (it lacked "address"), and
  // the flags default to 0 because every call leaves some of them out.
  extern virtual function void constructSequenceItemHandle(chiRequestNodeTx chiRequestNodeTxHandle,longint address,bit evict=0,bit needAuthority=0,bit writeMiss=0,bit[1:0] writeThrough=0); 
  extern virtual function bit checkForCreditReserve(channelNameEnum channelNameEnumHandle);
  extern virtual function bit checkForCreditAvailability(channelNameEnum channelNameEnumHandle);
  extern virtual function void updateSnpDirectory(chiRequestNodeTx chiRequestNodeTxHandle,chiStateEnum chiStateEnumHandle,longint physicalAddress);
  extern virtual task implementSnoop(chiRequestNodeTx chiRequestNodeTxHandle); // COMPILE-FIX: task, not function: it waits on a process and a semaphore and calls a BFM task
endclass

task chiRequestNodeDriverProxy::implementSnoop(chiRequestNodeTx chiRequestNodeTxHandle); // COMPILE-FIX: class scope was missing; task (see prototype)
  bit allInvalid=1;
  bit[NODEID_Width-1:0]src,tgt; //with respect to resp from rn to tgt 
  bit[NODEID_Width-1:0]fwdSrc,fwdTgt,fwdTxnId;
  bit[NODEID_Width-1:0]homeNodeId; // COMPILE-FIX: [NODEID_Width] is not a legal packed dimension
  bit dataResp;
  bit hasDirty;
  chiStateEnum chiStateEnumHandle;
  chiRequestNodeTx chiRequestNodeTxHandle1,chiRequestNodeTxHandle2;
  bit dirtyRespToHn;
  chiStateEnum lpidStates[$];
  int lpidIndexQueue[$];
  int lpidDirtyIndex[$];
  chiStruct chiStructHandle; // COMPILE-FIX: used below, never declared
  chiRequestNodeTxHandle1 = chiRequestNodeTx :: type_id :: create("fwd tx");
  chiRequestNodeTxHandle2 = chiRequestNodeTx :: type_id :: create("resp tx" );

  foreach(chiRequestNodeLocalProcessorHandle[i]) begin 
     lpidStates.push_back(chiRequestNodeLocalProcessorHandle[i].getCacheState(chiRequestNodeTxHandle.snpAddr)) ;
  end 

  foreach(chiRequestNodeLocalProcessorHandle[i]) begin 
    if(!(chiRequestNodeLocalProcessorHandle[i].getCacheState(chiRequestNodeTxHandle.snpAddr) == chiStateI)) begin 
      allInvalid =0;
    end
    if(chiRequestNodeLocalProcessorHandle[i].getCacheState(chiRequestNodeTxHandle.snpAddr) inside {chiStateSD,chiStateUD,chiStateSC,chiStateUC} ) begin 
      if(chiRequestNodeTxHandle.RetToSrc) begin // COMPILE-FIX: field is RetToSrc 
        hasDirty=1;
      end
      else if(chiRequestNodeLocalProcessorHandle[i].getCacheState(chiRequestNodeTxHandle.snpAddr) inside {chiStateSD,chiStateUD})begin 
        hasDirty=1;
      end 
    end 
  end 


  if(chiRequestNodeTxHandle.snpOpcode inside {snpSharedFwd,snpCleanFwd,snpOnceFwd,snpNotSharedDirtyFwd,snpPreferUniqueFwd,snpUniqueFwd}) begin // COMPILE-FIX: snpPrefereUniqueFwd -> snpPreferUniqueFwd 
    fwdSrc = chiRequestNodeAgentConfigHandle.rnNodeId;
    fwdTgt = chiRequestNodeTxHandle.FwdNID;
    fwdTxnId = chiRequestNodeTxHandle.FwdTxnID; // COMPILE-FIX: field is FwdTxnID
    homeNodeId =  chiRequestNodeTxHandle.snpSrcID;
    
  end 
  else begin 
    src = chiRequestNodeAgentConfigHandle.rnNodeId;
    tgt = chiRequestNodeTxHandle.snpSrcID; // COMPILE-FIX: field is snpSrcID
  end
 
  if(hasDirty)begin 
    dataResp =1;
  end 

  if(allInvalid) begin 
    if(creditReserve[txResp][0].exists(0)==0) begin 
       txRespLcrdThread.await();
    end 
    chiRequestNodeTxHandle.rspResp = 0; // COMPILE-FIX: chiRequestNodeTx has no snpResp; the snoop response goes out in the RSP flit
    chiRequestNodeTxHandle.rspOpcode =1; // SIM-FIX: was snpOpcode; this is the SnpResp (RSP opcode 0x1) sent below as an RSP flit
     
                     //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
    chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
    creditReserve[txResp][0].delete(0);
    if(txRespLcrdThread.status == process::SUSPENDED) begin 
      txRespLcrdThread.resume();
    end 
    chiTxRespChannelSemaphore.get(1);
    chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
    chiTxRespChannelSemaphore.put(1);
  end 


  lpidIndexQueue =  lpidStates.find_index with(item inside {chiStateSD,chiStateSC,chiStateUD,chiStateUC});
  lpidDirtyIndex = lpidStates.find_index with(item inside {chiStateUD,chiStateSD});

  std::randomize(dirtyRespToHn);

  if(chiRequestNodeTxHandle.snpOpcode inside {snpSharedFwd,snpShared}) begin
    if(dataResp ==1) begin 
      if(lpidDirtyIndex.size()>0) begin 
        if(dirtyRespToHn ==1 ) begin //pd to hn not original requester  
          chiRequestNodeTxHandle1.dataResp=1;
          chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
          chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
          chiRequestNodeTxHandle2.dataResp= 5;
          chiRequestNodeTxHandle2.dataFwdState =1;
          chiRequestNodeTxHandle2.dataOpcode = 1;//snprespdata;
          chiRequestNodeTxHandle2.data = chiRequestNodeTxHandle1.data;
        end 
        else begin 
          chiRequestNodeTxHandle1.dataResp=5;
          chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
          chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
          chiRequestNodeTxHandle2.dataResp= 1;
          chiRequestNodeTxHandle2.dataFwdState =1;
          chiRequestNodeTxHandle2.dataOpcode = 1;//snprespdata;
          chiRequestNodeTxHandle2.data = chiRequestNodeTxHandle1.data;
        end 
      end 
      else begin 
        chiRequestNodeTxHandle1.dataResp=1;
        chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
        chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
        chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
        chiRequestNodeTxHandle2.dataResp= 1;
        chiRequestNodeTxHandle2.dataFwdState = 1; 
        chiRequestNodeTxHandle2.dataOpcode = 1;//snprespdata;
        chiRequestNodeTxHandle2.data = chiRequestNodeTxHandle1.data;
      end 
    end 
    else begin 
      chiRequestNodeTxHandle1.dataResp=1;
      chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
      chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
      chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
      chiRequestNodeTxHandle2.rspResp=1;
      chiRequestNodeTxHandle2.rspFwdState = 1;
      chiRequestNodeTxHandle2.rspOpcode = 1;
    end 
  end 

  if(chiRequestNodeTxHandle.snpOpcode inside {snpCleanFwd,snpClean,snpNotSharedDirtyFwd,snpNotSharedDirty}) begin
    if(dataResp ==1) begin 
      if(lpidDirtyIndex.size()>0) begin 
        if(dirtyRespToHn ==1) begin //pd to hn not original requester  
          chiRequestNodeTxHandle1.dataResp=1;
          chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
          chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
          chiRequestNodeTxHandle2.dataResp= 5; 
          chiRequestNodeTxHandle2.dataFwdState =1;
          chiRequestNodeTxHandle2.dataOpcode = 1;//snprespdata;
          chiRequestNodeTxHandle2.data = chiRequestNodeTxHandle1.data;
        end 
        else begin 
          chiRequestNodeTxHandle1.dataResp=1;
          chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
          chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSD);
          chiRequestNodeTxHandle2.dataResp= 1;
          chiRequestNodeTxHandle2.dataFwdState =1;
          chiRequestNodeTxHandle2.dataOpcode = 1;//snprespdata;
          chiRequestNodeTxHandle2.data = chiRequestNodeTxHandle1.data;
        end 
      end 
      else begin 
        chiRequestNodeTxHandle1.dataResp=1;
        chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
        chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
        chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
        chiRequestNodeTxHandle2.dataResp= 1;
        chiRequestNodeTxHandle2.dataFwdState = 1; 
        chiRequestNodeTxHandle2.dataOpcode = 1;//snprespdata;
        chiRequestNodeTxHandle2.data = chiRequestNodeTxHandle1.data;
      end 
    end 
    else begin 
      chiRequestNodeTxHandle1.dataResp=1;
      chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
      chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
      chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
      chiRequestNodeTxHandle2.rspResp=1;
      chiRequestNodeTxHandle2.rspFwdState = 1;
      chiRequestNodeTxHandle2.rspOpcode = 1;
    end 
  end 

  if(chiRequestNodeTxHandle.snpOpcode inside {snpOnceFwd,snpOnce}) begin 
      chiRequestNodeTxHandle1.dataResp=2;
      chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
      chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
    chiRequestNodeTxHandle2.rspResp= chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].getCacheState(chiRequestNodeTxHandle.snpAddr);
      chiRequestNodeTxHandle2.rspFwdState = 2;
      chiRequestNodeTxHandle2.rspOpcode = 1;        
  end 

  if(chiRequestNodeTxHandle.snpOpcode inside {snpUniqueFwd,snpUnique}) begin // COMPILE-FIX: snpUNiqueFwd -> snpUniqueFwd
    if(chiRequestNodeTxHandle.snpOpcode == snpUniqueFwd) begin 
      if(lpidDirtyIndex.size()>0) begin 
          chiRequestNodeTxHandle1.dataResp=6;
          chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
          chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
          chiRequestNodeTxHandle2.rspResp= 0;
          chiRequestNodeTxHandle2.rspFwdState =1;
          chiRequestNodeTxHandle2.rspOpcode = 1;//snprespdata;
      end 
      else begin 
        chiRequestNodeTxHandle1.dataResp=2;
        chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
        chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
        chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
        //chiRequestNodeTxHandle2.rspResp= ; // COMPILE-FIX: right-hand side was left empty; fill it in
        chiRequestNodeTxHandle2.rspFwdState = 1; 
        chiRequestNodeTxHandle2.rspOpcode = 1;//snprespdata;
      end 
    end 
    else begin 
      chiRequestNodeTxHandle2.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
      chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
      //chiRequestNodeTxHandle2.rspResp=; // take satte from lpid directly   COMPILE-FIX: right-hand side was left empty; fill it in
      chiRequestNodeTxHandle2.rspFwdState = 1;
      chiRequestNodeTxHandle2.rspOpcode = 1;
    end 
  end 

  if(chiRequestNodeTxHandle.snpOpcode inside {snpCleanShared}) begin 
    if(lpidDirtyIndex.size()>0) begin 
      chiRequestNodeTxHandle2.dataOpcode =1;
      chiRequestNodeTxHandle2.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
      if(chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].getCacheState(chiRequestNodeTxHandle.snpAddr) == chiStateSD) begin // SIM-FIX: ")" was misplaced; it passed (snpAddr == chiStateSD) as the address 
        chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSC);
        chiRequestNodeTxHandle1.dataResp=5;
      end 
      else begin
       chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateUC);
        chiRequestNodeTxHandle1.dataResp=6;
      end 
     
    end
    else begin 
      chiRequestNodeTxHandle2.rspResp=0;
      chiRequestNodeTxHandle2.rspOpcode = 1;
    end 
  end 
 
  if(chiRequestNodeTxHandle.snpOpcode inside {snpCleanInvalid}) begin
    if(lpidIndexQueue.size()>0) begin 
      if(lpidDirtyIndex.size()>0) begin 
        //chiRequestNodeTxHandle2.dataResp=; // look at state and update    COMPILE-FIX: right-hand side was left empty; fill it in
        chiRequestNodeTxHandle2.dataOpcode = 'h 6; // fwded opcode 
        chiRequestNodeTxHandle2.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
      end 
      else begin 
        chiRequestNodeTxHandle1.rspResp=0;
        chiRequestNodeTxHandle1.rspOpcode = 1;
      end 
      foreach(lpidIndexQueue[i]) begin 
        chiRequestNodeLocalProcessorHandle[lpidIndexQueue[i]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateI);
      end 
     end 
  end 
  
  if(chiRequestNodeTxHandle.snpOpcode inside {snpCleanInvalid}) begin
    if(lpidIndexQueue.size()>0) begin 
      chiRequestNodeTxHandle1.rspResp=0;
      chiRequestNodeTxHandle1.rspOpcode = 1;

      foreach(lpidIndexQueue[i]) begin 
        chiRequestNodeLocalProcessorHandle[lpidIndexQueue[i]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateI);
      end 
     end 
  end 



endtask 
function void chiRequestNodeDriverProxy :: updateSnpDirectory(chiRequestNodeTx chiRequestNodeTxHandle,chiStateEnum chiStateEnumHandle,longint physicalAddress);
  // COMPILE-FIX: copied from the local processor; here dataCache and the LP config
  // belong to the transaction's local processor (LPID), so they are indexed by it.
  int minIndex = chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[chiRequestNodeTxHandle.LPID].dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($size(chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].dataCache[0],1))-1;
  int tagStartingIndex = setEndingIndex +1;
  int tagEndingIndex = (2**(chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[chiRequestNodeTxHandle.LPID].dataCacheGranuleSize))-1;
  int set;
  longint tag;
  int setIndexCounter;
  int tagIndexCounter;
  int dirtyValidCounter;
  int validCounter;
  int way;
  int evictionWay;
  bit innerWriteAllocate;
  for(int i=setStartingIndex;i<= setEndingIndex;i++,setIndexCounter++) begin 
    set[setIndexCounter] = physicalAddress[i];
  end 
  for(int i=tagStartingIndex ;i <= tagEndingIndex ;i++,tagIndexCounter++)begin 
     tag[tagIndexCounter] = physicalAddress[i];
  end 
  snpDirectory[chiRequestNodeTxHandle.LPID][set][tag] = chiStateEnumHandle;
endfunction 

function bit chiRequestNodeDriverProxy :: checkForCreditAvailability(channelNameEnum channelNameEnumHandle); //use for req and resp 
  /*for(int i=0; i< 15;i++)begin  //0th index checked for all rp's to provide fair chance for all resource plane 
    for(int j=0;j<NUM_RP_SNP;j++) begin 
        // COMPILE-FIX (sim): was [..][i].exists(j). The middle dimension is the resource
        // plane, size NUM_RP_SNP, so i up to 14 indexed out of bounds; every other
        // access in this file is [channel][rp=j].exists(credit=i).
        if(creditReserve[channelNameEnumHandle][j].exists(i)==0) begin
          continue;
        end 
        else begin 
          return 1;
        end 
    end 
  end 
  return 0; // COMPILE-FIX: missing ';'
*/
  if(channelNameEnumHandle == txReq || channelNameEnumHandle == rxSnp) begin
      if(channelNameEnumHandle == txReq) begin 
        for(int resourcePlane =0;resourcePlane < NUM_RP_REQ;resourcePlane++) begin 
          if(txReqFifo[resourcePlane].used()>0) begin 
            return 1;
          end 
        end 
      end 
      else if(channelNameEnumHandle == rxSnp) begin 
        for(int resourcePlane =0;resourcePlane < NUM_RP_SNP;resourcePlane++) begin
          if(rxSnpFifo[resourcePlane].used>0)begin
            return 1;
          end 
        end 
      end 
  end 
  else begin
    if(channelNameEnumHandle == txData) begin 
      if(txDataFifo.used()>0) begin 
        return 1;
      end 
    end 
    else if (channelNameEnumHandle == txResp) begin 
      if(txRespFifo.used()>0) begin
        return 1;
      end 
    end 
    else if (channelNameEnumHandle == rxData) begin 
      if(rxDataFifo.used()>0) begin
        return 1;
      end 
    end 
    else if (channelNameEnumHandle == rxResp) begin
      if(rxDataFifo.used()>0) begin
        return 1;
      end 
    end 
  end 

  return 0;
endfunction 

function bit chiRequestNodeDriverProxy::checkForCreditReserve(channelNameEnum channelNameEnumHandle);
  if(channelNameEnumHandle == txReq || channelNameEnumHandle == rxSnp) begin
      if(channelNameEnumHandle == txReq) begin
        int counter;
        for(int resourcePlane =0;resourcePlane < NUM_RP_REQ;resourcePlane++) begin 
          if(txReqFifo[resourcePlane].used()== NUM_OF_CREDIT) begin 
            counter++;
          end 
        end 
        if(counter==NUM_RP_REQ) begin 
          return 0;
        end 
      end 
      else if(channelNameEnumHandle == rxSnp) begin 
        int count;
        for(int resourcePlane =0;resourcePlane < NUM_RP_SNP;resourcePlane++) begin
          if(rxSnpFifo[resourcePlane].used() == NUM_OF_CREDIT)begin
            count++;
          end 
        end 
        if(count == NUM_RP_SNP) begin 
          return 0;
        end 
      end 
  end 
  else begin
    if(channelNameEnumHandle == txData) begin 
      if(txDataFifo.used() ==  NUM_OF_CREDIT) begin 
        return 0;
      end 
    end 
    else if (channelNameEnumHandle == txResp) begin 
      if(txRespFifo.used()==  NUM_OF_CREDIT) begin
        return 0;
      end 
    end 
    else if (channelNameEnumHandle == rxData) begin 
      if(rxDataFifo.used()==  NUM_OF_CREDIT) begin
        return 0;
      end 
    end 
    else if (channelNameEnumHandle == rxResp) begin
      if(rxRespFifo.used() ==NUM_OF_CREDIT) begin
        return 0;
      end 
    end 
  end 


  return 1; // COMPILE-FIX: missing ';'
endfunction 

function void chiRequestNodeDriverProxy :: constructSequenceItemHandle(chiRequestNodeTx chiRequestNodeTxHandle,longint address,bit evict,bit needAuthority,bit writeMiss,bit[1:0] writeThrough); 
  bit deviceOrNormal;
  int startingIndex;
  int endingIndex;
  startingIndex = $clog2((pageSize * 1024));
  
  /*foreach(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i]) begin 
    
    if(address[startingIndex +:(ADDRESSWIDTH-$clog2((pageSize * 1024)))] == chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].physicalAddress[startingIndex +:(ADDRESSWIDTH-$clog2((pageSize * 1024)))]) begin // COMPILE-FIX: missing ')'
      // COMPILE-FIX: was chiRequestNodeAgentConfigHandle[requester]...[count-1]; the
      // config is not an array and requester/count do not exist here (copied from
      // chiBaseTest). [i] is the SAM entry that just matched.
      if(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].homeNodeTypeEnumHandle == HNF) begin 
         deviceOrNormal =0;
      end 
      else begin
        deviceOrNormal =1;
      end 
    end 
  end */
  if(address < normalMemAddressMapEndingAddress) begin 
    deviceOrNormal =0;
  end 
  else begin
    deviceOrNormal=1;
  end 
  if(evict ==1) begin 
    // COMPILE-FIX (name): the argument "evict" hides the opcode label evict here,
    // so the list held the flag's value; chiGlobalsPkg::evict names the opcode.
    std::randomize(chiRequestNodeTxHandle.reqOpcode) with {chiRequestNodeTxHandle.reqOpcode inside {writeEvictFull,chiGlobalsPkg::evict,writeBackFull,writeCleanFull};}; //ptl will add later 
    if(writeThrough inside {0,1}) begin 
      chiRequestNodeTxHandle.MemAttr[0] =1;
    end
    chiRequestNodeTxHandle.data = evictionData; // COMPILE-FIX: chiRequestNodeTx has no txData; data has evictionData's type
    if(writeAllocate == 1) begin
      chiRequestNodeTxHandle.MemAttr[3:2] = '1;
    end 
    else begin 
      chiRequestNodeTxHandle.MemAttr[2]=1;
    end 

    if(deviceOrNormal ==0 ) begin 
      chiRequestNodeTxHandle.MemAttr[1] =1;
    end 
  end 
  else if(needAuthority || writeMiss) begin 
    chiStateEnum chiStateEnumHandle;
    chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].getCacheState(address); // COMPILE-FIX: the handle is an array; index by the tx's LPID
    if(chiStateEnumHandle inside {chiStateSD,chiStateSC}) begin 
      std::randomize(chiRequestNodeTxHandle.reqOpcode) with {chiRequestNodeTxHandle.reqOpcode inside {readUnique,cleanUnique,makeUnique};};
    end 
    if(chiStateEnumHandle inside {chiStateI}) begin 
      if(innerWriteAllocate==1)
        std::randomize(chiRequestNodeTxHandle.reqOpcode) with {chiRequestNodeTxHandle.reqOpcode inside {readUnique};};
      else 
        std::randomize(chiRequestNodeTxHandle.reqOpcode) with {chiRequestNodeTxHandle.reqOpcode inside {readOnce};};
    end 

    if(writeThrough inside {0,1}) begin 
      chiRequestNodeTxHandle.MemAttr[0] =1;
    end

    if(readAllocateOnMiss == 1) begin
      chiRequestNodeTxHandle.MemAttr[3:2] = '1;
    end 
    else begin 
      chiRequestNodeTxHandle.MemAttr[2]=1;
    end 

    if(deviceOrNormal ==0 ) begin 
      chiRequestNodeTxHandle.MemAttr[1] =1;
    end 
  end  
  else begin 
    std::randomize(chiRequestNodeTxHandle.reqOpcode) with {chiRequestNodeTxHandle.reqOpcode inside {writeThrough};};
    if(writeThrough inside {0,1}) begin 
      chiRequestNodeTxHandle.MemAttr[0] =1;
    end

    if(writeAllocate == 1) begin
      chiRequestNodeTxHandle.MemAttr[3:2] = '1;
    end 
    else begin 
      chiRequestNodeTxHandle.MemAttr[2]=1;
    end 

    if(deviceOrNormal ==0 ) begin 
      chiRequestNodeTxHandle.MemAttr[1] =1;
    end 
  end 
endfunction 


function int chiRequestNodeDriverProxy :: applyRnSam(longint physicalAddress,homeNodeTypeEnum homeNodeTypeEnumHandle);
  int piece;
  int page;
  int intermediate;
  int hnNumber;

  piece = physicalAddress / (2**(MAXGRANULESIZE));
  page = piece /(pageSize*1024);
  intermediate = piece ^ page;
  if(homeNodeTypeEnumHandle == HNF)
    hnNumber = intermediate % numOfHnf;
  else 
    hnNumber =0;
  
  return chiRequestNodeAgentConfigHandle.hnfNodeIdConfig[homeNodeTypeEnumHandle][hnNumber]; 
endfunction 

function chiRequestNodeDriverProxy :: new(string name="chiRequestNodeDriverProxy",uvm_component parent=null);
  super.new(name,parent);
endfunction 

function void chiRequestNodeDriverProxy::build_phase(uvm_phase phase);
//get the config here 
  // COMPILE-FIX (sim): chiRequestNodeAgent sets this under the field name
  // "chiRequestNodeDriverProxyHandle"; asking for "chiRequestNodeAgentConfig" hit uvm_fatal.
  if(!(uvm_config_db #(chiRequestNodeAgentConfig)::get(this,"","chiRequestNodeDriverProxyHandle",chiRequestNodeAgentConfigHandle)))begin 
    `uvm_fatal("DRIVER PROXY","FAILED TO GET CONFIG")
  end 

  chiRequestNodeLocalProcessorHandle = new[chiRequestNodeAgentConfigHandle.localProcessorCount];
  foreach(chiRequestNodeLocalProcessorHandle[i])begin 
    chiRequestNodeLocalProcessorHandle[i] = chiRequestNodeLocalProcessor :: type_id :: create($sformatf("chiRequestNodeLocalProcessorHandle[%d]",i));
    chiRequestNodeLocalProcessorHandle[i].createCache(chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[i],0);
    chiRequestNodeLocalProcessorHandle[i].createCache(chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[i],1); // SIM-FIX: only the GPT cache (0) was created
    chiRequestNodeLocalProcessorHandle[i].createCache(chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[i],2); // SIM-FIX: TLB (1) and data (2) too
  end 
  chiRequestNodeDriverBfmHandle = chiRequestNodeAgentConfigHandle.chiRequestNodeDriverBfmHandle;

  // SIM-FIX: the old foreach(tgtIdQueue[i]) ran over an empty associative array,
  // so nothing was allocated. Allocate each home-node type, then build the map
  // once from this RN's SAM (set by the test's build_phase, which runs first).
  tgtIdQueue[HNF] = new[numOfHnf];
  tgtIdQueue[HNI] = new[numOfHni];
  tgtIdQueue[MN]  = new[numOfMn];
  chiRequestNodeTxDataBuffer = new("txDataBuffer",this,NUMOFOUTSTANGTRANSACTION); // COMPILE-FIX: uvm_tlm_fifo::new(name,parent,size); the size was in the parent slot
  chiTxReqChannelSemaphore  = new(1);
  chiTxDatChannelSemaphore  = new(1);
  chiTxRespChannelSemaphore = new(1);
  chiRxSnpChannelSemaphore  = new(1);
  chiRxDatChannelSemaphore  = new(1);
  chiRxRespChannelSemaphore = new(1);
  rxRespFifo = new("rxfifo",this,15);
  rxDataFifo = new("rxdatafifo",this,15);
  for(int i=0;i<NUM_RP_SNP;i++) begin 
    rxSnpFifo[i] = new($sformatf("rx snp fifo %d",i),this,15);
  end 

  for(int i=0;i<NUM_RP_REQ;i++) begin 
    txReqFifo[i] = new($sformatf("tx req fifo %d",i),this,15);
  end 
  txDataFifo = new("tx data fifo",this,15);
  txRespFifo = new("tx resp fifo",this,15);


endfunction 

task chiRequestNodeDriverProxy::run_phase(uvm_phase phase);
 //implement the relationships between channel threads here and calling of the
 //task here 
  //
  //need a infinite thread which waits for reset to run booting of all local processors also when reset happens the upper threads should be killed and also its subprocessess too but after reset it should restart again
  process chiLinkTransferProcess;
  // SIM-FIX (reset): the reset thread below used to wait for reset == 0 and then
  // kill the transfer thread. hdlTop holds reset at 0, so that happened on the
  // first clock, and the outer "join" never returned (the credit threads run
  // forever), so nothing restarted it: no sequence item was ever driven.
  // Now: boot once out of reset; on every later reset, end this iteration
  // (join_any + disable fork kills all threads and their children), boot, restart.
  chiRequestNodeDriverBfmHandle.chiRequesterNodeWaitForReset();
  for(int i=0;i<chiRequestNodeAgentConfigHandle.localProcessorCount;i++) begin 
    chiRequestNodeLocalProcessorHandle[i].applyBootSetting(chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[i]);
  end 
  forever begin //should check whether forever inside forever will create issue last time it has create prob simulate it and check if not find other solution 
    fork 
      begin 
        chiLinkTransferProcess = process::self;
        forever begin 
          bit tlbHitOrMiss;
          bit gptHitOrMiss;
          bit dataHitOrMiss;
          bit pasMatch;
          longint physicalAddress;
          bit[1:0] writeThrough; // SIM-FIX: 2-bit policy from writeToBlock (1 bit lost value 2, tested below)
          bit evict;
          bit[CACHELINEWIDTH-1:0] data; // SIM-FIX: a full cache line (was 6 bits)
          bit[ADDRESSWIDTH-1:0]evictAddress;
          bit allocate;
          bit needAuthority;
          bit readAllocateOnMiss;
          bit innerReadAllocate;
          bit writeMiss; // COMPILE-FIX: passed to writeToBlock and tested below, never declared
          process processReqThread,processTxDataThread,procesTxRespThread,processRxSnpThread,processRxDataThread,processRxRespThread;
          chiStruct chiStructHandle;
          //get the sequence item here 
          chiRequestNodeTx chiRequestNodeTxHandle; //need automatic handle or else same handle will be used for each outstanding thread if req handle will be used directly so to prevent that declaring automatic handle
          seq_item_port.get(chiRequestNodeTxHandle); // COMPILE-FIX (sim): was get_next_item with no item_done anywhere, so finish_item in the sequence never returned; get() does both
          physicalAddress = chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].translateVirtualAddress(chiRequestNodeTxHandle,chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[chiRequestNodeTxHandle.LPID],tlbHitOrMiss);
          
          physicalAddress[($clog2(pageSize*1024))-1 :0] = chiRequestNodeTxHandle.addr[($clog2(pageSize*1024))-1 :0];

          if(tlbHitOrMiss ==0) begin 
            //through bfm start 4 level or 3 level tlb table walker 
          end 
          else begin 
            //chiRequestNodeTxHandle.PAS = (chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].currentEl == EL3) ? (root ) : (()  ) //use ns from tlb + scrEL3 regg to decide the pas look at comnbo
            chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].checkForSecurityWorld(physicalAddress,chiRequestNodeTxHandle,chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[chiRequestNodeTxHandle.LPID],gptHitOrMiss,pasMatch);
            if(gptHitOrMiss == 0) begin 
              //call bfm task for gpt table walker 
            end 
          end
          if(chiRequestNodeTxHandle.transTypeEnumHandle==write)begin 
            chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].writeToBlock(physicalAddress,chiRequestNodeTxHandle,chiRequestNodeTxHandle.data,chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[chiRequestNodeTxHandle.LPID],writeThrough,evictionData,evict,evictionAddress,writeAllocate,readAllocateOnMiss,writeMiss,missedWay,innerWriteAllocate,needAuthority);

            if(|({evict,writeThrough,needAuthority,writeMiss})!=1)begin 
              continue;  
            end 
          end 
          else if(chiRequestNodeTxHandle.transTypeEnumHandle==read) begin // COMPILE-FIX: "begin" was missing; the "end" below closed the forever loop instead
            dataHitOrMiss = chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].checkForBlock(physicalAddress,chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[chiRequestNodeTxHandle.LPID],chiRequestNodeTxHandle,readAllocateOnMiss,innerReadAllocate,evict,evictionAddress,evictionData,missedWay);
            if(dataHitOrMiss==1) begin 
              continue;
            end 
          end 
         
          applyRnSam(physicalAddress,((physicalAddress>normalMemAddressMapEndingAddress && physicalAddress <= ioAddressMapEndingAddress)?HNI :HNF  ));        

          chiRequestNodeTxDataBuffer.put(chiRequestNodeTxHandle);
          // 
          fork
            begin  //req 
              chiRequestNodeTx chiRequestNodeTxReqFlitHandle; // SIM-FIX: one get per put for every type; cmo/atomic/stash/dvm never drained the FIFO, so it filled and blocked
              processReqThread = process :: self();
              chiRequestNodeTxDataBuffer.get(chiRequestNodeTxReqFlitHandle);
              if(checkForCreditAvailability(txReq)==0) begin
                txReqLcrdThread.await();
              end 
              //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txReq,creditCountForOutboundLink[txReq]);               //not a good idea as for req resource plane is not considered  
              if(chiRequestNodeTxHandle.transTypeEnumHandle==write) begin 
                //chiRequestNodeTx chiRequestNodeTxReqFlitHandle;          // SIM-FIX: now declared and filled at the top of the req thread
                //chiRequestNodeTxDataBuffer.get(chiRequestNodeTxReqFlitHandle);
                if(evict==1) begin 
                    // hey deicide the opcode used here may be using inline 
                  constructSequenceItemHandle(chiRequestNodeTxHandle,evictionAddress,evict);
                  updateSnpDirectory(chiRequestNodeTxReqFlitHandle,chiStateI,physicalAddress);
                  chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updateCacheState(physicalAddress,chiStateI) /* COMPILE-FIX: updata->update, arguments in declared order */;
                  chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                  //got request related flit now should we initiated the bus for request flit ? or 
                  //initiate after acceptance use forking to create data flit and look for next request
                  for(int i=0;i<15;i++) begin  
                    for(int j=0;j<NUM_RP_REQ;j++) begin
                      if(creditReserve[txReq][j].exists(i)==1) begin 
                        chiStructHandle.TXREQFLITRP[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==process::SUSPENDED) begin
                    txReqLcrdThread.resume();
                  end
                  chiTxReqChannelSemaphore.get(1);
                  chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle); //now assume it has accepted the request flit but based on resp we can decide what to do if its dbid resp data is sent if not only resp is sent right 
                  chiTxReqChannelSemaphore.put(1);

                  fork 
                    begin
                      chiRequestNodeTx chiRequestNodeTxHandle;
                      processTxDataThread = process::self();

                      rxRespThread.await();

                       
                      chiRequestNodeTxHandle =  chiRespQueue.pop_front();
    
                      if(chiRequestNodeTxHandle.rspOpcode == 'h 6) begin  //5 or 6 
                        chiStateEnum chiStateEnumHandle; // COMPILE-FIX: used at the writeEvictOrEvict check below, only declared inside the writeCleanFull block
                         //drive the data here 
               //         chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                        if(creditReserve[txData][0].exists(0)==0) begin 
                          txDataLcrdThread.await();
                        end 
                        chiRequestNodeTxHandle.dataOpcode = 'h2;
                        if(chiRequestNodeTxReqFlitHandle.reqOpcode == writeCleanFull) begin 
                          chiStateEnum chiStateEnumHandle;
                          chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].getCacheState(evictionAddress); // COMPILE-FIX: handle is an array of local processors; indexed by the request's LPID
                          if(chiStateEnumHandle == chiStateI) begin //must be i,sc or uc 
                            chiRequestNodeTxHandle.dataResp =0;
                          end 
                          else if(chiStateEnumHandle == chiStateUC) begin 
                            chiRequestNodeTxHandle.dataResp =2;
                          end 
                          else if(chiStateEnumHandle == chiStateSC)begin 
                            chiRequestNodeTxHandle.dataResp =1;
                          end 
                          else if(chiStateEnumHandle == chiStateSD) begin 
                            chiRequestNodeTxHandle.dataResp = 7;
                          end 
                          else begin 
                            chiRequestNodeTxHandle.dataResp = 6;
                          end 
                        end 
                        else begin
                          chiRequestNodeTxHandle.dataResp = 0; // invalidated 
                        end 
                        chiRequestNodeSeqItemConverter::fromClassDataFlit(chiRequestNodeTxHandle,chiStructHandle);
                        creditReserve[txData][0].delete(0);
                        if(txDataLcrdThread.status==process::SUSPENDED) begin 
                          txDataLcrdThread.resume();
                        end 
                        chiTxDatChannelSemaphore.get(1); 
                        chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                        chiTxDatChannelSemaphore.put(1);
                        if(chiRequestNodeTxReqFlitHandle.ExpCompAck ==1 && chiRequestNodeTxReqFlitHandle.reqOpcode == writeEvictOrEvict ) begin
                          chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].getCacheState(evictionAddress); // need to check alignment 
                          if(chiStateEnumHandle == chiStateI) begin
                            chiRequestNodeTxHandle.rspResp =0;
                          end 
                          chiRequestNodeTxHandle.rspOpcode = 'h2; 
                          if(creditReserve[txResp][0].exists(0)==0) begin 
                            txRespLcrdThread.await();
                          end 
                          //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
                          chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                          creditReserve[txResp][0].delete(0);
                          if(txRespLcrdThread.status == process::SUSPENDED) begin 
                            txRespLcrdThread.resume();
                          end 
                          chiTxRespChannelSemaphore.get(1);
                          chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
                          chiTxRespChannelSemaphore.put(1);
                        end 
                      end 
                      else begin  //4 
                        chiStateEnum chiStateEnumHandle;
                        //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
                        if(creditReserve[txResp][0].exists(0)==0) begin 
                            txRespLcrdThread.await();
                        end 
                        chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].getCacheState(evictionAddress); // need to check alignment 
                        if(chiStateEnumHandle == chiStateI) begin
                          chiRequestNodeTxHandle.rspResp =0;
                        end 
                        else if(chiStateEnumHandle == chiStateUC) begin 
                          chiRequestNodeTxHandle.rspResp =2;
                        end 
                        else if(chiStateEnumHandle == chiStateSC)begin 
                          chiRequestNodeTxHandle.rspResp =1;
                        end 
                        else if(chiStateEnumHandle == chiStateSD) begin 
                          chiRequestNodeTxHandle.rspResp = 7;
                        end 
                        else begin 
                          chiRequestNodeTxHandle.rspResp = 6;
                        end 
                        chiRequestNodeTxHandle.rspOpcode = 'h2; 
                        chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                        creditReserve[txResp][0].delete(0);
                        if(txRespLcrdThread.status == process::SUSPENDED) begin 
                            txRespLcrdThread.resume();
                        end
                        chiTxRespChannelSemaphore.get(1);
                        chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
                        chiTxRespChannelSemaphore.put(1);
                      end 
                    end 
                  join_none 
                end 
                
                if(needAuthority == 1) begin
                  constructSequenceItemHandle(chiRequestNodeTxReqFlitHandle,physicalAddress,,needAuthority,,writeThrough);
                  //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txReq,creditCountForOutboundLink[txReq]);
                  if(checkForCreditAvailability(txReq)==0) begin
                    txReqLcrdThread.await();
                  end 

                  chiRequestNodeSeqItemConverter :: fromClassReqFlit(chiRequestNodeTxReqFlitHandle,chiStructHandle);
                  for(int i=0;i<15;i++) begin  
                    for(int j=0;j<NUM_RP_REQ;j++) begin
                      if(creditReserve[txReq][j].exists(i)==1) begin 
                        chiStructHandle.TXREQFLITRP[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==process::SUSPENDED) begin
                    txReqLcrdThread.resume();
                  end 
                  chiTxReqChannelSemaphore.get(1);
                  chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                  chiTxReqChannelSemaphore.put(1);
                  fork 
                    rxRespThread.await(); // this is resp acceptance + credit deletion 
                    chiRequestNodeTxHandle =  chiRespQueue.pop_front();
                    if(chiRequestNodeTxHandle.rspOpcode == 4 && chiRequestNodeTxHandle.rspResp) begin 
                       //updatet he cache state 
                       updateSnpDirectory(chiRequestNodeTxReqFlitHandle,chiStateUD,physicalAddress);
                       chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updateCacheState(physicalAddress,chiStateUD) /* COMPILE-FIX: updata->update, argument order */;
                  
                    end
                  join_none
                end 

                if( writeMiss== 1) begin 
                  constructSequenceItemHandle(chiRequestNodeTxHandle,physicalAddress,,,writeMiss,writeThrough);
                  //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txReq,creditCountForOutboundLink[txReq]);
                  if(checkForCreditAvailability(txReq)==0) begin
                    txReqLcrdThread.await();
                  end 

                  chiRequestNodeSeqItemConverter :: fromClassReqFlit(chiRequestNodeTxReqFlitHandle,chiStructHandle);
                  for(int i=0;i<15;i++) begin  
                    for(int j=0;j<NUM_RP_REQ;j++) begin
                      if(creditReserve[txReq][j].exists(i)==1) begin 
                        chiStructHandle.TXREQFLITRP[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==process::SUSPENDED) begin
                    txReqLcrdThread.resume();
                  end 
                  chiTxReqChannelSemaphore.get(1);
                  chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                  chiTxReqChannelSemaphore.put(1);
                  fork 
                    begin
                      if(creditReserve[rxData][0].exists(0)==0)begin 
                        if(rxDataLcrdDistribution.status==process::SUSPENDED) begin 
                         rxDataLcrdDistribution.resume();     
                        end 
                        else begin 
                          rxDataLcrdDistribution.await();
                        end 
                      end
                      chiRxDatChannelSemaphore.get(1);
                      chiRequestNodeDriverBfmHandle.chiRequestNodeDataGetFlit(chiStructHandle);
                      chiRxDatChannelSemaphore.put(1);
                      //cache update here for lpid 
                      //call updation task how to update the blco (4 bytes);
                      //call wrute task
                      chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updateCacheBlock(chiRequestNodeTxHandle.data,physicalAddress,missedWay) /* COMPILE-FIX: updata->update, argument order */;
                    end 
                  join_none 
                end 
           
                if(writeThrough inside {0,2}) begin
                  chiStateEnum chiStateEnumHandle;
                  constructSequenceItemHandle(chiRequestNodeTxHandle,physicalAddress,,,,writeThrough); //wrte through not write back hit policy
                  //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txReq,creditCountForOutboundLink[txReq]);
                  if(checkForCreditAvailability(txReq)==0) begin
                   txReqLcrdThread.await();
                  end 

                  chiRequestNodeSeqItemConverter :: fromClassReqFlit(chiRequestNodeTxReqFlitHandle,chiStructHandle);
                  for(int i=0;i<15;i++) begin  
                    for(int j=0;j<NUM_RP_REQ;j++) begin
                      if(creditReserve[txReq][j].exists(i)==1) begin 
                        chiStructHandle.TXREQFLITRP[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==process::SUSPENDED) begin
                    txReqLcrdThread.resume();
                  end 
                  chiTxReqChannelSemaphore.get(1);
                  chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                  chiTxReqChannelSemaphore.put(1);
                  fork 
                   begin 
                    rxRespThread.await();
                    chiRequestNodeTxHandle =  chiRespQueue.pop_front();
                    if((chiRequestNodeTxHandle.rspOpcode == 'h 6 || chiRequestNodeTxHandle.rspOpcode== 'h 5 ) && (chiRequestNodeTxHandle.rspRespErr ==0) ) begin
                      fork
                        begin 
                        // chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                         if(creditReserve[txData][0].exists(0)==0) begin 
                          txDataLcrdThread.await();
                         end 
                         chiRequestNodeTxHandle.dataOpcode = 'h3;
                         chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].getCacheState(evictionAddress);
                         if(chiStateEnumHandle == chiStateI) begin //must be i,sc or uc 
                          chiRequestNodeTxHandle.dataResp =0;
                         end 
                         else if(chiStateEnumHandle == chiStateUC) begin 
                          chiRequestNodeTxHandle.dataResp =2;
                         end 
                         else if(chiStateEnumHandle == chiStateSC)begin 
                          chiRequestNodeTxHandle.dataResp =1;
                         end 
                         else if(chiStateEnumHandle == chiStateSD) begin 
                           chiRequestNodeTxHandle.dataResp = 7;
                         end 
                         else begin 
                          chiRequestNodeTxHandle.dataResp = 6;
                         end 
                         creditReserve[txData][0].delete(0);
                         if(txDataLcrdThread.status==process::SUSPENDED) begin 
                            txDataLcrdThread.resume();
                         end
                        chiTxDatChannelSemaphore.get(1);
                        chiRequestNodeSeqItemConverter::fromClassDataFlit(chiRequestNodeTxHandle,chiStructHandle); // COMPILE-FIX: the BFM task takes a chiStruct, not the tx class; converted as everywhere else
                        chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                        chiTxDatChannelSemaphore.put(1);
                       end 
                       begin
                         chiRequestNodeTx chiRequestNodeTxHandle;
                         chiStruct chiStructHandle;
                         if((chiRequestNodeTxReqFlitHandle.reqOpcode == writeUniqueFull || chiRequestNodeTxReqFlitHandle.reqOpcode==writeNoSnpFull) && (chiRequestNodeTxReqFlitHandle.ExpCompAck) )begin // COMPILE-FIX: "=" -> "==" (it assigned to reqOpcode) 
                           chiRequestNodeTxHandle = chiRequestNodeTx :: type_id :: create("rsp tx"); 
                           if(creditReserve[txResp][0].exists(0)==0) begin 
                             txRespLcrdThread.await();
                           end 
                           
                           //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                           chiRequestNodeTxHandle.rspOpcode = 'h2;
                           chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                           creditReserve[txResp][0].delete(0);
                           if(txDataLcrdThread.status==process::SUSPENDED) begin 
                            txDataLcrdThread.resume();
                           end
                           chiTxRespChannelSemaphore.get(1);
                           chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
                           chiTxRespChannelSemaphore.put(1);
                         end 
                       end 
                      join
                    end 
                   end 
                  join_none
                end 
              end
              else if (chiRequestNodeTxHandle.transTypeEnumHandle==read) begin 
                bit deviceOrNormal;
                int startingIndex;
                int countIndex[$]; // COMPILE-FIX: find_first_index returns int[$]; a longint[$] cannot take it
                chiStruct chiStructHandle;
                // SIM-FIX: chiRequestNodeTxReqFlitHandle is now declared and filled at the top of the req thread
                startingIndex = $clog2((pageSize * 1024));
                
                if(evict == 1) begin 

                  constructSequenceItemHandle(chiRequestNodeTxHandle,evictionAddress,evict);
                  updateSnpDirectory(chiRequestNodeTxReqFlitHandle,chiStateI,physicalAddress);
                  chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updateCacheState(physicalAddress,chiStateI) /* COMPILE-FIX: updata->update, argument order */;
                  chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                  //got request related flit now should we initiated the bus for request flit ? or 
                  //initiate after acceptance use forking to create data flit and look for next request
                  for(int i=0;i<15;i++) begin  
                    for(int j=0;j<NUM_RP_REQ;j++) begin
                      if(creditReserve[txReq][j].exists(i)==1) begin 
                        chiStructHandle.TXREQFLITRP[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==process::SUSPENDED) begin
                    txReqLcrdThread.resume();
                  end
                  chiTxReqChannelSemaphore.get(1);
                  chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle); //now assume it has accepted the request flit but based on resp we can decide what to do if its dbid resp data is sent if not only resp is sent right 
                  chiTxReqChannelSemaphore.put(1);

                  fork 
                    begin
                      chiRequestNodeTx chiRequestNodeTxHandle;
                      processTxDataThread = process::self();

                      rxRespThread.await();
                      chiRequestNodeTxHandle =  chiRespQueue.pop_front();
    
                      if(chiRequestNodeTxHandle.rspOpcode == 'h 6) begin  //5 or 6 
                        chiStateEnum chiStateEnumHandle; // COMPILE-FIX: used at the writeEvictOrEvict check below, only declared inside the writeCleanFull block
                         //drive the data here 
               //         chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                        if(creditReserve[txData][0].exists(0)==0) begin 
                          txDataLcrdThread.await();
                        end 
                        chiRequestNodeTxHandle.dataOpcode = 'h2;
                        if(chiRequestNodeTxReqFlitHandle.reqOpcode == writeCleanFull) begin 
                          chiStateEnum chiStateEnumHandle;
                          chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].getCacheState(evictionAddress);
                          if(chiStateEnumHandle == chiStateI) begin //must be i,sc or uc 
                            chiRequestNodeTxHandle.dataResp =0;
                          end 
                          else if(chiStateEnumHandle == chiStateUC) begin 
                            chiRequestNodeTxHandle.dataResp =2;
                          end 
                          else if(chiStateEnumHandle == chiStateSC)begin 
                            chiRequestNodeTxHandle.dataResp =1;
                          end 
                          else if(chiStateEnumHandle == chiStateSD) begin 
                            chiRequestNodeTxHandle.dataResp = 7;
                          end 
                          else begin 
                            chiRequestNodeTxHandle.dataResp = 6;
                          end 
                        end 
                        else begin
                          chiRequestNodeTxHandle.dataResp = 0; // invalidated 
                        end 
                        chiRequestNodeSeqItemConverter::fromClassDataFlit(chiRequestNodeTxHandle,chiStructHandle);
                        creditReserve[txData][0].delete(0);
                        if(txDataLcrdThread.status==process::SUSPENDED) begin 
                          txDataLcrdThread.resume();
                        end 
                        chiTxDatChannelSemaphore.get(1);
                        chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                        chiTxDatChannelSemaphore.put(1);
                        if(chiRequestNodeTxReqFlitHandle.ExpCompAck ==1 && chiRequestNodeTxReqFlitHandle.reqOpcode == writeEvictOrEvict ) begin
                          chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].getCacheState(evictionAddress); // need to check alignment 
                          if(chiStateEnumHandle == chiStateI) begin
                            chiRequestNodeTxHandle.rspResp =0;
                          end 
                          chiRequestNodeTxHandle.rspOpcode = 'h2; 
                          if(creditReserve[txResp][0].exists(0)==0) begin 
                            txRespLcrdThread.await();
                          end 
                          //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
                          chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                          creditReserve[txResp][0].delete(0);
                          if(txRespLcrdThread.status == process::SUSPENDED) begin 
                            txRespLcrdThread.resume();
                          end 
                          chiTxRespChannelSemaphore.get(1);
                          chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
                          chiTxRespChannelSemaphore.put(1);
                        end 
                      end 
                      else begin  //4 
                        chiStateEnum chiStateEnumHandle;
                        //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
                        if(creditReserve[txResp][0].exists(0)==0) begin 
                            txRespLcrdThread.await();
                        end 
                        chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].getCacheState(evictionAddress); // need to check alignment 
                        if(chiStateEnumHandle == chiStateI) begin
                          chiRequestNodeTxHandle.rspResp =0;
                        end 
                        else if(chiStateEnumHandle == chiStateUC) begin 
                          chiRequestNodeTxHandle.rspResp =2;
                        end 
                        else if(chiStateEnumHandle == chiStateSC)begin 
                          chiRequestNodeTxHandle.rspResp =1;
                        end 
                        else if(chiStateEnumHandle == chiStateSD) begin 
                          chiRequestNodeTxHandle.rspResp = 7;
                        end 
                        else begin 
                          chiRequestNodeTxHandle.rspResp = 6;
                        end 
                        chiRequestNodeTxHandle.rspOpcode = 'h2; 
                        chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                        creditReserve[txResp][0].delete(0);
                        if(txRespLcrdThread.status == process::SUSPENDED) begin 
                            txRespLcrdThread.resume();
                        end 
                        chiTxRespChannelSemaphore.get(1);
                        chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
                        chiTxRespChannelSemaphore.put(1);
                      end 
                
                    end
                  join_none // COMPILE-FIX: this fork had no join (the write branch's copy has one)
                end 
                updateSnpDirectory(chiRequestNodeTxReqFlitHandle,chiStateI,evictAddress);
                chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updateCacheState(evictAddress,chiStateI) /* COMPILE-FIX: updata->update; the method takes (address,state), the tx argument had no slot */;
                   
                /*foreach(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i]) begin // COMPILE-FIX: loop variable is i (the body uses [i]); "requester" does not exist here 
                  if(physicalAddress[startingIndex +:(ADDRESSWIDTH-$clog2((pageSize * 1024)))] == chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].physicalAddress[startingIndex +:(ADDRESSWIDTH-$clog2((pageSize * 1024)))]) begin // COMPILE-FIX: missing ')' 
                    countIndex=chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle.find_first_index with(item.physicalAddress == physicalAddress);  // COMPILE-FIX: the config is not an array, [requester] removed
                      if(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[countIndex[0]].homeNodeTypeEnumHandle == HNF) begin 
                          deviceOrNormal =0;
                      end 
                      else begin
                          deviceOrNormal =1;
                      end 
                      end 
                    end       
                */
                if(physicalAddress <normalMemAddressMapEndingAddress) begin 
                   deviceOrNormal =0;
                end 
                else begin
                   deviceOrNormal =1;
                end 
                if(innerReadAllocate==1) begin 
                  std::randomize(chiRequestNodeTxHandle.reqOpcode) with {chiRequestNodeTxHandle.reqOpcode inside {readClean,readShared};};
                  //chiRequestNodeTxHandle.MemAttr // COMPILE-FIX: unfinished statement, commented out
                end  
                else begin
                  std::randomize(chiRequestNodeTxHandle.reqOpcode) with {chiRequestNodeTxHandle.reqOpcode inside {readOnce};};
                end
                if(readAllocateOnMiss == 1) begin
                  chiRequestNodeTxHandle.MemAttr[3:2] = '1;
                end 
                else begin 
                  chiRequestNodeTxHandle.MemAttr[2]=1;
                end 
                
                if(deviceOrNormal ==0 ) begin 
                  chiRequestNodeTxHandle.MemAttr[1] =1;
                end
                  
                chiRequestNodeTxHandle.MemAttr[0] =1;
                  
                chiRequestNodeTxHandle.reqSize = '1;
                  
                if(checkForCreditAvailability(txReq)==0) begin
                  txReqLcrdThread.await();
                end
                chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                chiTxReqChannelSemaphore.get(1);
                chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                chiTxReqChannelSemaphore.put(1);
                
                fork 
                  begin
                    automatic reqOpcodeEnum reqOpcode = chiRequestNodeTxHandle.reqOpcode;
                    chiRequestNodeTx chiRequestNodeTxHandle;
                    chiRequestNodeTxHandle = chiRequestNodeTx::type_id::create("rxDataTx"); // COMPILE-FIX (sim): this new handle was null when dataResp/data were read below
                    if(creditReserve[rxData][0].exists(0)==0)begin 
                      if(rxDataLcrdDistribution.status==process::SUSPENDED) begin 
                        rxDataLcrdDistribution.resume();     
                      end 
                      else begin 
                        rxDataLcrdDistribution.await();
                      end 
                    end
                    chiRxDatChannelSemaphore.get(1);
                    chiRequestNodeDriverBfmHandle.chiRequestNodeDataGetFlit(chiStructHandle);
                    chiRxDatChannelSemaphore.put(1);
                    chiRequestNodeSeqItemConverter::toClassDataFlit(chiStructHandle,chiRequestNodeTxHandle); // COMPILE-FIX (sim): the "//call to class" below; without it dataResp/data were never filled
                        //call to class 
                        //cache update here for lpid 
                    if(!(reqOpcode==readOnce || reqOpcode==readNoSnp)) begin 
                      updateSnpDirectory(chiRequestNodeTxReqFlitHandle,chiStateEnum'(chiRequestNodeTxHandle.dataResp),physicalAddress); // COMPILE-FIX: a bit[2:0] needs a cast to pass as chiStateEnum
                      chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updateCacheState(physicalAddress,chiStateEnum'(chiRequestNodeTxHandle.dataResp)) /* COMPILE-FIX: updata->update, argument order, enum cast */;
                      chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updateCacheBlock(chiRequestNodeTxHandle.data,physicalAddress,missedWay) /* COMPILE-FIX: updata->update, argument order */;
                    end 

                  end  
                join_none 
              end 
              else if (chiRequestNodeTxHandle.transTypeEnumHandle==cmo) begin
                //here the current state of the requested copy too matters hm 
                chiStateEnum chiStateEnumHandle;
                int resourcePlane;
                chiStateEnumHandle = chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].getCacheState(physicalAddress);
                if(chiStateEnumHandle == chiStateUC || chiStateEnumHandle == chiStateSC) begin 
                  std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {cleanShared};}; //should we consider persist here ??
                end 
                else if(chiStateEnumHandle == chiStateI) begin
                  std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {cleanInvalid};};
                end 
                chiRequestNodeTxHandle.MemAttr=4'd 7; 
                chiRequestNodeTxHandle.SnpAttr =1; // COMPILE-FIX: field is SnpAttr
                chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                for(int i=0;i<15;i++) begin 
                  for(int j=0;j<NUM_RP_REQ;j++) begin 
                    if(creditReserve[txReq][j].exists(i)==1) begin 
                      resourcePlane =j;
                      break;
                    end 
                  end 
                end 
                chiStructHandle.TXREQFLITRP[resourcePlane]=1;
                chiTxReqChannelSemaphore.get(1);
                chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                chiTxReqChannelSemaphore.put(1);
                for(int i=0;i<15;i++) begin 
                  if(creditReserve[txReq][resourcePlane].exists(i)==1) begin 
                    creditReserve[txReq][resourcePlane].delete(i);
                    break;
                  end 
                end 
                rxRespThread.await();
                chiRequestNodeTxHandle =  chiRespQueue.pop_front();
                //if()begin //based on opcode do some work   COMPILE-FIX: empty condition; empty block commented out 

                //end 
              end 
              else if(chiRequestNodeTxHandle.transTypeEnumHandle==atomic) begin 
                int localProcesor;
                int resourcePlane; // COMPILE-FIX: used below, only declared in the cmo branch
                chiStateEnum chiStateEnumHandle;
                //randommizr the opcode and then decide whether to wait for read data
               //hm here we should when to capture the read data right i think except for store all will have read thread so we should take care of that too 
               //based on decided opcode lets work out spawning/forking of threads // and also invalidate the local copy if present and use it as data if necessary if not present use data from randomized part 
                std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {atomicStoreAdd,atomicStoreClr,atomicStoreEor,atomicStoreSet,atomicStoreSmax,atomicStoreSmin,atomicStoreMax,atomicStoreMin, atomicLoadAdd,atomicLoadClr,atomicLoadEor,atomicLoadSet,atomicLoadSmax,atomicLoadSmin,atomicLoadMax,atomicLoadMin,atomicSwap,atomicCompare};};
                foreach(chiRequestNodeLocalProcessorHandle[i]) begin 
                  chiStateEnumHandle = chiRequestNodeLocalProcessorHandle[i].getCacheState(physicalAddress);
                  if(chiStateEnumHandle == chiStateUD || chiStateEnumHandle == chiStateUC) begin 
                    //get the data out of that cache and invalidate it 
                    break;
                  end 
                  //else make use of randomized data 
                end 
                chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                  for(int i=0;i<15;i++) begin 
                    for(int j=0;j<NUM_RP_REQ;j++) begin 
                      if(creditReserve[txReq][j].exists(i)==1) begin 
                        resourcePlane =j;
                        break;
                      end 
                    end 
                  end 
                chiStructHandle.TXREQFLITRP[resourcePlane]=1;
                chiTxReqChannelSemaphore.get(1);
                chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                chiTxReqChannelSemaphore.put(1);
                for(int i=0;i<15;i++) begin 
                  if(creditReserve[txReq][resourcePlane].exists(i)==1) begin 
                    creditReserve[txReq][resourcePlane].delete(i);
                    break;
                  end 
                end 
                fork 
                  begin 
                    if(chiRequestNodeTxHandle.reqOpcode inside {atomicStoreAdd,atomicStoreClr,atomicStoreEor,atomicStoreSet,atomicStoreSmax,atomicStoreSmin     ,atomicStoreMax,atomicStoreMin}) begin  // COMPILE-FIX: RequestNodeTxHandle -> chiRequestNodeTxHandle //change the list for comparison
                      rxRespThread.await();
                      chiRequestNodeTxHandle =  chiRespQueue.pop_front();
                      if((chiRequestNodeTxHandle.rspOpcode == 'h 6 || chiRequestNodeTxHandle.rspOpcode== 'h 5 ) && (chiRequestNodeTxHandle.rspRespErr ==0) ) begin
                            if(chiRequestNodeTxHandle.rspOpcode == 'h 6) begin 
                              fork
                                begin 
                                  rxRespThread.await();
                                end 
                              join_none
                            end 
                            // chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                            if(creditReserve[txData][0].exists(0)==0) begin 
                              txDataLcrdThread.await();
                            end 
                            creditReserve[txData][0].delete(0);
                            if(txDataLcrdThread.status==process::SUSPENDED) begin 
                               txDataLcrdThread.resume();
                            end
                            chiTxDatChannelSemaphore.get(1);
                            chiRequestNodeSeqItemConverter::fromClassDataFlit(chiRequestNodeTxHandle,chiStructHandle); // COMPILE-FIX: the BFM task takes a chiStruct, not the tx class
                            chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                            chiTxDatChannelSemaphore.put(1);
                             if(creditReserve[rxData][0].exists(0)==0)begin 
                               if(rxDataLcrdDistribution.status==process::SUSPENDED) begin 
                                 rxDataLcrdDistribution.resume();     
                               end 
                               else begin 
                                 rxDataLcrdDistribution.await();
                               end 
                             end 
                             chiRxDatChannelSemaphore.get(1);
                             chiRequestNodeDriverBfmHandle.chiRequestNodeDataGetFlit(chiStructHandle); //read bfm task name change 
                             chiRxDatChannelSemaphore.put(1);
                      
                      end 

                      
                    end 
                    else begin 
                       rxRespThread.await();
                      chiRequestNodeTxHandle =  chiRespQueue.pop_front();  //first first indes with(tx.txnid );
                      if((chiRequestNodeTxHandle.rspOpcode == 'h 6 || chiRequestNodeTxHandle.rspOpcode== 'h 5 ) && (chiRequestNodeTxHandle.rspRespErr ==0) ) begin
                            if(chiRequestNodeTxHandle.rspOpcode == 'h 6) begin 
                              fork
                                begin 
                                  rxRespThread.await();
                                end 
                              join_none
                            end 
                            // chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                            if(creditReserve[txData][0].exists(0)==0) begin 
                              txDataLcrdThread.await();
                            end 
                            creditReserve[txData][0].delete(0);
                            if(txDataLcrdThread.status==process::SUSPENDED) begin 
                               txDataLcrdThread.resume();
                            end
                            chiTxDatChannelSemaphore.get(1);
                            chiRequestNodeSeqItemConverter::fromClassDataFlit(chiRequestNodeTxHandle,chiStructHandle); // COMPILE-FIX: the BFM task takes a chiStruct, not the tx class
                            chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                            chiTxDatChannelSemaphore.put(1);
                       
                    end
                  end 
                  end // COMPILE-FIX: the "begin" after this fork was never closed
                join_none
              end 
              else if(chiRequestNodeTxHandle.transTypeEnumHandle==dvm)begin
                //this is going to be tough as address as well data should be altered 
                //lets plan this at the last
              end 
              else if (chiRequestNodeTxHandle.transTypeEnumHandle==stash)begin
                //this is write + opcode deciding 
                chiStruct chiStructHandle;
                chiRequestNodeTx chiRespTxHandle;
                int resourcePlane; // COMPILE-FIX: used below, only declared in the cmo branch
                chiStateEnum chiStateEnumHandle; // COMPILE-FIX: used in the response fork, only declared inside the foreach
                // should it be independent stash or write combined interesting 
                //if it is write combined then if that address is present in lp's cache then that should be invalidated right hm so should check the ownership too right if not snp will handle invalidation at outer env 
                //std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {writeUniqueFullStash,stashOnceSepShared,stashOnceSepUnique}};
                //thinking correctly i feel we can make use of randomized block rather than using cached block hm its up to us to choose 
                //other option is to decide the opcode is based on presence of data in lp core if lp core has the required core block then lets use writeUniqueFullStash else use independent hmm
                foreach(chiRequestNodeLocalProcessorHandle[i]) begin 
                  chiStateEnum chiStateEnumHandle;
                  chiStateEnumHandle = chiRequestNodeLocalProcessorHandle[i].getCacheState(physicalAddress);
                  if(chiStateEnumHandle == chiStateUD || chiStateEnumHandle==chiStateUC) begin 
                    std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {writeUniqueFullStash};}; 
                    break;
                  end 
                  else begin
                    std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {stashOnceSepShared,stashOnceSepUnique};};
                  end 
                end 
                if(chiRequestNodeTxHandle.reqOpcode inside {writeUniqueFullStash})begin 
                  chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                  for(int i=0;i<15;i++) begin 
                    for(int j=0;j<NUM_RP_REQ;j++) begin 
                      if(creditReserve[txReq][j].exists(i)==1) begin 
                        resourcePlane =j;
                        break;
                      end 
                    end 
                  end 
                  chiStructHandle.TXREQFLITRP[resourcePlane]=1;
                  chiTxReqChannelSemaphore.get(1);
                  chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                  chiTxReqChannelSemaphore.put(1);
                  for(int i=0;i<15;i++) begin 
                    if(creditReserve[txReq][resourcePlane].exists(i)==1) begin 
                      creditReserve[txReq][resourcePlane].delete(i);
                      break;
                    end 
                  end 
                  fork 
                    begin 
                      rxRespThread.await(); //here its dbid resp right as write is considered 
                      chiRespTxHandle = chiRespQueue.pop_front;
                      if(chiRespTxHandle.rspOpcode == 6) begin 
                      //here data + wait for comp + compack if applicable
                        fork
                          begin 
                            rxRespThread.await();
                            chiRespTxHandle = chiRespQueue.pop_front;
                            if(chiRespTxHandle.rspOpcode == 'h4)  begin 
                              `uvm_info("RN","RECIEVED COMPLETION",UVM_MEDIUM)
                            end 
                            //get here comp as previously we got only dbid resp 
                          end 
                        join_none
                        if(creditReserve[txData][0].exists(0)==0) begin 
                          txDataLcrdThread.await();
                        end 
                        //chiRequestNodeTxHandle.dataOpcode = 'h3;
                        chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].getCacheState(evictionAddress);
                        chiRequestNodeTxHandle.dataResp =0;
                        //invalid that lp copy and get that blcok out kind of like eviction 
                        creditReserve[txData][0].delete(0);
                        if(txDataLcrdThread.status==process::SUSPENDED) begin 
                          txDataLcrdThread.resume();
                        end
                        chiTxDatChannelSemaphore.get(1);
                        chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                        chiTxDatChannelSemaphore.put(1);

                      end  
                      else begin  
                       //start data thread sufficient + compack if applicable need to check 
                        if(creditReserve[txData][0].exists(0)==0) begin 
                          txDataLcrdThread.await();
                        end 
                        //chiRequestNodeTxHandle.dataOpcode = 'h3;
                        chiStateEnumHandle= chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].getCacheState(evictionAddress);
                        chiRequestNodeTxHandle.dataResp =0;
                        //invalid that lp copy and get that blcok out kind of like eviction 
                        creditReserve[txData][0].delete(0);
                        if(txDataLcrdThread.status==process::SUSPENDED) begin 
                          txDataLcrdThread.resume();
                        end
                        chiTxDatChannelSemaphore.get(1);
                        chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                        chiTxDatChannelSemaphore.put(1);
                      end
                    end 
                    
                  join_none
                end 
                else if(chiRequestNodeTxHandle.reqOpcode inside {stashOnceSepShared,stashOnceSepUnique}) begin 
                  chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                  for(int i=0;i<15;i++) begin 
                    for(int j=0;j<NUM_RP_REQ;j++) begin 
                      if(creditReserve[txReq][j].exists(i)==1) begin 
                        resourcePlane =j;
                        break;
                      end 
                    end 
                  end 
                  chiStructHandle.TXREQFLITRP[resourcePlane]=1;
                  chiTxReqChannelSemaphore.get(1);
                  chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                  chiTxReqChannelSemaphore.put(1);
                  for(int i=0;i<15;i++) begin 
                    if(creditReserve[txReq][resourcePlane].exists(i)==1) begin 
                      creditReserve[txReq][resourcePlane].delete(i);
                      break;
                    end 
                  end 
                  fork 
                    begin 
                      rxRespThread.await();
                      chiRespTxHandle = chiRespQueue.pop_front;
                      if(chiRespTxHandle.rspOpcode == 'h4)  begin 
                        `uvm_info("RN","RECIEVED COMPLETION",UVM_MEDIUM)
                      end 
                    end 
                  join_none 
                end 
              end 
            end 
          join_any 
        end 
      end  //req creation + data and response waiting thread creation based on type of write or read 
      begin 
         //reset wait 
        chiRequestNodeDriverBfmHandle.chiRequesterNodeWaitForResetAssert(); // SIM-FIX: wait for a reset to start...
        chiRequestNodeDriverBfmHandle.chiRequesterNodeWaitForReset();       // ...and end; this thread finishing ends the iteration
        // SIM-FIX: the kill, disable and boot moved after "join_any" below:
        // disable fork stops every thread, then the local processors are booted.
        //chiLinkTransferProcess.kill();
        //disable snpThreading;
      end //mainly for boot support and also to initialize hn sam 
      begin : snpThreading  
        forever begin
          fork
            begin 
              snpLcrdDistribution = process::self;
              if(checkForCreditAvailability(rxSnp)==0)begin 
                snpLcrdDistribution.suspend();
              end 
              for(int i=0; i< 15;i++)begin  //0th index checked for all rp's to provide fair chance for all resource plane 
                for(int j=0;j<NUM_RP_SNP;j++) begin 
                  if(creditReserve[rxSnp][j].exists(i)==1) begin
                    continue;
                  end 
                  else begin 
                    chiRxSnpChannelSemaphore.get(1);
                    chiRequestNodeDriverBfmHandle.chiRequestNodeSnpDriveLcrd(j,numOfCyclesPerCreditRelease);
                    chiRxSnpChannelSemaphore.put(1);
                    creditReserve[rxSnp][j][i]=1;
                    if(rxSnpThread.status ==process::SUSPENDED) begin 
                       rxSnpThread.resume();
                    end 
                  end 
                end 
              end
            end 
          join 
        end 
      end 
      begin 
        forever begin
          fork 
            begin
              chiStruct chiStructHandle;
              chiRequestNodeTx chiRequestNodeTxHandle;
              int resourcePlane;
              chiRequestNodeTxHandle = chiRequestNodeTx :: type_id :: create("respTx");
              rxSnpThread = process::self;
              if(checkForCreditAvailability(rxSnp) == 0) begin 
                rxSnpThread.suspend();
              end 
              chiRequestNodeDriverBfmHandle.chiRequestNodeSnpGetFlit(chiStructHandle); 
              for(int i=0;i<NUM_RP_SNP;i++) begin 
                if(chiStructHandle.rxSnpFlitRp[i] /* COMPILE-FIX: the chiStruct member is rxSnpFlitRp */==1) begin 
                  resourcePlane = i;
                  break;
                end
              end 
              for(int i=0;i<15;i++) begin 
                if(creditReserve[rxSnp][resourcePlane].exists(i)==1) begin
                  creditReserve[rxSnp][resourcePlane].delete(i);
                  break;
                end 
              end 
              chiRequestNodeSeqItemConverter::toClassSnpFlit(chiStructHandle,chiRequestNodeTxHandle); // SIM-FIX: a snoop flit was decoded as a response flit
              if(snpLcrdDistribution.status == process::SUSPENDED) begin 
                snpLcrdDistribution.resume();
              end 
              implementSnoop(chiRequestNodeTxHandle); // COMPILE-FIX: serviceSnp does not exist; implementSnoop is the snoop handler
            end 
          join
        end 
      end 
      begin  
        forever begin
          fork
            begin 
              int credit;
              $display($time,"thread created");

            //  respLcrdDistribution = process::self;
              if(checkForCreditReserve(rxResp)==0) begin
                $display("hey suspending %p",creditReserve[rxResp][0]);
                rxRespFifo.put(credit);
              end 

              chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveLcrd(numOfCyclesPerCreditRelease); // COMPILE-FIX: SnpDriveLcrd needs a resource plane; this is the RSP credit thread
              rxRespFifo.put(1); // SIM-FIX: was [rxSnp]; the RX RSP thread waits on [rxResp], so it never rand
              $display($time,"i am sending lcrdn no issues  used is %d",rxRespFifo.used);
              if(rxRespThread.status ==process::SUSPENDED) begin 
                rxRespThread.resume();
              end 
            end 
          join
        end
      end 
      begin
        forever begin
          fork
            begin 
              chiStruct chiStructHandle;
              chiRequestNodeTx chiRequestNodeTxHandle;
              int resourcePlane;
              int credit;
              chiRequestNodeTxHandle = chiRequestNodeTx :: type_id :: create("respTx");
              rxRespThread = process::self;
              if(checkForCreditAvailability(rxResp) ==0) begin //full credit
                rxRespFifo.peek(credit);
              end 
              chiRxRespChannelSemaphore.get(1);
              chiRequestNodeDriverBfmHandle.chiRequestNodeRespGetFlit(chiStructHandle);
              chiRxRespChannelSemaphore.put(1);

              rxRespFifo.get(credit);
              //creditReserve[rxResp][0].delete(0); // SIM-FIX: was [rxSnp]; this consumes the RSP credit
              chiRequestNodeSeqItemConverter::toClassRespFlit(chiStructHandle,chiRequestNodeTxHandle);
              chiRespQueue.push_back(chiRequestNodeTxHandle); // SIM-FIX: nothing ever filled chiRespQueue, so every pop_front after await() got null
              if(respLcrdDistribution.status == process::SUSPENDED) begin 
             //   respLcrdDistribution.resume();
              end 
            end // COMPILE-FIX: the thread's "begin" was never closed
          join
        end 
      end
      begin 
        forever begin
          fork
            begin     
              rxDataLcrdDistribution = process::self;
              if(creditReserve[rxData][0].exists(0)==1) begin
                rxDataLcrdDistribution.suspend();
              end 
              chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveLcrd(numOfCyclesPerCreditRelease);
              creditReserve[rxData][0][0]=1;
            end 
          join
        end //start snp thread 
      end
      begin 
        forever begin 
          fork 
            begin 
              //txReqLcrdThread = process:: self(); // COMPILE-FIX: moved below the declarations
              chiRequestNodeTx chiRequestNodeTxHandle;
              chiStruct chiStructHandle;
              int resourcePlane;
              txReqLcrdThread = process:: self();
              chiRequestNodeTxHandle = chiRequestNodeTx :: type_id :: create("reqlcrdact");
              if(checkForCreditAvailability(txReq) == 0) begin            
                txReqLcrdThread.suspend();
              end 
              chiRequestNodeDriverBfmHandle.chiRequestNodeReqGetLcrd(chiStructHandle);
              for(int i=0;i<NUM_RP_REQ;i++) begin 
                if(chiStructHandle.TXREQLCRDV[i]==1) begin
                  resourcePlane=i;
                  break;
                end 
              end 
              for(int i=0;i<15;i++) begin
                if(creditReserve[txReq][resourcePlane].exists(i) ==0) begin
                  creditReserve[txReq][resourcePlane][i]=1;
                  break;
                end 
              end 
            end 
          join
        end 
      end 
      begin 
        forever begin 
          fork
            begin 
              chiStruct chiStructHandle; // COMPILE-FIX: identifiers below were lower case (SV is case-sensitive); declaration moved first
              txDataLcrdThread = process ::self();
              if(creditReserve[txData][0].exists(0) == 1) begin            
                txDataLcrdThread.suspend();
              end 
              chiRequestNodeDriverBfmHandle.chiRequestNodeDataGetLcrd(chiStructHandle);
              creditReserve[txData][0][0]=1;
            end 
          join
        end 
      end 
      begin
        forever begin
          fork 
            begin 
              chiStruct chiStructHandle; // COMPILE-FIX: identifiers below were lower case; declaration moved first
              txRespLcrdThread = process ::self();
              if(creditReserve[txResp][0].exists(0) == 0) begin            
                txRespLcrdThread.suspend();
              end 
              chiRequestNodeDriverBfmHandle.chiRequestNodeRespGetLcrd(chiStructHandle);
              creditReserve[txResp][0][0]=1;
            end 
          join
        end
      end 
    join_any // SIM-FIX: was join, which never returned because every other thread runs forever
    disable fork; // SIM-FIX: reset seen: stop all threads (and requests in flight)
    for(int i=0;i<chiRequestNodeAgentConfigHandle.localProcessorCount;i++) begin 
      chiRequestNodeLocalProcessorHandle[i].applyBootSetting(chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[i]);
    end 
  end 
endtask 


`endif 
