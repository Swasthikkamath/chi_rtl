`ifndef CHIREQUESTNODEDRIVERPROXY_INCLUDED
`define CHIREQUESTNODEDRIVERPROXY_INCLUDED 

class chiRequestNodeDriverProxy extends uvm_driver#(chiRequestNodeTx);
  `uvm_component_utils(chiRequestNodeDriverProxy)

  virtual chiRequestNodeDriverBfm chiRequestNodeDriverBfmHandle;

  static longint tgtIdQueue[homeNodeTypeEnum][][$];
  longint typeBasedAddressPartition[homeNodeTypeEnum][$];
  int numOfAddress[homeNodeTypeEnum];
  int numOfAddressPerType[homeNodeTypeEnum][numOfHnf];
  chiRequestNodeAgentConfig chiRequestNodeAgentConfigHandle;
  chiRequestNodeLocalProcessor chiRequestNodeLocalProcessorHandle[]; 
  semaphore chiTxDatChannelSemaphore,chiRxDatChannelSemaphore,chiTxRespChannelSemaphore,chiTxReqChannelSemaphore;
  semaphore chiRxRespChannelSemaphore;
  uvm_tlm_fifo #(chiRequestNodeTx) chiRequestNodeTxDataBuffer;
  int creditCountForOutboundLink[channelNameEnum];
  bit[1:0] writeThrough;
  bit evict;

  bit[MAXGRANULESIZE-1:0] evictionData;;
  bit[ADDRESSWIDTH-1:0]evictionAddress;
  bit writeAllocate;
  bit innerWriteAllocate;
  bit readAllocateOnMiss;
  bit needAuthority;
  bit[$clog2(chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle.dataNumOfWays)-1:0]missedWay;
  process rxDataLcrdDistribution;
  process rxRespThread;
  process txReqLcrdThread,txRespLcrdThread,txDataLcrdThread;
  process respLcrdDistribution;
  process snpLcrdDistribution;
  process rxSnpThread;
  chiStateEnum snpDirectory[int][set][tag];
  chiRequestNodeTx chiRespQueue[$]; 
  bit creditReserve[channelNameEnum][NUM_RP_SNP][int]; //can use if is_exist to determine credit is given or not 
  extern function new(string name="chiRequestNodeDriverProxy",uvm_component parent=null);
  extern virtual function void build_phase(uvm_phase phase);
  extern virtual task run_phase(uvm_phase phase);
  extern virtual function int  applyRnSam(longint physicalAddress);
  extern virtual function void addressPartition();
  extern virtual function void setUpTgtIdQueue();
  extern virtual function void constructSequenceItemHandle(chiRequestNodeTx chiRequestNodeTxHandle,bit evict,bit needAuthority,bit writeMiss,bit[1:0] writeThrough); 
  extern virtual function bit checkForCreditReserve(channelNameEnum channelNameEnumHandle);
  extern virtual function bit checkForCreditAvailability(channelNameEnum channelNameEnumHandle);
  extern virtual function void updateSnpDirectory(chiRequestNodeTx chiRequestNodeTxHandle,chiStateEnum chiStateEnumHandle,longint physicalAddress);
  extern virtual function void implementSnoop(chiRequestNodeTx chiRequestNodeTxHandle);
endclass

function void implementSnoop(chiRequestNodeTx chiRequestNodeTxHandle);
  bit allInvalid=1;
  bit[NODEID_Width-1:0]src,tgt; //with respect to resp from rn to tgt 
  bit[NODEID_Width-1:0]fwdSrc,fwdTgt,fwdTxnId;
  bit[NODEID_Width]homeNodeId;
  bit dataResp;
  bit hasDirty;
  chiStateEnum chiStateEnumHandle;
  chiRequestNodeTx chiRequestNodeTxHandle1,chiRequestNodeTxHandle2;
  bit dirtyRespToHn;
  chiStateEnum lpidStates[$];
  int lpidIndexQueue[$];
  int lpidDirtyIndex[$];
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
      if(chiRequestNodeTxHandle.retToSrc) begin 
        hasDirty=1;
      end
      else if(chiRequestNodeLocalProcessorHandle[i].getCacheState(chiRequestNodeTxHandle.snpAddr) inside {chiStateSD,chiStateUD})begin 
        hasDirty=1;
      end 
    end 
  end 


  if(chiRequestNodeTxHandle.snpOpcode inside {snpSharedFwd,snpCleanFwd,snpOnceFwd,snpNotSharedDirtyFwd,snpPrefereUniqueFwd,snpUniqueFwd}) begin 
    fwdSrc = chiRequestNodeAgentConfigHandle.rnNodeId;
    fwdTgt = chiRequestNodeTxHandle.FwdNID;
    fwdTxnId = chiRequestNodeTxHandle.FwdTxnId;
    homeNodeId =  chiRequestNodeTxHandle.snpSrcID;
    
  end 
  else begin 
    src = chiRequestNodeAgentConfigHandle.rnNodeId;
    tgt = chiRequestNodeTxHandle.snpSrcId;
  end
 
  if(hasDirty)begin 
    dataResp =1;
  end 

  if(allInvalid) begin 
    if(creditReserve[txResp][0].is_exist(0)==0) begin 
       txResplcrdthread.await();
    end 
    chiRequestNodeTxHandle.snpResp = 0;
    chiRequestNodeTxHandle.snpOpcode =1;
     
                     //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
    chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
    creditReserve[txresp][0].delete(0);
    if(txResplcrdthread.status == SUSPENDED) begin 
      txResplcrdthread.resume();
    end 
    chiTxRespChannelSemaphore.get(1);
    chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
    chiTxRespChannelSemaphore.put(1);
  end 


  lpidIndexQueue =  lpidStates.find_index with{item inside {chiStateSD,chiStateSC,chiStateUD,chiStateUC}};
  lpidDirtyIndex = lpidStates.find_index with{item inside{chiStateUD,chiStateSD}};

  std::randomize(dirtyRespToHn);

  if(chiRequestNodeTxHandle.snpOpcode inside {snpSharedFwd,snpShared}) begin
    if(dataResp ==1) begin 
      if(lpidDirtyIndex.size()>0) begin 
        if(dirtyRespToHn ==1 ) begin //pd to hn not original requester  
          chiRequestNodeTxHandle1.dataResp=1;
          chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
          chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
          chiRequestNodeTxHandle2.dataResp= 5;
          chiRequestNodeTxHandle2.dataFwdState =1;
          chiRequestNodeTxHandle2.dataOpcode = 1;//snprespdata;
          chiRequestNodeTxHandle2.data = chiRequestNodeTxHandle1.data;
        end 
        else begin 
          chiRequestNodeTxHandle1.dataResp=5;
          chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
          chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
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
        chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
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
      chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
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
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
          chiRequestNodeTxHandle2.dataResp= 5; 
          chiRequestNodeTxHandle2.dataFwdState =1;
          chiRequestNodeTxHandle2.dataOpcode = 1;//snprespdata;
          chiRequestNodeTxHandle2.data = chiRequestNodeTxHandle1.data;
        end 
        else begin 
          chiRequestNodeTxHandle1.dataResp=1;
          chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
          chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSd);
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
        chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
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
      chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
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

  if(chiRequestNodeTxHandle.snpOpcode inside {snpUNiqueFwd,snpUnique}) begin
    if(chiRequestNodeTxHandle.snpOpcode == snpUNiqueFwd) begin 
      if(lpidDirtyIndex.size()>0) begin 
          chiRequestNodeTxHandle1.dataResp=6;
          chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
          chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
          chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
          chiRequestNodeTxHandle2.rspResp= 0;
          chiRequestNodeTxHandle2.rspFwdState =1;
          chiRequestNodeTxHandle2.rspOpcode = 1;//snprespdata;
      end 
      else begin 
        chiRequestNodeTxHandle1.dataResp=2;
        chiRequestNodeTxHandle1.dataOpcode = 'h 6; // fwded opcode 
        chiRequestNodeTxHandle1.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
        chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
        chiRequestNodeTxHandle2.rspResp= ;
        chiRequestNodeTxHandle2.rspFwdState = 1; 
        chiRequestNodeTxHandle2.rspOpcode = 1;//snprespdata;
      end 
    end 
    else begin 
      chiRequestNodeTxHandle2.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
      chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].updateCacheState(chiRequestNodeTxHandle.snpAddr,chiStateSc);
      chiRequestNodeTxHandle2.rspResp=; // take satte from lpid directly
      chiRequestNodeTxHandle2.rspFwdState = 1;
      chiRequestNodeTxHandle2.rspOpcode = 1;
    end 
  end 

  if(chiRequestNodeTxHandle.snpOpcode inside {snpCleanShared}) begin 
    if(lpidDirtyIndex.size()>0) begin 
      chiRequestNodeTxHandle2.dataOpcode =1;
      chiRequestNodeTxHandle2.data = chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].returnCacheBlock(chiRequestNodeTxHandle.snpAddr);
      if(chiRequestNodeLocalProcessorHandle[lpidDirtyIndex[0]].getCacheState(chiRequestNodeTxHandle.snpAddr == chiStateSD)) begin 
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
        chiRequestNodeTxHandle2.dataResp=; // look at state and update 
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



endfunction 
function void chiRequestNodeDriverProxy :: updateSnpDirectory(chiRequestNodeTx chiRequestNodeTxHandle,chiStateEnum chiStateEnumHandle,longint physicalAddress);
  int minIndex = chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($size(dataCache[0],1))-1;
  int tagStartingIndex = setEndingIndex +1;
  int tagEndingIndex = (2**(requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize))-1;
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
  for(int i=0; i< 15;i++)begin  //0th index checked for all rp's to provide fair chance for all resource plane 
    for(int j=0;j<NUM_RP_SNP;j++) begin 
        if(creditReserve[channelNameEnumHandle][i].is_exist(j)==0) begin
          continue;
        end 
        else begin 
          return 1;
        end 
    end 
  end 
  return 0

endfunction 

function bit chiRequestNodeDriverProxy::checkForCreditReserve(channelNameEnum channelNameEnumHandle);
   for(int i=0; i< 15;i++)begin  //0th index checked for all rp's to provide fair chance for all resource plane 
    for(int j=0;j<NUM_RP_SNP;j++) begin 
        if(creditReserve[channelNameEnumHandle][i].is_exist(j)==1) begin
          continue;
        end 
        else begin 
          return 1;
        end 
    end 
  end 
  return 0
endfunction 

function void chiRequestNodeDriverProxy :: constructSequenceItemHandle(chiRequestNodeTx chiRequestNodeTxHandle,longint address,bit evict,bit needAuthority,bit writeMiss,bit[1:0] writeThrough); 
  bit deviceOrNormal;
  int startingIndex;
  int endingIndex;
  startingIndex = $clog2((pageSize * 1024));
  
  foreach(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i]) begin 
    
    if(address[startingIndex +:(ADDRESSWIDTH-$clog2((pageSize * 1024)))] == chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].physicalAddress[startingIndex +:(ADDRESSWIDTH-$clog2((pageSize * 1024)))] begin 
      if(chiRequestNodeAgentConfigHandle[requester].chiRequestNodeSamConfigHandle[count-1].homeNodeTypeEnumHandle == HNF) begin 
         deviceOrNormal =0;
      end 
      else begin
        deviceOrNormal =1;
      end 
    end 
  end 
  if(evict ==1) begin 
    std::randomize(chiRequestNodeTxHandle.reqOpcode) inside{writeEvictFull,evict,writeBackFull,writeCleanFull}; //ptl will add later 
    if(writeThrough inside {0,1}) begin 
      chiRequestNodeTxHandle.MemAttr[0] =1;
    end
    chiRequestNodeTxHandle.txData = evictionData;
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
    chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(address);
    if(chiStateEnumHandle inside {chiStateSD,chiStateSC}) begin 
      std::randomize(chiRequestNodeTxHandle.reqOpcode) inside{readUnique,cleanUnique,makeUnique};
    end 
    if(chiStateEnumHandle inside {chiStateI}) begin 
      if(innerWriteAllocate==1)
        std::randomize(chiRequestNodeTxHandle.reqOpcode) inside{readUnique};
      else 
        std::randomize(chiRequestNodeTxHandle.reqOpcode) inside{readOnce};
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
    std::randomize(chiRequestNodeTxHandle.reqOpcode) inside{writeThrough};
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

function void chiRequestNodeDriverProxy :: addressPartition();
  foreach(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i]) begin 
    if(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].homeNodeTypeEnumHandle == HNF) begin 
      typeBasedAddressPartition[HNF].push_back(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].physicalAddress);
      numOfAddress[HNF]++;
    end 
    else if(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].homeNodeTypeEnumHandle == HNI) begin 
      typeBasedAddressPartition[HNI].push_back(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].physicalAddress);
      numOfAddress[HNI]++;
    end 
    else begin
      typeBasedAddressPartition[MN].push_back(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].physicalAddress);
      numOfAddress[MN]++;
    end 
  end 
  foreach(numOfAddressPerType[i]) begin 
    if(i == HNF) begin 
      for(int j=0;j<numOfHnf;j++)
        numOfAddressPerType[i][j] = (numOfAddress[HNF]/numOfHnf);
      if(numOfAddress[i] % numOfHnf !=0) begin 
        numOfAddressPerType[i][numOfHnf-1] = numOfAddressPerType[i][numOfHnf-1]+numOfAddress[i] % numOfHnf;
      end 
    end 
    else if(i==HNI) begin 
      for(int j=0;j<numOfHni;j++)
        numOfAddressPerType[i][j] = (numOfAddress[HNI]/numOfHni);
      if(numOfAddress[i] % numOfHni !=0) begin 
        numOfAddressPerType[i][numOfHni-1] = numOfAddressPerType[i][numOfHni-1]+numOfAddress[i] % numOfHni;
      end 
    end 
    else begin 
      for(int j=0;j<numOfMn;j++)
        numOfAddressPerType[i][j] = (numOfAddress[MN]/numOfMn);
      if(numOfAddress[i] % numOfMn !=0) begin 
        numOfAddressPerType[i][numOfMn-1] = numOfAddressPerType[i][numOfMn-1]+numOfAddress[i] % numOfMn;
      end 
    end 
  end 
endfunction 
function void chiRequestNodeDriverProxy :: setUpTgtIdQueue();
  addressPartition();
  foreach(tgtIdQueue[i]) begin
    if(i == HNF) begin 
      for(int j=0;j<numOfHnf ;j++) begin 
        for(int k =0 ;k < numOfAddressPerType[i][j];k++) begin
           tgtIdQueue[i][j].push_back(typeBasedAddressPartition[i].pop_front());
        end 
      end 
    end 
    else if(i==HNI)begin 
     for(int j=0;j<numOfHni ;j++) begin 
        for(int k =0 ;k < numOfAddressPerType[i][j];k++) begin
           tgtIdQueue[i][j].push_back(typeBasedAddressPartition[i].pop_front());
        end 
      end 
    end 
    else begin 
      for(int j=0;j<numOfMn ;j++) begin 
        for(int k =0 ;k < numOfAddressPerType[i][j];k++) begin
           tgtIdQueue[i][j].push_back(typeBasedAddressPartition[i].pop_front());
        end 
      end   
    end 
  end 
endfunction 

function int chiRequestNodeDriverProxy :: applyRnSam(longint physicalAddress);
  setUpTgtIdQueue();
  foreach(tgtIdQueue[i,j])begin 
    for(int k=0;k<(tgtIdQueue[i][j].size());k++)begin 
       if(tgtIdQueue[i][j][k] == physicalAddress)begin 
         return chiRequestNodeAgentConfigHandle.hnfNodeIdConfig[i][j]; 
       end 
    end 
  end 
endfunction 
function chiRequestNodeDriverProxy :: new(string name="chiRequestNodeDriverProxy",uvm_component parent=null);
  super.new(name,parent);
endfunction 

function void chiRequestNodeDriverProxy::build_phase(uvm_phase phase);
//get the config here 
  if(!(uvm_config_db #(chiRequestNodeAgentConfig)::get(this,"","chiRequestNodeAgentConfig",chiRequestNodeAgentConfigHandle)))begin 
    `uvm_fatal("DRIVER PROXY","FAILED TO GET CONFIG")
  end 

  chiRequestNodeLocalProcessorHandle = new[chiRequestNodeAgentConfigHandle.localProcessorCount];
  foreach(chiRequestNodeLocalProcessorHandle[i])begin 
    chiRequestNodeLocalProcessorHandle[i] = chiRequestNodeLocalProcessor :: type_id :: create($sformatf("chiRequestNodeLocalProcessorHandle[%d]",i));
    chiRequestNodeLocalProcessorHandle[i].createCache(chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[i],0);
  end 
  chiRequestNodeDriverBfmHandle = chiRequestNodeAgentConfigHandle.chiRequestNodeDriverBfmHandle;

  foreach(tgtIdQueue[i])begin 
    if(i == HNF) begin 
      tgtIdQueue[HNF] = new[numOfHnf];
    end 
    else if(i == HNI) begin 
      tgtIdQueue[HNI] = new[numOfHni];
    end 
    else if(i == MN) begin 
      tgtIdQueue[MN] = new[numOfMn];
    end 
  end 
  chiRequestNodeTxDataBuffer = new("txDataBuffer",NUMOFOUTSTANDINGTRANSACTION);
  chiTxReqChannelSemaphore  = new(1);
  chiTxDatChannelSemaphore  = new(1);
  chiTxRespChannelSemaphore = new(1);
  chiRxSnpChannelSemaphore  = new(1);
  chiRxDatChannelSemaphore  = new(1);
  chiRxRespChannelSemaphore = new(1);
endfunction 

task chiRequestNodeDriverProxy::run_phase(uvm_phase phase);
 //implement the relationships between channel threads here and calling of the
 //task here 
  //
  //need a infinite thread which waits for reset to run booting of all local processors also when reset happens the upper threads should be killed and also its subprocessess too but after reset it should restart again
  process chiLinkTransferProcess;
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
          bit writeThrough;
          bit evict;
          bit[MAXGRANULESIZE-1:0] data;
          bit[ADDRESSWIDTH-1:0]evictAddress;
          bit allocate;
          bit needAuthority;
          bit readAllocateOnMiss;
          bit innerReadAllocate;
          process processReqThread,processTxDataThread,procesTxRespThread,processRxSnpThread,processRxDataThread,processRxRespThread;
          chiStruct chiStructHandle;
          //get the sequence item here 
          chiRequestNodeTx chiRequestNodeTxHandle; //need automatic handle or else same handle will be used for each outstanding thread if req handle will be used directly so to prevent that declaring automatic handle
          seq_item_port.get_next_item(chiRequestNodeTxHandle);
          physicalAddress = chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].translateVirtualAddress(chiRequestNodeTxHandle,chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[chiRequestNodeTxHandle.LPID],tlbHitOrMiss);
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
          else if(chiRequestNodeTxHandle.transTypeEnumHandle==read)
            dataHitOrMiss = chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].checkForBlock(physicalAddress,chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[chiRequestNodeTxHandle.LPID],chiRequestNodeTxHandle,readAllocateOnMiss,innerReadAllocate,evict,evictionAddress,evictionData,missedWay);
            if(dataHitOrMiss==1) begin 
              continue;
            end 
          end 
          
          applyRnSam(physicalAddress);        

          chiRequestNodeTxDataBuffer.put(chiRequestNodeTxHandle);
          // 
          fork
            begin  //req 
              processReqThread = process :: self();
              if(checkForCreditAvailability(txReq)==0) begin
                txReqLcrdThread.await();
              end 
              //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txReq,creditCountForOutboundLink[txReq]);               //not a good idea as for req resource plane is not considered  
              if(chiRequestNodeTxHandle.transTypeEnumHandle==write) begin 
                chiRequestNodeTx chiRequestNodeTxReqFlitHandle;
                chiRequestNodeTxDataBuffer.get(chiRequestNodeTxReqFlitHandle);
                if(evict==1) begin 
                    // hey deicide the opcode used here may be using inline 
                  constructSequenceItemHandle(chiRequestNodeTxHandle,evictionAddress,evict);
                  updateSnpDirectory(chiRequestNodeTxReqFlitHandle,chiStateI,physicalAddress);
                  chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updataCacheState(chiStateI,physicalAddress);
                  chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                  //got request related flit now should we initiated the bus for request flit ? or 
                  //initiate after acceptance use forking to create data flit and look for next request
                  for(int i=0;i<15;i++) begin  
                    for(int j=0;j<NUM_RP_REQ;j++) begin
                      if(creditReserve[txReq][j].is_exist(i)==1) begin 
                        chiStructHandle.TXREQFLITR[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==SUSPENDED) begin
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
                         //drive the data here 
               //         chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                        if(creditReserve[txData][0].is_exist(0)==0) begin 
                          txdatalcrdthread.await();
                        end 
                        chiRequestNodeTxHandle.dataOpcode = 'h2;
                        if(chiRequestNodeTxReqFlitHandle.reqOpcode == writeCleanFull) begin 
                          chiStateEnum chiStateEnumHandle;
                          chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(evictionAddress);
                          if(chiStateEnumHandle == chiStateI) begin //must be i,sc or uc 
                            chiRequestNodeTxHandle.dataResp =0;
                          end 
                          else if(chiStateEnumHandle == chiStateUc) begin 
                            chiRequestNodeTxHandle.dataResp =2;
                          end 
                          else if(chiStateEnumHandle == chiStateSc)begin 
                            chiRequestNodeTxHandle.dataResp =1;
                          end 
                          else if(chiStateEnumHandle == chiStateSd) begin 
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
                        if(txDatalcrdthread.status==SUSPENDED) begin 
                          txDataLcrdThread.resume();
                        end 
                        chiTxDatChannelSemaphore.get(1); 
                        chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                        chiTxDatChannelSemaphore.put(1);
                        if(chiRequestNodeTxReqFlitHandle.ExpCompAck ==1 && chiRequestNodeTxReqFlitHandle.reqOpcode == writeEvictOrEvict ) begin
                          chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(evictionAddress); // need to check alignment 
                          if(chiStateEnumHandle == chiStateI) begin
                            chiRequestNodeTxHandle.rspResp =0;
                          end 
                          chiRequestNodeTxHandle.rspOpcode = 'h2; 
                          if(creditReserve[txResp][0].is_exist(0)==0) begin 
                            txResplcrdthread.await();
                          end 
                          //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
                          chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                          creditReserve[txresp][0].delete(0);
                          if(txResplcrdthread.status == SUSPENDED) begin 
                            txResplcrdthread.resume();
                          end 
                          chiTxRespChannelSemaphore.get(1);
                          chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
                          chiTxRespChannelSemaphore.put(1);
                        end 
                      end 
                      else begin  //4 
                        chiStateEnum chiStateEnumHandle;
                        //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
                        if(creditReserve[txResp][0].is_exist(0)==0) begin 
                            txResplcrdthread.await();
                        end 
                        chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(evictionAddress); // need to check alignment 
                        if(chiStateEnumHandle == chiStateI) begin
                          chiRequestNodeTxHandle.rspResp =0;
                        end 
                        else if(chiStateEnumHandle == chiStateUc) begin 
                          chiRequestNodeTxHandle.rspResp =2;
                        end 
                        else if(chiStateEnumHandle == chiStateSc)begin 
                          chiRequestNodeTxHandle.rspResp =1;
                        end 
                        else if(chiStateEnumHandle == chiStateSd) begin 
                          chiRequestNodeTxHandle.rspResp = 7;
                        end 
                        else begin 
                          chiRequestNodeTxHandle.rspResp = 6;
                        end 
                        chiRequestNodeTxHandle.rspOpcode = 'h2; 
                        chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                        creditReserve[txresp][0].delete(0);
                        if(txResplcrdthread.status == SUSPENDED) begin 
                            txResplcrdthread.resume();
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
                      if(creditReserve[txReq][j].is_exist(i)==1) begin 
                        chiStructHandle.TXREQFLITR[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==SUSPENDED) begin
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
                       chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updataCacheState(chiStateUD,physicalAddress);
                  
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
                      if(creditReserve[txReq][j].is_exist(i)==1) begin 
                        chiStructHandle.TXREQFLITR[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==SUSPENDED) begin
                    txReqLcrdThread.resume();
                  end 
                  chiTxReqChannelSemaphore.get(1);
                  chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                  chiTxReqChannelSemaphore.put(1);
                  fork 
                    begin
                      if(creditReserve[rxData][0].is_exist(0)==0)begin 
                        if(rxDataLcrdDistribution.status==SUSPENDED) begin 
                         rxDataLcrdDistribution.resume();     
                        end 
                        else begin 
                          rxDataLcrdDistribution.await();
                        end 
                      end
                      chiRxDatChannelSemaphore.get(1);
                      chiRequestNodeDriverBfmHandle.chiRequestNodeReqDataDriveFlit(chiStructHandle);
                      chiRxDatChannelSemaphore.put(1);
                      //cache update here for lpid 
                      //call updation task how to update the blco (4 bytes);
                      //call wrute task
                      chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updataCacheBlock(physicalAddress,chiRequestNodeTxHandle.data,missedWay);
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
                      if(creditReserve[txReq][j].is_exist(i)==1) begin 
                        chiStructHandle.TXREQFLITR[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==SUSPENDED) begin
                    txReqLcrdThread.resume();
                  end 
                  chiTxReqChannelSemaphore.get(1);
                  chiRequestNodeDriverBfmHandle.chiRequestNodeReqDriveFlit(chiStructHandle);
                  chiTxReqChannelSemaphore.put(1);
                  fork 
                   begin 
                    rxRespThread.await();
                    chiRequestNodeTxHandle =  chiRespQueue.pop_front();
                    if((chiRequestNodeTxHandle.rspOpcode == 'h 6 || chiRequestNodeTxHandle.rspOpcode== 'h 5 ) && (chiRequestNodeTxHandle.rspErr ==0) ) begin
                      fork
                        begin 
                        // chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                         if(creditReserve[txData][0].is_exist(0)==0) begin 
                          txdatalcrdthread.await();
                         end 
                         chiRequestNodeTxHandle.dataOpcode = 'h3;
                         chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(evictionAddress);
                         if(chiStateEnumHandle == chiStateI) begin //must be i,sc or uc 
                          chiRequestNodeTxHandle.dataResp =0;
                         end 
                         else if(chiStateEnumHandle == chiStateUc) begin 
                          chiRequestNodeTxHandle.dataResp =2;
                         end 
                         else if(chiStateEnumHandle == chiStateSc)begin 
                          chiRequestNodeTxHandle.dataResp =1;
                         end 
                         else if(chiStateEnumHandle == chiStateSd) begin 
                           chiRequestNodeTxHandle.dataResp = 7;
                         end 
                         else begin 
                          chiRequestNodeTxHandle.dataResp = 6;
                         end 
                         creditReserve[txData][0].delete(0);
                         if(txDatalcrdthread.status==SUSPENDED) begin 
                            txDataLcrdThread.resume();
                         end
                        chiTxDatChannelSemaphore.get(1);
                        chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiRequestNodeTxHandle);
                        chiTxDatChannelSemaphore.put(1);
                       end 
                       begin
                         chiRequestNodeTx chiRequestNodeTxHandle;
                         chiStruct chiStructHandle;
                         if((chiRequestNodeTxReqFlitHandle.reqOpcode = writeUniqueFull || chiRequestNodeTxReqFlitHandle.reqOpcode==writeNoSnpFull) && (chiRequestNodeTxReqFlitHandle.ExpCompAck) )begin 
                           chiRequestNodeTxHandle = chiRequestNodeTx :: type_id :: create("rsp tx"); 
                           if(creditReserve[txResp][0].is_exist(0)==0) begin 
                             txresplcrdthread.await();
                           end 
                           
                           //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                           chiRequestNodeTxHandle.rspOpcode = 'h2;
                           chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                           creditReserve[txResp][0].delete(0);
                           if(txDatalcrdthread.status==SUSPENDED) begin 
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
                longint countIndex[$];
                chiStruct chiStructHandle;
                startingIndex = $clog2((pageSize * 1024));
                
                if(evict == 1) begin 

                  constructSequenceItemHandle(chiRequestNodeTxHandle,evictionAddress,evict);
                  updateSnpDirectory(chiRequestNodeTxReqFlitHandle,chiStateI,physicalAddress);
                  chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updataCacheState(chiStateI,physicalAddress);
                  chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                  //got request related flit now should we initiated the bus for request flit ? or 
                  //initiate after acceptance use forking to create data flit and look for next request
                  for(int i=0;i<15;i++) begin  
                    for(int j=0;j<NUM_RP_REQ;j++) begin
                      if(creditReserve[txReq][j].is_exist(i)==1) begin 
                        chiStructHandle.TXREQFLITR[j]=1;
                        creditReserve[txReq][j].delete(i);
                        break;
                      end 
                    end 
                  end 
                  if(txReqLcrdThread.status==SUSPENDED) begin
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
                         //drive the data here 
               //         chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                        if(creditReserve[txData][0].is_exist(0)==0) begin 
                          txdatalcrdthread.await();
                        end 
                        chiRequestNodeTxHandle.dataOpcode = 'h2;
                        if(chiRequestNodeTxReqFlitHandle.reqOpcode == writeCleanFull) begin 
                          chiStateEnum chiStateEnumHandle;
                          chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(evictionAddress);
                          if(chiStateEnumHandle == chiStateI) begin //must be i,sc or uc 
                            chiRequestNodeTxHandle.dataResp =0;
                          end 
                          else if(chiStateEnumHandle == chiStateUc) begin 
                            chiRequestNodeTxHandle.dataResp =2;
                          end 
                          else if(chiStateEnumHandle == chiStateSc)begin 
                            chiRequestNodeTxHandle.dataResp =1;
                          end 
                          else if(chiStateEnumHandle == chiStateSd) begin 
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
                        if(txDatalcrdthread.status==SUSPENDED) begin 
                          txDataLcrdThread.resume();
                        end 
                        chiTxDatChannelSemaphore.get(1);
                        chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                        chiTxDatChannelSemaphore.put(1);
                        if(chiRequestNodeTxReqFlitHandle.ExpCompAck ==1 && chiRequestNodeTxReqFlitHandle.reqOpcode == writeEvictOrEvict ) begin
                          chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(evictionAddress); // need to check alignment 
                          if(chiStateEnumHandle == chiStateI) begin
                            chiRequestNodeTxHandle.rspResp =0;
                          end 
                          chiRequestNodeTxHandle.rspOpcode = 'h2; 
                          if(creditReserve[txResp][0].is_exist(0)==0) begin 
                            txResplcrdthread.await();
                          end 
                          //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
                          chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                          creditReserve[txresp][0].delete(0);
                          if(txResplcrdthread.status == SUSPENDED) begin 
                            txResplcrdthread.resume();
                          end 
                          chiTxRespChannelSemaphore.get(1);
                          chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
                          chiTxRespChannelSemaphore.put(1);
                        end 
                      end 
                      else begin  //4 
                        chiStateEnum chiStateEnumHandle;
                        //chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txResp,creditCountForOutboundLink[txResp]);
                        if(creditReserve[txResp][0].is_exist(0)==0) begin 
                            txResplcrdthread.await();
                        end 
                        chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(evictionAddress); // need to check alignment 
                        if(chiStateEnumHandle == chiStateI) begin
                          chiRequestNodeTxHandle.rspResp =0;
                        end 
                        else if(chiStateEnumHandle == chiStateUc) begin 
                          chiRequestNodeTxHandle.rspResp =2;
                        end 
                        else if(chiStateEnumHandle == chiStateSc)begin 
                          chiRequestNodeTxHandle.rspResp =1;
                        end 
                        else if(chiStateEnumHandle == chiStateSd) begin 
                          chiRequestNodeTxHandle.rspResp = 7;
                        end 
                        else begin 
                          chiRequestNodeTxHandle.rspResp = 6;
                        end 
                        chiRequestNodeTxHandle.rspOpcode = 'h2; 
                        chiRequestNodeSeqItemConverter::fromClassRespFlit(chiRequestNodeTxHandle,chiStructHandle);
                        creditReserve[txresp][0].delete(0);
                        if(txResplcrdthread.status == SUSPENDED) begin 
                            txResplcrdthread.resume();
                        end 
                        chiTxRespChannelSemaphore.get(1);
                        chiRequestNodeDriverBfmHandle.chiRequestNodeRespDriveFlit(chiStructHandle);
                        chiTxRespChannelSemaphore.put(1);
                      end 
                
                    end
                end 
                updateSnpDirectory(chiRequestNodeTxReqFlitHandle,chiStateI,evictAddress);
                chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updataCacheState(chiRequestNodeTxHandle,chiStateI,evictAddress);
                   
                foreach(chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[requester]) begin 
                  if(physicalAddress[startingIndex +:(ADDRESSWIDTH-$clog2((pageSize * 1024)))] == chiRequestNodeAgentConfigHandle.chiRequestNodeSamConfigHandle[i].physicalAddress[startingIndex +:(ADDRESSWIDTH-$clog2((pageSize * 1024)))] begin 
                    countIndex=chiRequestNodeAgentConfigHandle[requester].chiRequestNodeSamConfigHandle.find_first_index with(item.physicalAddress == physicalAddress);
                      if(chiRequestNodeAgentConfigHandle[requester].chiRequestNodeSamConfigHandle[countIndex[0]].homeNodeTypeEnumHandle == HNF) begin 
                          deviceOrNormal =0;
                      end 
                      else begin
                          deviceOrNormal =1;
                      end 
                      end 
                    end       
                
                if(innerReadAllocate==1) begin 
                  std::randomize(chiRequestNodeTxHandle.reqOpcode) inside{readClean,readShared};
                  chiRequestNodeTxHandle.MemAttr
                end  
                else begin
                  std::randomize(chiRequestNodeTxHandle.reqOpcode) inside{readOnce};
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
                    if(creditReserve[rxData][0].is_exist(0)==0)begin 
                      if(rxDataLcrdDistribution.status==SUSPENDED) begin 
                        rxDataLcrdDistribution.resume();     
                      end 
                      else begin 
                        rxDataLcrdDistribution.await();
                      end 
                    end
                    chiRxDatChannelSemaphore.get(1);
                    chiRequestNodeDriverBfmHandle.chiRequestNodeReqDataDriveFlit(chiStructHandle);
                    chiRxDatChannelSemaphore.put(1);
                        //call to class 
                        //cache update here for lpid 
                    if(!(reqOpcode==readOnce || reqOpcode==readNoSnp)) begin 
                      updateSnpDirectory(chiRequestNodeTxReqFlitHandle,chiRequestNodeTxHandle.dataResp,physicalAddress);
                      chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updataCacheState(chiRequestNodeTxHandle.dataResp,physicalAddress);
                      chiRequestNodeLocalProcessorHandle[chiRequestNodeTxReqFlitHandle.LPID].updataCacheBlock(physicalAddress,chiRequestNodeTxHandle.data,missedWay);
                    end 

                  end  
                join_none 
              end 
              else if (chiRequestNodeTxHandle.transTypeEnumHandle==cmo) begin
                //here the current state of the requested copy too matters hm 
                chiStateEnum chiStateEnumHandle;
                int resourcePlane;
                chiStateEnumHandle = chiRequestNodeLocalProcessorHandle[chiRequestNodeTxHandle.LPID].getCacheState(physicalAddress);
                if(chiStateEnumHandle == chiStateUc || chiStateEnumHandle == chiStateSc) begin 
                  std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside{cleanShared}}; //should we consider persist here ??
                end 
                else if(chiStateEnumHandle == chiStateI) begin
                  std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside{cleanInvalid}};
                end 
                chiRequestNodeTxHandle.MemAttr=4'd 7; 
                chiRequestNodeTxHandle.snpAttr =1;
                chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                for(int i=0;i<15;i++) begin 
                  for(int j=0;j<NUM_RP_REQ;j++) begin 
                    if(creditReserve[txReq][j].is_exist(i)==1) begin 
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
                  if(creditReserve[txReq][resourcePlane].is_exist(i)==1) begin 
                    creditReserve[txReq][resourcePlane].delete(i);
                    break;
                  end 
                end 
                rxRespThread.await();
                chiRequestNodeTxHandle =  chiRespQueue.pop_front();
                if()begin //based on opcode do some work 

                end 
              end 
              else if(chiRequestNodeTxHandle.transTypeEnumHandle==atomic) begin 
                int localProcesor;
                chiStateEnum chiStateEnumHandle;
                //randommizr the opcode and then decide whether to wait for read data
               //hm here we should when to capture the read data right i think except for store all will have read thread so we should take care of that too 
               //based on decided opcode lets work out spawning/forking of threads // and also invalidate the local copy if present and use it as data if necessary if not present use data from randomized part 
                std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {atomicStoreAdd,atomicStoreClr,atomicStoreEor,atomicStoreSet,atomicStoreSmax,atomicStoreSmin,atomicStoreMax,atomicStoreMin, atomicLoadAdd,atomicLoadClr,atomicLoadEor,atomicLoadSet,atomicLoadSmax,atomicLoadSmin,atomicLoadMax,atomicLoadMin,atomicSwap,atomicCompare}};
                foreach(chiRequestNodeLocalProcessorHandle[i]) begin 
                  chiStateEnumHandle = chiRequestNodeLocalProcessorHandle[i].getCacheState(physicalAddress);
                  if(chiStateEnumHandle == chiStateUd || chiStateEnumHandle == chiStateUc) begin 
                    //get the data out of that cache and invalidate it 
                    break;
                  end 
                  //else make use of randomized data 
                end 
                chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                  for(int i=0;i<15;i++) begin 
                    for(int j=0;j<NUM_RP_REQ;j++) begin 
                      if(creditReserve[txReq][j].is_exist(i)==1) begin 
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
                  if(creditReserve[txReq][resourcePlane].is_exist(i)==1) begin 
                    creditReserve[txReq][resourcePlane].delete(i);
                    break;
                  end 
                end 
                fork 
                  begin 
                    if(RequestNodeTxHandle.reqOpcode inside {atomicStoreAdd,atomicStoreClr,atomicStoreEor,atomicStoreSet,atomicStoreSmax,atomicStoreSmin     ,atomicStoreMax,atomicStoreMin}) begin  //change the list for comparison
                      rxRespThread.await();
                      chiRequestNodeTxHandle =  chiRespQueue.pop_front();
                      if((chiRequestNodeTxHandle.rspOpcode == 'h 6 || chiRequestNodeTxHandle.rspOpcode== 'h 5 ) && (chiRequestNodeTxHandle.rspErr ==0) ) begin
                            if(chiRequestNodeTxHandle.rspOpcode == 'h 6) begin 
                              fork
                                begin 
                                  rxRespThread.await();
                                end 
                              join_none
                            end 
                            // chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                            if(creditReserve[txData][0].is_exist(0)==0) begin 
                              txdatalcrdthread.await();
                            end 
                            creditReserve[txData][0].delete(0);
                            if(txDatalcrdthread.status==SUSPENDED) begin 
                               txDataLcrdThread.resume();
                            end
                            chiTxDatChannelSemaphore.get(1);
                            chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiRequestNodeTxHandle);
                            chiTxDatChannelSemaphore.put(1);
                             if(creditReserve[rxData][0].is_exist(0)==0)begin 
                               if(rxDataLcrdDistribution.status==SUSPENDED) begin 
                                 rxDataLcrdDistribution.resume();     
                               end 
                               else begin 
                                 rxDataLcrdDistribution.await();
                               end 
                             end 
                             chiRxDatChannelSemaphore.get(1);
                             chiRequestNodeDriverBfmHandle.chiRequestNodeReqDataDriveFlit(chiStructHandle); //read bfm task name change 
                             chiRxDatChannelSemaphore.put(1);
                      
                      end 

                      
                    end 
                    else begin 
                       rxRespThread.await();
                      chiRequestNodeTxHandle =  chiRespQueue.pop_front();  //first first indes with(tx.txnid );
                      if((chiRequestNodeTxHandle.rspOpcode == 'h 6 || chiRequestNodeTxHandle.rspOpcode== 'h 5 ) && (chiRequestNodeTxHandle.rspErr ==0) ) begin
                            if(chiRequestNodeTxHandle.rspOpcode == 'h 6) begin 
                              fork
                                begin 
                                  rxRespThread.await();
                                end 
                              join_none
                            end 
                            // chiRequestNodeDriverBfmHandle.checkForCreditAvailability(txData,creditCountForOutboundLink[txData]);
                            if(creditReserve[txData][0].is_exist(0)==0) begin 
                              txdatalcrdthread.await();
                            end 
                            creditReserve[txData][0].delete(0);
                            if(txDatalcrdthread.status==SUSPENDED) begin 
                               txDataLcrdThread.resume();
                            end
                            chiTxDatChannelSemaphore.get(1);
                            chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiRequestNodeTxHandle);
                            chiTxDatChannelSemaphore.put(1);
                       
                    end
                  end 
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
                // should it be independent stash or write combined interesting 
                //if it is write combined then if that address is present in lp's cache then that should be invalidated right hm so should check the ownership too right if not snp will handle invalidation at outer env 
                //std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {writeUniqueFullStash,stashOnceSepShared,stashOnceSepUnique}};
                //thinking correctly i feel we can make use of randomized block rather than using cached block hm its up to us to choose 
                //other option is to decide the opcode is based on presence of data in lp core if lp core has the required core block then lets use writeUniqueFullStash else use independent hmm
                foreach(chiRequestNodeLocalProcessorHandle[i]) begin 
                  chiStateEnum chiStateEnumHandle;
                  chiStateEnumHandle = chiRequestNodeLocalProcessorHandle[i].getCacheState(physicalAddress);
                  if(chiStateEnumHandle == chiStateUd || chiStateEnumHandle==chiStateUc) begin 
                    std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {writeUniqueFullStash}}; 
                    break;
                  end 
                  else begin
                    std::randomize(chiRequestNodeTxHandle.reqOpcode) with{chiRequestNodeTxHandle.reqOpcode inside {stashOnceSepShared,stashOnceSepUnique}};
                  end 
                end 
                if(chiRequestNodeTxHandle.reqOpcode inside {writeUniqueFullStash})begin 
                  chiRequestNodeSeqItemConverter::fromClassReqFlit(chiRequestNodeTxHandle,chiStructHandle);
                  for(int i=0;i<15;i++) begin 
                    for(int j=0;j<NUM_RP_REQ;j++) begin 
                      if(creditReserve[txReq][j].is_exist(i)==1) begin 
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
                    if(creditReserve[txReq][resourcePlane].is_exist(i)==1) begin 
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
                              `uvm_info("RN","RECIEVED COMPLETION")
                            end 
                            //get here comp as previously we got only dbid resp 
                          end 
                        join_none
                        if(creditReserve[txData][0].is_exist(0)==0) begin 
                          txdatalcrdthread.await();
                        end 
                        //chiRequestNodeTxHandle.dataOpcode = 'h3;
                        chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(evictionAddress);
                        chiRequestNodeTxHandle.dataResp =0;
                        //invalid that lp copy and get that blcok out kind of like eviction 
                        creditReserve[txData][0].delete(0);
                        if(txDatalcrdthread.status==SUSPENDED) begin 
                          txDataLcrdThread.resume();
                        end
                        chiTxDatChannelSemaphore.get(1);
                        chiRequestNodeDriverBfmHandle.chiRequestNodeDataDriveFlit(chiStructHandle);
                        chiTxDatChannelSemaphore.put(1);

                      end  
                      else begin  
                       //start data thread sufficient + compack if applicable need to check 
                        if(creditReserve[txData][0].is_exist(0)==0) begin 
                          txdatalcrdthread.await();
                        end 
                        //chiRequestNodeTxHandle.dataOpcode = 'h3;
                        chiStateEnumHandle= chiRequestNodeLocalProcessorHandle.getCacheState(evictionAddress);
                        chiRequestNodeTxHandle.dataResp =0;
                        //invalid that lp copy and get that blcok out kind of like eviction 
                        creditReserve[txData][0].delete(0);
                        if(txDatalcrdthread.status==SUSPENDED) begin 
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
                      if(creditReserve[txReq][j].is_exist(i)==1) begin 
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
                    if(creditReserve[txReq][resourcePlane].is_exist(i)==1) begin 
                      creditReserve[txReq][resourcePlane].delete(i);
                      break;
                    end 
                  end 
                  fork 
                    begin 
                      rxRespThread.await();
                      chiRespTxHandle = chiRespQueue.pop_front;
                      if(chiRespTxHandle.rspOpcode == 'h4)  begin 
                        `uvm_info("RN","RECIEVED COMPLETION")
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
        chiRequestNodeDriverBfmHandle.chiRequesterNodeWaitForReset();
        chiLinkTransferProcess.kill();
        disable snpThreading;
        for(int i=0;i<chiRequestNodeAgentConfigHandle.localProcessorCount;i++) begin 
          chiRequestNodeLocalProcessorHandle[i].applyBootSetting(chiRequestNodeAgentConfigHandle.requestNodeLocalProcessorConfigHandle[i]);
        end        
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
                  if(creditReserve[rxSnp][j].is_exist(i)==1) begin
                    continue;
                  end 
                  else begin 
                    chiRxSnpChannelSemaphore.get(1);
                    chiRequestNodeDriverBfmHandle.chiRequestNodeSnpDriveLcrd(j,numOfCyclesPerCreditRelease);
                    chiRxSnpChannelSemaphore.put(1);
                    creditReserve[rxSnp][j][i]=1;
                    if(rxSnpThread.status ==SUSPENDED) begin 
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
                if(chiStructHandle.RXSNPFLITRP[i]==1) begin 
                  resourcePlane = i;
                  break;
                end
              end 
              for(int i=0;i<15;i++) begin 
                if(creditReserve[rxSnp][resourcePlane].is_exist(i)==1) begin
                  creditReserve[rxSnp][resourcePlane].delete(i);
                  break;
                end 
              end 
              chiRequestNodeSeqItemConverter::toClassRespFlit(chiStructHandle,chiRequestNodeTxHandle);
              if(snpLcrdDistribution.status == SUSPENDED) begin 
                snpLcrdDistribution.resume();
              end 
              serviceSnp(chiRequestNodeTxHandle);
            end 
          join
        end 
      end 
      begin  
        forever begin
          fork
            begin 
              respLcrdDistribution = process::self;
              if(creditReserve[rxResp][0].is_exist(0)==1) begin
                respLcrdDistribution.suspend();
              end 
              chiRequestNodeDriverBfmHandle.chiRequestNodeSnpDriveLcrd(numOfCyclesPerCreditRelease);
              creditReserve[rxSnp][0][0]=1;
              if(rxRespThread.status ==SUSPENDED) begin 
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
              chiRequestNodeTxHandle = chiRequestNodeTx :: type_id :: create("respTx");
              rxRespThread = process::self;
              if(creditReserve[rxResp][0].is_exist(0)==0) begin
                rxRespThread.suspend();
              end 
              chiRxRespChannelSemaphore.get(1);
              chiRequestNodeDriverBfmHandle.chiRequestNodeRespGetFlit(chiStructHandle);
              chiRxRespChannelSemaphore.put(1);

              creditReserve[rxSnp][0].delete(0);
              chiRequestNodeSeqItemConverter::toClassRespFlit(chiStructHandle,chiRequestNodeTxHandle);
              if(respLcrdDistribution.status == SUSPENDED) begin 
                respLcrdDistribution.resume();
            end 
          join
        end 
      end
      begin 
        forever begin
          fork
            begin     
              rxDataLcrdDistribution = process::self;
              if(creditReserve[rxData][0].is_exist(0)==1) begin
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
              txReqLcrdThread = process:: self();
              chiRequestNodeTx chiRequestNodeTxHandle;
              chiStruct chiStructHandle;
              int resourcePlane;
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
                if(creditReserve[txReq][resourcePlane].is_exist(i) ==0) begin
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
              txdatalcrdthread = process ::self();
              chistruct chistructhandle;
              if(creditreserve[txdata][0].is_exist(0) == 1) begin            
                txdatalcrdthread.suspend();
              end 
              chirequestnodedriverbfmhandle.chirequestnodedatagetlcrd(chistructhandle);
              creditreserve[txdata][0][0]=1;
            end 
          join
        end 
      end 
      begin
        forever begin
          fork 
            begin 
              txResplcrdthread = process ::self();
              chistruct chistructhandle;
              if(creditreserve[txResp][0].is_exist(0) == 0) begin            
                txresplcrdthread.suspend();
              end 
              chirequestnodedriverbfmhandle.chirequestnoderespgetlcrd(chistructhandle);
              creditreserve[txresp][0][0]=1;
            end 
          join
        end
      end 
    join
  end 
endtask 


`endif 
