`ifndef CHIREQUESTNODELOCALPROCESSOR_INCLUDED 
`define CHIREQUESTNODELOCALPROCESSOR_INCLUDED 

class chiRequestNodeLocalProcessor extends uvm_object; //not a subclass as its just used to replicate a local processor in core 
  `uvm_object_utils(chiRequestNodeLocalProcessor) 

  logic[MAXGRANULESIZE-1:0]dataCache[][];
  logic[MAXGRANULESIZE-1:0]dataTagCache[][];
  bit dataValid[][];
  bit dirtyValid[][];

  logic[MAXGRANULESIZE-1:0]gptCache[][];
  logic[MAXGRANULESIZE]gptTagCache[][];
  bit gptValid[][];  

  logic[MAXGRANULESIZE-1:0]tlbCache[][][]; //or should we use struct is a option too but data which is obatined is 8 byte vector so preferably let it be vector ... part select to get the required info like asid or translation or shareability info
  logic[MAXGRANULESIZE]tlbTagCache[][][];
  bit tlbValid[][][];
  int lruQueue[][$]; 
  
  longint scrEL3,spsrEL3,ttbr1,mair;

  exceptionLevelEnum currentEl;//

  chiStateEnum chiStateEnumHandle[][];

  extern function new(string name="chiRequestNodeLocalProcessor");

  extern function void createCache(requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit[1:0]cacheType);

  extern function bit checkForBlock(longint physicalAddress,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,chiRequestNodeTx requestNodeTxHandle,bit readAllocateOnMiss,bit innerReadAllocate,bit evict,longint evictionAddress,bit[MAXGRANULESIZE-1:0] evictionData,bit[$clog2(requestNodeLocalProcessorConfigHandle.dataNumOfWays)-1:0]missedWay); //THIS ADDRESS SHOULD BE PHYSICAL ADDRESS REMEM THAT
  extern function void writeToBlock(longint physicalAddress,chiRequestNodeTx chiRequestNodeTxHandle,bit[MAXGRANULESIZE] data,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit writeThrough,bit[MAXGRANULESIZE-1:0] evictionData,bit evict,bit[ADDRESSWIDTH-1:0] evictionAddress,bit writeAllocate,bit readAllocateOnMiss,bit writeMiss,bit writeAllocate,bit needAuthority);
  extern function void applyBootSetting(requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle);
  extern function longint  translateVirtualAddress(chiRequestNodeTx requestNodeTxHandle,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit hitOrMiss);
  extern function void checkForSecurityWorld(longint physicalAddress,chiRequestNodeTx requestNodeTxHandle,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit hitOrMiss,bit securityWorldMatch);
  extern function void checkForAllocation(bit writeOrRead,bit innerOrOuterPolicy,bit[ADDRESSWIDTH-1:0]physicalAddress,bit[3:0]selectedAsid,bit writeAllocate=0,bit readAllocateOnMiss=0,bit[1:0] writeThrough=0);
  extern function void replenishCache(longint physicalAddress,bit[$clog2(requestNodeLocalProcessorConfigHandle.dataNumOfWays)-1:0]way,bit[MAXGRANULESIZE-1:0]data,bit writeOrRead);
  extern function chiStateEnum getCacheState(bit[ADDRESSWIDTH-1:0]physicalAddress);
  extern function void updateCacheState(bit[ADDRESSWIDTH-1:0]physicalAddress,chiStateEnum chiStateEnumHandle);
  extern function void updateCacheBlock(bit[MAXGRANULESIZE-1:0]data,longint physicalAddress);
  extern function bit[MAXGRANULESIZE-1:0] returnCacheBlock(longint physicalAddress);
endclass


function bit[MAXGRANULESIZE-1:0] chiRequestNodeLocalProcessor::returnCacheBlock(longint physicalAddress);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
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

  for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++) begin 
     if(dataTagCache[set][way] == tag) begin 
       return dataCache[set][way];
     end 
  end 

endfunction
function void chiRequestNodeLocalProcessor :: updateCacheBlock(bit[MAXGRANULESIZE-1:0]data,longint physicalAddress,bit[$clog2(requestNodeLocalProcessorConfigHandle.dataNumOfWays)-1:0]selectedWay);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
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

  dataCache[set][selectedWay] = data;

  dataTagCache[set][selectedWay] = tag;
  dataValid[set][selectedWay] =1;
endfunction


function void chiRequestNodeLocalProcessor::updateCacheState(bit[ADDRESSWIDTH-1:0]physicalAddress,chiStateEnum chiStateEnumHandle);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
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

  for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++)begin 
    if(dataValid[set][way] != 1)begin 
      if(dataTagCache[set][way] == tag) begin
        this.chiStateEnumHandle[set][way] = chiStateEnumHandle;
        if(chiRequestNodeTxHandle==chiStateI) begin
          dataValid[set][way] =0;
          dataTagCache[set][way]=0;
          break;
        end 
      end 
    end 
  end 
endfunction

function chiStateEnum  chiRequestNodeLocalProcessor::getCacheState(bit[ADDRESSWIDTH-1:0]physicalAddress);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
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

  for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++)begin 
    if(dataValid[set][way] != 1)begin 
      if(dataTagCache[set][way] == tag) begin
        return chiStateEnumHandle[set][way];
      end 
    end 
  end 

endfunction 
function void  chiRequestNodeLocalProcessor::checkForAllocation(bit writeOrRead,bit innerOrOuterPolicy,bit[ADDRESSWIDTH-1:0]physicalAddress,bit[3:0]selectedAsid,bit writeAllocate=0,bit readAllocateOnMiss=0,bit[1:0]writeThrough=0);
  byte mairRegisterConfiguredByte;
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($size(gptCache[0],1))-1;
  int tagStartingIndex = setEndingIndex +1;
  int tagEndingIndex = (2**(requestNodeLocalProcessorConfigHandle.gptCacheGranuleSize))-1;
  int set;
  longint tag;
  int setIndexCounter;
  int tagIndexCounter;
  bit[63:0]tlbPayload;
  byte mairPartSelect;
  bit[3:0]selectedNibble;
  for(int i=setStartingIndex;i<= setEndingIndex;i++,setIndexCounter++) begin 
    set[setIndexCounter] = physicalAddress[i];
  end 

  for(int i=tagStartingIndex ;i <= tagEndingIndex ;i++,tagIndexCounter++)begin 
     tag[tagIndexCounter] = physicalAddress[i];
  end 
  for(int i=0;i<requestNodeLocalProcessorConfigHandle.tlbNumOfWays;i++)begin 
      if(tlbValid[selectedAsid][set][i]==1) begin 
        if(tlbTagCache[selectedAsid][set][i] == tag)
          tlbPayload = tlbCache[selectedAsid][set][i];
      end 
  end  
  mairRegisterConfiguredByte = 2**(tlbPayload[4:2]);
  mairPartSelect =MAIR[mairRegisterConfiguredByte*8 +:8];
  if(innerOrOuterPolicy) begin 
    selectedNibble = mairPartSelect[3:0];
  end 
  else begin 
    selectedNibble = mairPartSelect[7:4];
  end 
 
  writeThrough =selectedNibble[3:2;
  
  if(writeOrRead == 1)begin 
    if(selectedNibble[0] == 1 )begin 
      writeAllocate =1;
    end 
  end 
  else begin 
    if(selectedNibble[1]==1)begin 
      readAllocateOnMiss =1;
    end 
  end 
endfunction
function void chiRequestNodeLocalProcessor :: checkForSecurityWorld(longint physicalAddress,chiRequestNodeTx requestNodeTxHandle,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit hitOrMiss,bit securityWorldMatch);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($size(gptCache[0],1))-1;
  int tagStartingIndex = setEndingIndex +1;
  int tagEndingIndex = (2**(requestNodeLocalProcessorConfigHandle.gptCacheGranuleSize))-1;
  int set;
  longint tag;
  int setIndexCounter;
  int tagIndexCounter;
 
  for(int i=setStartingIndex;i<= setEndingIndex;i++,setIndexCounter++) begin 
    set[setIndexCounter] = physicalAddress[i];
  end 

  for(int i=tagStartingIndex ;i <= tagEndingIndex ;i++,tagIndexCounter++)begin 
     tag[tagIndexCounter] = physicalAddress[i];
  end 

  for(int ways = 0 ; ways <(requestNodeLocalProcessorConfigHandle.gptNumOfWays);ways++) begin 
    if(gptValid[set][ways]) begin 
      if(gptTagCache[set][ways]== tag)begin 
        hitOrMiss = 1;
        if(requestNodeTxHandle.pas == gptCache[set][tag])begin 
          securityWorldMatch=1;
        end 
        else begin 
          securityWorldMatch=0;
        end 
      end
      return;
    end 
  end 

endfunction
function longint  chiRequestNodeLocalProcessor :: translateVirtualAddress(chiRequestNodeTx requestNodeTxHandle,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit hitOrMiss);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($size(tlbCache[0],1))-1;
  int tagStartingIndex = setEndingIndex +1;
  int tagEndingIndex = (2**(requestNodeLocalProcessorConfigHandle.tlbCacheGranuleSize))-1;
  int set;
  longint tag;
  int setIndexCounter;
  int tagIndexCounter;
  longint physicalAddress = requestNodeTxHandle.addr;
 
  for(int i=setStartingIndex;i<= setEndingIndex;i++,setIndexCounter++) begin 
    set[setIndexCounter] = physicalAddress[i];
  end 

  for(int i=tagStartingIndex ;i <= tagEndingIndex ;i++,tagIndexCounter++)begin 
     tag[tagIndexCounter] = physicalAddress[i];
  end 

  for(int ways=0;ways< requestNodeLocalProcessorConfigHandle.tlbNumOfWays ; ways++)begin 
    if(tlbValid[requestNodeTxHandle.selectedAsid][set][ways])begin 
      if(tlbTagCache[requestNodeTxHandle.selectedAsid][set][ways] == tag)begin 
        hitOrMiss = 1;
        return tlbCache[requestNodeTxHandle.selectedAsid][set][ways];
      end 
    end 
  end 
  hitOrMiss =0;
  
endfunction 


function void chiRequestNodeLocalProcessor::applyBootSetting(requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle);
  currentEl = EL3;
  scrEL3[62] = requestNodeLocalProcessorConfigHandle.securityLevelHandle[1];
  scrEL3[0] = requestNodeLocalProcessorConfigHandle.securityLevelHandle[0];
  spsrEL3 = requestNodeLocalProcessorConfigHandle.exceptionLevelHandle; 
  mair = MAIR;;
  tlbCache.delete();
  dataCache.delete();
  gptCache.delete();
  tlbTagCache.delete();
  dataTagCache.delete();
  dataValid.delete();
  dirtyValid.delete();
  tlbValid.delete();
  currentEl = {scrEL3[62],scrEL3[0]};
endfunction 

function chiRequestNodeLocalProcessor :: new(string name="chiRequestNodeLocalProcessor");
  super.new(name);
endfunction 

function void chiRequestNodeLocalProcessor :: createCache(requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit[1:0]cacheType);
  int setSize;
  
  if(cacheType == 0 )begin //creation of gpt cache  
    setSize = ( requestNodeLocalProcessorConfigHandle.gptCacheSize/(requestNodeLocalProcessorConfigHandle.gptNumOfWays *(2**( requestNodeLocalProcessorConfigHandle.gptCacheGranuleSize))));
    gptCache = new[setSize];
    foreach(gptCache[set]) begin 
      gptCache[set] = new[requestNodeLocalProcessorConfigHandle.gptNumOfWays];
    end 
    //each element in the ways will be having width of MAXGRANULESIZE but use only max granule config size only 
  end 
  else if (cacheType == 1 ) begin  // creation of tlb cache
    setSize = ( requestNodeLocalProcessorConfigHandle.tlbCacheSize/(requestNodeLocalProcessorConfigHandle.tlbNumOfWays *(2**( requestNodeLocalProcessorConfigHandle.tlbCacheGranuleSize))));
    tlbCache = new[256];
    tlbTagCache = new[256];
    tlbValid = new[256];
    foreach(tlbCache[i])
      tlbCache[i]= new[setSize];
    foreach(tlbTagCache[i])
      tlbTagCache[i] = new[setSize];
    foreach(tlbValid[i])
      tlbValid[i] = new[setSize];
    foreach(tlbCache[asid,set]) begin 
      tlbCache[asid][set] = new[requestNodeLocalProcessorConfigHandle.tlbNumOfWays];
      tlbTagCache[asid][set] = new[requestNodeLocalProcessorConfigHandle.tlbNumOfWays];
      tlbValid[asid][set] = new[requestNodeLocalProcessorConfigHandle.tlbNumOfWays];
    end 
  end 
  else begin //creation of data cache 
    setSize = ( requestNodeLocalProcessorConfigHandle.dataCacheSize/(requestNodeLocalProcessorConfigHandle.dataNumOfWays *(2**( requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize))));
    dataCache = new[setSize];
    dataTagCache = new[setSize];
    dataValid = new[setSize];
    chiStateEnumHandle = new[setSize]; 
    dirtyValid = new[setSize];
    lruQueue = new[setSize];
    foreach(dataCache[set]) begin 
      chiStateEnumHandle[set] = new[requestNodeLocalProcessorConfigHandle.dataNumOfWays];
      dataCache[set] = new[requestNodeLocalProcessorConfigHandle.dataNumOfWays];
      dataTagCache[set] = new[requestNodeLocalProcessorConfigHandle.dataNumOfWays];
      dataValid[set] = new[requestNodeLocalProcessorConfigHandle.dataNumOfWays];
      dirtyValid[set] = new[requestNodeLocalProcessorConfigHandle.dataNumOfWays];
    end
  end 
endfunction 

function bit chiRequestNodeLocalProcessor :: checkForBlock(longint physicalAddress,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,chiRequestNodeTx requestNodeTxHandle,bit readAllocateOnMiss,bit innerReadAllocate,bit evict,longint evictionAddress,bit[MAXGRANULESIZE-1:0] evictionData,bit[$clog2(requestNodeLocalProcessorConfigHandle.dataNumOfWays)-1:0]missedWay); //keep write read sep as eviction and all should be taken care of so preferably sep function is better 
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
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
 
  ttbr1[63:48] = requestNodeTxHandle.selectedAsid;
  ttbr1[47:1] = requestNodeLocalProcessorConfigHandle.programBasedBaseAddress[requestNodeTxHandle.selectedAsid];
  for(int i=setStartingIndex;i<= setEndingIndex;i++,setIndexCounter++) begin 
    set[setIndexCounter] = physicalAddress[i];
  end 

  for(int i=tagStartingIndex ;i <= tagEndingIndex ;i++,tagIndexCounter++)begin 
     tag[tagIndexCounter] = physicalAddress[i];
  end 

  for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++)begin 
    if(dataValid[set][way] == 1) begin 
      if(tag == dataTagCache[set][way]) begin 
        return 1;
      end 
    end 
  end 
  for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++)begin 
    if(dataValid[set][way] == 1)begin 
      validCounter++;
    end 
  end 
 
  for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++)begin 
    if(dirtyValid[set][way] == 1)begin 
      dirtyValidCounter++;
    end 
  end 

 
  checkForAllocation(1,0,physicalAddress,chiRequestNodeTxHandle.selectedAsid,,innerReadAllocate,);
  checkForAllocation(1,1,physicalAddress,chiRequestNodeTxHandle.selectedAsid,,readAllocateOnMiss,);


  if(innerReadAllocate == 0) begin 
    return 0;
  end 
  if(validCounter == requestNodeLocalProcessorConfigHandle.dataNumOfWays)begin
    evictionWay = lruQueue[set].pop_front();
    if(dirtyValid[set][evictionWay] ==1 )begin 
      evict=1;
      evictionAddress = {dataTagCache[set][evictionWay],set,{requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize'{1'b0}}};
      evictionData = dataCache[set][evictionWay];
      missedWay = evictionWay;
      return;
    end 
    else begin 
      missedWay = evictionWay;
    end 
  end 
  else if(validCounter != requestNodeLocalProcessorConfigHandle.dataNumOfWays) begin 
    for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++)begin 
      if(dataValid[set][way] != 1)begin 
        missedWay = way;
        return 0;
      end 
    end
  end 
  
  return 0;
endfunction 

function void chiRequestNodeLocalProcessor :: replenishCache(longint physicalAddress,bit[$clog2(requestNodeLocalProcessorConfigHandle.dataNumOfWays)-1:0]way,bit[MAXGRANULESIZE-1:0]data,bit writeOrRead); 
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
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
  bit innerReadAllocate;
  for(int i=setStartingIndex;i<= setEndingIndex;i++,setIndexCounter++) begin 
    set[setIndexCounter] = physicalAddress[i];
  end 

  for(int i=tagStartingIndex ;i <= tagEndingIndex ;i++,tagIndexCounter++)begin 
     tag[tagIndexCounter] = physicalAddress[i];
  end 

  checkForAllocation(1,1,physicalAddress,chiRequestNodeTxHandle.selectedAsid,innerWriteAllocate,innerReadAllocate,);

  if(innerReadAllocate == 1 && writeOrRead==0) begin 
    dataCache[set][way] = data;
  end 
  else if (innerWriteAllocate == 1 && writeOrRead ==1) begin 
    dataCache[set][way] = data;
  end 

endfunction 

function void  chiRequestNodeLocalProcessor :: writeToBlock (longint physicalAddress,chiRequestNodeTx chiRequestNodeTxHandle,bit[MAXGRANULESIZE-1:0]data,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit[1:0] writeThrough,bit[MAXGRANULESIZE-1:0] evictionData,bit evict,bit[ADDRESSWIDTH-1:0] evictionAddress,bit writeAllocate,bit readAllocateOnMiss,bit writeMiss,bit[$clog2(requestNodeLocalProcessorConfigHandle.dataNumOfWays)-1:0]missedWay,bit innerWriteAllocate,bit needAuthority);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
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

  checkForAllocation(1,1,physicalAddress,chiRequestNodeTxHandle.selectedAsid,innerWriteAllocate,,);
  for(int way =0 ;way <requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++) begin 

    if(dataTagCache[set][way] == tag && (chiStateEnumHandle[set][way] == chiStateUD || chiStateEnumHandle[set][way] == chiStateUC)) begin 
        dataCache[set][way][byteOffset*8 +: 32] = data[31:0];
        checkForAllocation(1,0,physicalAddress,chiRequestNodeTxHandle.selectedAsid,writeAllocate,,writeThrough);
        return;
      end 
      else if(dataTagCache[set][way] == tag) begin 
        needAuthority=1;
        return;
      end
  end 
  
  for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++)begin 
    if(dataValid[set][way] == 1)begin 
      validCounter++;
    end 
  end 
 
  for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++)begin 
    if(dirtyValid[set][way] == 1)begin 
      dirtyValidCounter++;
    end 
  end 
 //lfsr 
  checkForAllocation(1,1,physicalAddress,chiRequestNodeTxHandle.selectedAsid,innerWriteAllocate,,);
  if(innerWriteAllocate == 0) begin 
    checkForAllocation(1,0,physicalAddress,chiRequestNodeTxHandle.selectedAsid,writeAllocate,,writeThrough);
    return;
  end 

  if(validCounter == requestNodeLocalProcessorConfigHandle.dataNumOfWays)begin
    evictionWay = lruQueue[set].pop_front();
    if(dirtyValid[set][evictionWay] ==1 )begin 
      evict=1;
      evictionAddress = {dataTagCache[set][evictionWay],set,{requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize'{1'b0}}};
      evictionData = dataCache[set][evictionWay];
      checkForAllocation(1,0,evictionAddress,chiRequestNodeTxHandle.selectedAsid,writeAllocate,readAllocateOnMiss,); 
      missedWay = evictionWay;
      needAuthority =1;
      return;
    end 
    else begin 
      if(!(chiStateEnumHandle[set][evictionWay] == chiStateUD || chiStateEnumHandle[set][evictionWay] == chiStateUC)) begin 
          needAuthority=1;
      end
      missedWay = evictionWay;
    end 
  end 
  else if(validCounter != requestNodeLocalProcessorConfigHandle.dataNumOfWays) begin 
    for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++) begin 
        if(dataValid[set][way] != 1) begin 
          missedWay = way;
          needAuthority=1;
        end 
      end 
    end
  end 
  checkForAllocation(1,0,physicalAddress,chiRequestNodeTxHandle.selectedAsid,writeAllocate,,writeThrough);
  writeMiss=1;
endfunction
`endif c
