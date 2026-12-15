`ifndef CHIREQUESTNODELOCALPROCESSOR_INCLUDED 
`define CHIREQUESTNODELOCALPROCESSOR_INCLUDED 

class chiRequestNodeLocalProcessor extends uvm_object; //not a subclass as its just used to replicate a local processor in core 
  `uvm_object_utils(chiRequestNodeLocalProcessor) 

  // SIM-FIX (widths): a data line is CACHELINEWIDTH bits (64 B), tags hold
  // address bits, TLB/GPT entries hold 64-bit descriptors. All were 6 bits.
  logic[CACHELINEWIDTH-1:0]dataCache[][];
  logic[ADDRESSWIDTH-1:0]dataTagCache[][];
  bit dataValid[][];
  bit dirtyValid[][];

  logic[63:0]gptCache[][];
  logic[ADDRESSWIDTH-1:0]gptTagCache[][];
  bit gptValid[][];  

  logic[63:0]tlbCache[][][]; //or should we use struct is a option too but data which is obatined is 8 byte vector so preferably let it be vector ... part select to get the required info like asid or translation or shareability info
  logic[ADDRESSWIDTH-1:0]tlbTagCache[][][];
  bit tlbValid[][][];
  int lruQueue[][$]; 
  
  longint scrEL3,spsrEL3,ttbr1,mair;

  exceptionLevelEnum currentEl;//

  chiStateEnum chiStateEnumHandle[][];

  // COMPILE-FIX: returnCacheBlock, updateCacheBlock, updateCacheState,
  // getCacheState, checkForAllocation and replenishCache read this, but it was
  // not declared. createCache stores the config it is given here.
  requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle;

  extern function new(string name="chiRequestNodeLocalProcessor");

  extern function void createCache(requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit[1:0]cacheType);

  // COMPILE-FIX (all prototypes below): a way index typed
  // bit[$clog2(cfg.dataNumOfWays)-1:0] has a non-constant width, which is
  // illegal, so it is int. writeToBlock's prototype did not match its
  // definition (and named writeAllocate twice); it now copies the definition.
  extern function bit checkForBlock(longint physicalAddress,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,chiRequestNodeTx requestNodeTxHandle,output bit readAllocateOnMiss,output bit innerReadAllocate,output bit evict,output longint evictionAddress,output bit[CACHELINEWIDTH-1:0] evictionData,output int missedWay); //THIS ADDRESS SHOULD BE PHYSICAL ADDRESS REMEM THAT
  extern function void writeToBlock(longint physicalAddress,chiRequestNodeTx chiRequestNodeTxHandle,bit[CACHELINEWIDTH-1:0]data,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,output bit[1:0] writeThrough,output bit[CACHELINEWIDTH-1:0] evictionData,output bit evict,output bit[ADDRESSWIDTH-1:0] evictionAddress,output bit writeAllocate,output bit readAllocateOnMiss,output bit writeMiss,output int missedWay,output bit innerWriteAllocate,output bit needAuthority);
  extern function void applyBootSetting(requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle);
  extern function longint  translateVirtualAddress(chiRequestNodeTx requestNodeTxHandle,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,output bit hitOrMiss);
  extern function void checkForSecurityWorld(longint physicalAddress,chiRequestNodeTx requestNodeTxHandle,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,output bit hitOrMiss,output bit securityWorldMatch);
  extern function void checkForAllocation(bit writeOrRead,bit innerOrOuterPolicy,bit[ADDRESSWIDTH-1:0]physicalAddress,bit[3:0]selectedAsid,output bit writeAllocate,output bit readAllocateOnMiss,output bit[1:0] writeThrough); // SIM-FIX: results were input arguments, so callers never saw them
  extern function void replenishCache(longint physicalAddress,int way,bit[CACHELINEWIDTH-1:0]data,bit writeOrRead,chiRequestNodeTx chiRequestNodeTxHandle); // COMPILE-FIX: tx argument added, the body reads chiRequestNodeTxHandle.selectedAsid (no caller yet)
  extern function chiStateEnum getCacheState(bit[ADDRESSWIDTH-1:0]physicalAddress);
  extern function void updateCacheState(bit[ADDRESSWIDTH-1:0]physicalAddress,chiStateEnum chiStateEnumHandle);
  extern function void updateCacheBlock(bit[CACHELINEWIDTH-1:0]data,longint physicalAddress,int selectedWay); // COMPILE-FIX: the definition takes selectedWay
  extern function bit[CACHELINEWIDTH-1:0] returnCacheBlock(longint physicalAddress);
endclass


function bit[CACHELINEWIDTH-1:0] chiRequestNodeLocalProcessor::returnCacheBlock(longint physicalAddress);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($clog2($size(dataCache,1))) /* SIM-FIX: set bits = log2(sets); $size(dataCache[0]) is the way count */-1;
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
function void chiRequestNodeLocalProcessor :: updateCacheBlock(bit[CACHELINEWIDTH-1:0]data,longint physicalAddress,int selectedWay);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($clog2($size(dataCache,1))) /* SIM-FIX: set bits = log2(sets); $size(dataCache[0]) is the way count */-1;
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
  int setEndingIndex = setStartingIndex + ($clog2($size(dataCache,1))) /* SIM-FIX: set bits = log2(sets); $size(dataCache[0]) is the way count */-1;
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
    if(dataValid[set][way] == 1)begin // SIM-FIX: was "!= 1", which matched only invalid lines
      if(dataTagCache[set][way] == tag) begin
        this.chiStateEnumHandle[set][way] = chiStateEnumHandle;
        if(chiStateEnumHandle==chiStateI) begin // COMPILE-FIX: chiRequestNodeTxHandle is not declared here; the state argument is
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
  int setEndingIndex = setStartingIndex + ($clog2($size(dataCache,1))) /* SIM-FIX: set bits = log2(sets); $size(dataCache[0]) is the way count */-1;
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
    if(dataValid[set][way] == 1)begin // SIM-FIX: was "!= 1", which matched only invalid lines
      if(dataTagCache[set][way] == tag) begin
        return chiStateEnumHandle[set][way];
      end 
    end 
  end 

endfunction 
function void  chiRequestNodeLocalProcessor::checkForAllocation(bit writeOrRead,bit innerOrOuterPolicy,bit[ADDRESSWIDTH-1:0]physicalAddress,bit[3:0]selectedAsid,output bit writeAllocate,output bit readAllocateOnMiss,output bit[1:0]writeThrough);
  byte mairRegisterConfiguredByte;
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($clog2($size(tlbCache[0],1)))-1; // SIM-FIX: this looks up the TLB, so the set count is the TLB's (was gptCache[0]'s way count)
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
 
  writeThrough =selectedNibble[3:2]; // COMPILE-FIX: missing ']'
  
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
function void chiRequestNodeLocalProcessor :: checkForSecurityWorld(longint physicalAddress,chiRequestNodeTx requestNodeTxHandle,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,output bit hitOrMiss,output bit securityWorldMatch);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($clog2($size(gptCache,1)))-1; // SIM-FIX: set bits = log2(sets)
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
        if(requestNodeTxHandle.pas == gptCache[set][ways])begin // SIM-FIX: was [set][tag]; the second index is the way 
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
function longint  chiRequestNodeLocalProcessor :: translateVirtualAddress(chiRequestNodeTx requestNodeTxHandle,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,output bit hitOrMiss);
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($clog2($size(tlbCache[0],1)))-1; // SIM-FIX: set bits = log2(sets)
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
  // SIM-FIX: delete() left every cache unallocated, so the first lookup after
  // boot indexed an empty array. Rebuilding gives the same empty (invalid) state.
  createCache(requestNodeLocalProcessorConfigHandle,0);
  createCache(requestNodeLocalProcessorConfigHandle,1);
  createCache(requestNodeLocalProcessorConfigHandle,2);
  currentEl = exceptionLevelEnum'({scrEL3[62],scrEL3[0]}); // COMPILE-FIX: a vector needs a cast to be assigned to an enum
endfunction 

function chiRequestNodeLocalProcessor :: new(string name="chiRequestNodeLocalProcessor");
  super.new(name);
endfunction 

function void chiRequestNodeLocalProcessor :: createCache(requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,bit[1:0]cacheType);
  int setSize;
  this.requestNodeLocalProcessorConfigHandle = requestNodeLocalProcessorConfigHandle; // COMPILE-FIX: see the member declaration
  
  if(cacheType == 0 )begin //creation of gpt cache  
    setSize = ( cacheSizeInBytes(requestNodeLocalProcessorConfigHandle.gptCacheSize)/ /* SIM-FIX: enum -> bytes */(requestNodeLocalProcessorConfigHandle.gptNumOfWays *(2**( requestNodeLocalProcessorConfigHandle.gptCacheGranuleSize))));
    gptCache = new[setSize];
    gptTagCache = new[setSize]; // SIM-FIX: tag and valid arrays were never allocated
    gptValid = new[setSize];
    foreach(gptCache[set]) begin 
      gptCache[set] = new[requestNodeLocalProcessorConfigHandle.gptNumOfWays];
      gptTagCache[set] = new[requestNodeLocalProcessorConfigHandle.gptNumOfWays];
      gptValid[set] = new[requestNodeLocalProcessorConfigHandle.gptNumOfWays];
    end 
    //each element in the ways will be having width of MAXGRANULESIZE but use only max granule config size only 
  end 
  else if (cacheType == 1 ) begin  // creation of tlb cache
    setSize = ( cacheSizeInBytes(requestNodeLocalProcessorConfigHandle.tlbCacheSize)/ /* SIM-FIX: enum -> bytes */(requestNodeLocalProcessorConfigHandle.tlbNumOfWays *(2**( requestNodeLocalProcessorConfigHandle.tlbCacheGranuleSize))));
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
    setSize = ( cacheSizeInBytes(requestNodeLocalProcessorConfigHandle.dataCacheSize)/ /* SIM-FIX: enum -> bytes */(requestNodeLocalProcessorConfigHandle.dataNumOfWays *(2**( requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize))));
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
      for(int way=0;way<requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++) lruQueue[set].push_back(way); // SIM-FIX: queue started empty, so pop_front had nothing to give
    end
  end 
endfunction 

function bit chiRequestNodeLocalProcessor :: checkForBlock(longint physicalAddress,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,chiRequestNodeTx requestNodeTxHandle,output bit readAllocateOnMiss,output bit innerReadAllocate,output bit evict,output longint evictionAddress,output bit[CACHELINEWIDTH-1:0] evictionData,output int missedWay); //keep write read sep as eviction and all should be taken care of so preferably sep function is better 
  bit unusedAllocate; bit[1:0] unusedWriteThrough; // SIM-FIX: scratch for checkForAllocation outputs this call does not need
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($clog2($size(dataCache,1))) /* SIM-FIX: set bits = log2(sets); $size(dataCache[0]) is the way count */-1;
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

 
  // COMPILE-FIX: chiRequestNodeTxHandle -> requestNodeTxHandle (the argument's name here)
  checkForAllocation(1,0,physicalAddress,requestNodeTxHandle.selectedAsid,unusedAllocate,innerReadAllocate,unusedWriteThrough);
  checkForAllocation(1,1,physicalAddress,requestNodeTxHandle.selectedAsid,unusedAllocate,readAllocateOnMiss,unusedWriteThrough);


  if(innerReadAllocate == 0) begin 
    return 0;
  end 
  if(validCounter == requestNodeLocalProcessorConfigHandle.dataNumOfWays)begin
    evictionWay = lruQueue[set].pop_front();
    lruQueue[set].push_back(evictionWay); // SIM-FIX: keep every way in the queue (round robin); it emptied after one eviction per way
    if(dirtyValid[set][evictionWay] ==1 )begin 
      evict=1;
      // COMPILE-FIX: "N'{1'b0}" with a run-time N is not legal; shifting left by N appends the same N zero bits
      evictionAddress = (longint'(dataTagCache[set][evictionWay]) << tagStartingIndex) | (longint'(set) << setStartingIndex); // SIM-FIX: tag and set at their bit positions
      evictionData = dataCache[set][evictionWay];
      missedWay = evictionWay;
      return 0; // COMPILE-FIX: a function returning bit cannot "return;" (miss, like the other miss exits)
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

function void chiRequestNodeLocalProcessor :: replenishCache(longint physicalAddress,int way,bit[CACHELINEWIDTH-1:0]data,bit writeOrRead,chiRequestNodeTx chiRequestNodeTxHandle); 
  bit unusedAllocate; bit[1:0] unusedWriteThrough; // SIM-FIX: scratch for checkForAllocation outputs this call does not need
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($clog2($size(dataCache,1))) /* SIM-FIX: set bits = log2(sets); $size(dataCache[0]) is the way count */-1;
  int tagStartingIndex = setEndingIndex +1;
  int tagEndingIndex = (2**(requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize))-1;
  int set;
  longint tag;
  int setIndexCounter;
  int tagIndexCounter;
  int dirtyValidCounter;
  int validCounter;
  //int way; // COMPILE-FIX: redeclared the "way" argument
  int evictionWay;
  bit innerWriteAllocate;
  bit innerReadAllocate;
  for(int i=setStartingIndex;i<= setEndingIndex;i++,setIndexCounter++) begin 
    set[setIndexCounter] = physicalAddress[i];
  end 

  for(int i=tagStartingIndex ;i <= tagEndingIndex ;i++,tagIndexCounter++)begin 
     tag[tagIndexCounter] = physicalAddress[i];
  end 

  checkForAllocation(1,1,physicalAddress,chiRequestNodeTxHandle.selectedAsid,innerWriteAllocate,innerReadAllocate,unusedWriteThrough);

  if(innerReadAllocate == 1 && writeOrRead==0) begin 
    dataCache[set][way] = data;
  end 
  else if (innerWriteAllocate == 1 && writeOrRead ==1) begin 
    dataCache[set][way] = data;
  end 

endfunction 

function void  chiRequestNodeLocalProcessor :: writeToBlock (longint physicalAddress,chiRequestNodeTx chiRequestNodeTxHandle,bit[CACHELINEWIDTH-1:0]data,requestNodeLocalProcessorConfig requestNodeLocalProcessorConfigHandle,output bit[1:0] writeThrough,output bit[CACHELINEWIDTH-1:0] evictionData,output bit evict,output bit[ADDRESSWIDTH-1:0] evictionAddress,output bit writeAllocate,output bit readAllocateOnMiss,output bit writeMiss,output int missedWay,output bit innerWriteAllocate,output bit needAuthority);
  bit unusedAllocate; bit[1:0] unusedWriteThrough; // SIM-FIX: scratch for checkForAllocation outputs this call does not need
  int minIndex = requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize;
  int setStartingIndex = minIndex;
  int setEndingIndex = setStartingIndex + ($clog2($size(dataCache,1))) /* SIM-FIX: set bits = log2(sets); $size(dataCache[0]) is the way count */-1;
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
  //bit innerWriteAllocate; // COMPILE-FIX: redeclared the innerWriteAllocate argument
  int byteOffset = (physicalAddress & ((longint'(1) << requestNodeLocalProcessorConfigHandle.dataCacheGranuleSize)-1)) & ~3; // SIM-FIX: offset of the 4-byte word in the line (was undeclared)
  
  for(int i=setStartingIndex;i<= setEndingIndex;i++,setIndexCounter++) begin 
    set[setIndexCounter] = physicalAddress[i];
  end 

  for(int i=tagStartingIndex ;i <= tagEndingIndex ;i++,tagIndexCounter++)begin 
     tag[tagIndexCounter] = physicalAddress[i];
  end 

  checkForAllocation(1,1,physicalAddress,chiRequestNodeTxHandle.selectedAsid,innerWriteAllocate,unusedAllocate,unusedWriteThrough);
  for(int way =0 ;way <requestNodeLocalProcessorConfigHandle.dataNumOfWays;way++) begin 

    if(dataTagCache[set][way] == tag && (chiStateEnumHandle[set][way] == chiStateUD || chiStateEnumHandle[set][way] == chiStateUC)) begin 
        dataCache[set][way][byteOffset*8 +: 32] = data[31:0];
        checkForAllocation(1,0,physicalAddress,chiRequestNodeTxHandle.selectedAsid,writeAllocate,unusedAllocate,writeThrough);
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
  checkForAllocation(1,1,physicalAddress,chiRequestNodeTxHandle.selectedAsid,innerWriteAllocate,unusedAllocate,unusedWriteThrough);
  if(innerWriteAllocate == 0) begin 
    checkForAllocation(1,0,physicalAddress,chiRequestNodeTxHandle.selectedAsid,writeAllocate,unusedAllocate,writeThrough);
    return;
  end 

  if(validCounter == requestNodeLocalProcessorConfigHandle.dataNumOfWays)begin
    evictionWay = lruQueue[set].pop_front();
    lruQueue[set].push_back(evictionWay); // SIM-FIX: keep every way in the queue (round robin); it emptied after one eviction per way
    if(dirtyValid[set][evictionWay] ==1 )begin 
      evict=1;
      // COMPILE-FIX: "N'{1'b0}" with a run-time N is not legal; shifting left by N appends the same N zero bits
      evictionAddress = (longint'(dataTagCache[set][evictionWay]) << tagStartingIndex) | (longint'(set) << setStartingIndex); // SIM-FIX: tag and set at their bit positions
      evictionData = dataCache[set][evictionWay];
      checkForAllocation(1,0,evictionAddress,chiRequestNodeTxHandle.selectedAsid,writeAllocate,readAllocateOnMiss,unusedWriteThrough); 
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
  //end // COMPILE-FIX: one "end" too many, it closed the function early
  checkForAllocation(1,0,physicalAddress,chiRequestNodeTxHandle.selectedAsid,writeAllocate,unusedAllocate,writeThrough);
  writeMiss=1;
endfunction
`endif // COMPILE-FIX: a stray 'c' after `endif was parsed as code
