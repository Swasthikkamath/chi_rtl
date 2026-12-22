`ifndef CHISUBORDINATENODEDRIVERPROXY_INCLUDED_
`define CHISUBORDINATENODEDRIVERPROXY_INCLUDED_

class chiSubordinateNodeDriverProxy extends
  uvm_driver #(chiSubordinateNodeTx);
  `uvm_component_utils(chiSubordinateNodeDriverProxy)

  // Driver BFM handle
  virtual chiSubordinateNodeDriverBfm chiSubordinateNodeDriverBfmHandle;

  // Agent configuration handle
  chiSubordinateNodeAgentConfig chiSubordinateNodeAgentConfigHandle;

  // Physical memory associative array
  // Key   : Physical address of descriptor or data
  // Value : 64-bit descriptor or data

  bit [63:0] memory[longint];
  // Actual transaction storage memory
  bit [63:0] storageMemory[longint];
  // Track page table addresses
  bit tablePage[longint];

  // Track final physical page addresses
  // No actual data initialization
  bit dataPage[longint];
  // Internal initialization status
  bit initializationSuccess;

  //==================================================
  // Function and task declarations
  //==================================================

  extern function new(string name = "chiSubordinateNodeDriverProxy",uvm_component parent = null);

  extern function void build_phase(uvm_phase phase);

  extern function void connect_phase(uvm_phase phase);

  extern virtual task run_phase(uvm_phase phase);

  // Incoming and outgoing transaction queues
  chiSubordinateNodeTx requestQueue[$];
  chiSubordinateNodeTx writeDataQueue[$];
  chiSubordinateNodeTx responseQueue[$];
  chiSubordinateNodeTx readDataQueue[$];

  longint unsigned transmittedResponseCount;
  longint unsigned transmittedDataCount;
  longint unsigned abortedTransmissionCount;

  extern function void receiveRequest(input chiStruct flit);
  extern function void receiveWriteData(input chiStruct flit);
  extern function bit sendResponse(output chiStruct flit,output chiSubordinateNodeTx tx);
  extern function bit sendReadData(output chiStruct flit,output chiSubordinateNodeTx tx);
  extern function void handleTransmissionCompletion(
    input chiSubordinateNodeTx tx,
    input bit isDataFlit,
    input bit transmissionSuccess);

  extern function bit initializeMemory();

  extern function longint getPageIndex(
    input longint virtualAddress,
    input int currentLevel
  );

  extern function longint pageWalker(
    input bit [15:0] selectedAsid,
    input longint virtualAddress,
    input longint baseAddress,
    output bit translationSuccess
  );

  extern function bit [63:0] readMemory(
    input longint address,
    output bit readSuccess
  );

  extern function bit writeMemory(
    input longint address,
    input bit [63:0] data
  );

  extern function void displayMemory();

  extern function void processRequest();

  extern function void processReadRequest(
    input chiSubordinateNodeTx requestHandle
  );

  extern function void generateReadData(
    input chiSubordinateNodeTx requestHandle
  );

  extern function void prepareCompData(
    input chiSubordinateNodeTx requestHandle,
    input bit [DW-1:0] readData,
    input bit [(DW/8)-1:0] byteEnable,
    input int dataId
  );

  extern function void generateReadReceipt(
    input chiSubordinateNodeTx requestHandle
  );

  extern function bit [63:0] readStorageMemory(
    input longint address,
    output bit readSuccess
  );

  extern function bit readTransactionData(
    input longint address,
    input int unsigned size,
    output bit [511:0] transactionData
  );

endclass : chiSubordinateNodeDriverProxy

//==================================================
// Constructor
//==================================================

 function chiSubordinateNodeDriverProxy::new(string name = "chiSubordinateNodeDriverProxy",uvm_component parent = null);
   super.new(name, parent);
 endfunction : new

//==================================================
// Build phase
//==================================================

function void chiSubordinateNodeDriverProxy::build_phase(uvm_phase phase);
  super.build_phase(phase);

  initializationSuccess = 0;

  // Get existing SN agent configuration

  if(!uvm_config_db#(chiSubordinateNodeAgentConfig)::get(this,"","chiSubordinateNodeAgentConfig",chiSubordinateNodeAgentConfigHandle))
    return;

  if(chiSubordinateNodeAgentConfigHandle == null)
    return;

  // Initialize page tables only for main memory SN

  if(chiSubordinateNodeAgentConfigHandle.mainMemory)
  begin
    initializationSuccess = initializeMemory();

    if(!initializationSuccess) begin
      `uvm_info(get_type_name(),"TLB initialization failed; clearing page table memory",UVM_NONE)
      memory.delete();
      tablePage.delete();
      dataPage.delete();
      return;
    end

    `uvm_info(get_type_name(),$sformatf("Memory initialized: Levels=%0d Descriptors=%0d TablePages=%0dDataPages=%0d",level,memory.num(),tablePage.num(),dataPage.num()),UVM_MEDIUM)

  end
  else begin
    initializationSuccess = 1;
  end

endfunction : build_phase

//==================================================
// Connect phase
//==================================================

function void chiSubordinateNodeDriverProxy::connect_phase(uvm_phase phase);
  super.connect_phase(phase);
  // Agent supplies the scoped virtual interface before connect_phase.
  if (chiSubordinateNodeDriverBfmHandle == null)
    void'(uvm_config_db#(virtual chiSubordinateNodeDriverBfm)::get(this, "", "chiSubordinateNodeDriverBfmHandle",chiSubordinateNodeDriverBfmHandle));
endfunction : connect_phase

//==================================================
// Run phase
//==================================================

task chiSubordinateNodeDriverProxy::run_phase(uvm_phase phase);
  super.run_phase(phase);
  if (!initializationSuccess || chiSubordinateNodeDriverBfmHandle == null)
    return;

  transmittedResponseCount = 0;
  transmittedDataCount = 0;
  abortedTransmissionCount = 0;
  chiSubordinateNodeDriverBfmHandle.enableDriver();

  fork
    begin : receiveRequestThread
      chiStruct flit;
      forever begin
        chiSubordinateNodeDriverBfmHandle.chiSubordinateNodeReqGetFlit(flit);
        receiveRequest(flit);
      end
    end

    begin : receiveDataThread
      chiStruct flit;
      forever begin
        chiSubordinateNodeDriverBfmHandle.chiSubordinateNodeDataGetFlit(flit);
        receiveWriteData(flit);
      end
    end

    begin : sendResponseThread
      chiStruct flit;
      chiSubordinateNodeTx tx;
      bit transmissionSuccess;
      forever begin
        chiSubordinateNodeDriverBfmHandle.waitForClock();
        if (sendResponse(flit, tx)) begin
          chiSubordinateNodeDriverBfmHandle.chiSubordinateNodeRespDriveFlit(
            flit, transmissionSuccess);
          handleTransmissionCompletion(tx, 1'b0, transmissionSuccess);
        end
      end
    end

    begin : sendDataThread
      chiStruct flit;
      chiSubordinateNodeTx tx;
      bit transmissionSuccess;
      forever begin
        chiSubordinateNodeDriverBfmHandle.waitForClock();
        if (sendReadData(flit, tx)) begin
          chiSubordinateNodeDriverBfmHandle.chiSubordinateNodeDataDriveFlit(
            flit, transmissionSuccess);
          handleTransmissionCompletion(tx, 1'b1, transmissionSuccess);
        end
      end
    end

    begin : processRequestThread
      forever begin
        chiSubordinateNodeDriverBfmHandle.waitForClock();
        processRequest();
      end
    end

  join
endtask : run_phase

//==================================================
// Calculate page table index from virtual address
// Supports 3-level and 4-level page walkers
//==================================================

function longint chiSubordinateNodeDriverProxy::getPageIndex(
  input longint virtualAddress,
  input int currentLevel
);
  int indexBits;
  int shiftAmount;

  // Number of bits required to index a page table
  indexBits = $clog2((pageSize * 1024)/8);

  // Select the corresponding VA portion
  shiftAmount = $clog2(pageSize * 1024) + ((level - currentLevel - 1) * indexBits);

  // Extract required index bits
  return (virtualAddress >> shiftAmount) & ((64'd1 << indexBits) - 1);

endfunction : getPageIndex

//==================================================
// Initialize memory with configured page descriptors
// All physical addresses are provided by the test
// No address or data randomization
//==================================================

function bit chiSubordinateNodeDriverProxy::initializeMemory();
  longint tableBase;
  longint entryAddress;
  longint nextLevelAddress;
  longint pageIndex;

  bit [63:0] descriptor;

  tlbConfigStruct tlbConfig;
  addressRangeTlbInfoStruct tlbInfoStruct;
  longint walkerLevelAddress[numOfProcess][longint][level];
  longint processWalkerAddress[longint][level];

  bit foundMapping;

  foundMapping = 0;

  // Validate supported package configuration
  if((level != 3 && level != 4) ||
      pageSize != 4 ||
      ADDRESSWIDTH <= 12 ||
      ADDRESSWIDTH > 48)
    return 0;

  //==================================================
  // Register all configured root table addresses
  //==================================================
  for(int process = 0; process < numOfProcess; process++) begin

    // Root address generated by test
    tableBase = chiSubordinateNodeAgentConfigHandle.programBasedBaseAddress[process];

    // Validate physical page base address
    if(tableBase < 0 ||
       (tableBase >> ADDRESSWIDTH) != 0 ||
       tableBase % (pageSize * 1024) != 0)
      return 0;

    // Each process must have a separate root table
    if(tablePage.exists(tableBase))
      return 0;

    // Register root table page
    tablePage[tableBase] = 1;

  end

  //==================================================
  // Iterate through configured address ranges
  //==================================================

  foreach(chiSubordinateNodeAgentConfigHandle.addressRangeTlbInfoStructHandle[tlbInfo]) begin
    // Get configured page attributes
    tlbInfoStruct = chiSubordinateNodeAgentConfigHandle.addressRangeTlbInfoStructHandle[tlbInfo];
    tlbConfig = tlbInfoStruct.tlbConfigStructHandle;
    walkerLevelAddress = tlbInfoStruct.walkerLevelAddress;

    //================================================
    // Iterate through configured processes
    //================================================
    for(int process = 0; process < numOfProcess; process++) begin

      processWalkerAddress = walkerLevelAddress[process];

      foreach(processWalkerAddress[address]) begin

        foundMapping = 1;

        // Validate supported virtual address width
        if(address < 0 ||
           (address >> ($clog2(pageSize * 1024) +level * $clog2((pageSize * 1024)/8))) != 0)
          return 0;

        // Start from process-specific root address
        tableBase = chiSubordinateNodeAgentConfigHandle.programBasedBaseAddress[process];

        //============================================
        // Iterate through configured walker levels
        //============================================

        for(int currentLevel = 0; currentLevel < level; currentLevel++) begin

          // Get next-level physical address
          // Already generated by test
          nextLevelAddress = processWalkerAddress[address][currentLevel];

          // Validate configured physical page address
          if(nextLevelAddress < 0 ||
             (nextLevelAddress >> ADDRESSWIDTH) != 0 ||
             nextLevelAddress % (pageSize * 1024)
             != 0)
            return 0;

          // Extract corresponding 9-bit VA portion
          pageIndex = getPageIndex(address,currentLevel);

          // Calculate associative array key
          entryAddress = tableBase + (pageIndex * 8);

          // Construct 64-bit descriptor
          descriptor = '0;

          descriptor[ADDRESSWIDTH-1:12] = nextLevelAddress[ADDRESSWIDTH-1:12];

          //==========================================
          // Final page descriptor
          //==========================================
          if(currentLevel == level - 1) begin
            // Final physical page must not overlap
            // any registered page table
            if(tablePage.exists(nextLevelAddress))
              return 0;
            // Valid final descriptor must be page type
            if(tlbConfig.VALID && !tlbConfig.TYPE)
              return 0;
            // Populate configured page attributes

            descriptor[63] = 1'b0;
            descriptor[62:59] = tlbConfig.PBHA;
            descriptor[58:52] = 7'b0000000;
            descriptor[51] = tlbConfig.DBM;
            descriptor[50:48] = 3'b000;
            descriptor[11] = tlbConfig.NG;
            descriptor[10] = 1'b1;
            descriptor[9:8] = tlbConfig.SH;
            descriptor[7:6] = 2'b00;
            descriptor[5] = tlbConfig.NS;
            descriptor[4:2] = tlbConfig.ATTRINDX;
            descriptor[1] = tlbConfig.TYPE;
            descriptor[0] = tlbConfig.VALID;
          end

          //==========================================
          // Intermediate table descriptor
          //==========================================
          else begin
            // Intermediate table must not overlap
            // a registered physical data page
            if(dataPage.exists(nextLevelAddress))
              return 0;
            // Register intermediate table page
            tablePage[nextLevelAddress] = 1;
            // Valid table descriptor
            descriptor[1:0] = 2'b11;
          end

          //==========================================
          // Store descriptor in associative array
          //==========================================

          if(memory.exists(entryAddress)) begin
            // Existing descriptor must match
            // the configured mapping
            if(memory[entryAddress] != descriptor)
              return 0;
          end
          else begin
            if(!writeMemory(entryAddress,descriptor))
              return 0;
          end

          // Move to next-level table or final page
          tableBase = nextLevelAddress;
        end

        //============================================
        // Register final physical page
        // No data randomization or initialization
        //============================================

        if(descriptor[1:0] == 2'b11)
          dataPage[tableBase] = 1;

      end
    end
  end

  // At least one mapping must be configured
  if(!foundMapping)
    return 0;
  return 1;

endfunction : initializeMemory


//==================================================
// Page Walker
// Translate virtual address to physical address
// using stored page table descriptors
//==================================================

function longint chiSubordinateNodeDriverProxy::pageWalker(
  input bit [15:0] selectedAsid,
  input longint virtualAddress,
  input longint baseAddress,
  output bit translationSuccess
);

  longint tableBase;
  longint entryAddress;
  longint pageIndex;
  longint pageOffset;
  longint physicalAddress;

  bit [63:0] descriptor;
  bit readSuccess;
  translationSuccess = 0;

  // Check memory initialization status
  if(!initializationSuccess)
    return 0;
  // Page Walker is available only in main memory SN

  if(!chiSubordinateNodeAgentConfigHandle.mainMemory)
    return 0;

  // Validate configured ASID
  if(selectedAsid >= numOfProcess)
    return 0;
  // Validate process-specific root address
  if(baseAddress != chiSubordinateNodeAgentConfigHandle.programBasedBaseAddress[selectedAsid])
    return 0;

  // Validate virtual address width
  if(virtualAddress < 0 || (virtualAddress >>($clog2(pageSize * 1024) + level * $clog2((pageSize * 1024)/8))) != 0)
    return 0;
  // Start Page Walker from root table
  tableBase = baseAddress;

  //==================================================
  // Walk through all configured levels
  //==================================================
  for(int currentLevel = 0; currentLevel < level; currentLevel++) begin
    // Check whether current table is registered
    if(!tablePage.exists(tableBase))
      return 0;

    // Extract corresponding 9-bit VA portion
    pageIndex = getPageIndex(virtualAddress,currentLevel);

    // Calculate descriptor physical address
    entryAddress = tableBase + (pageIndex * 8);

    // Read stored descriptor
    descriptor = readMemory(entryAddress,readSuccess);

    if(!readSuccess)
      return 0;

    // Check descriptor type and validity

    if(descriptor[1:0] != 2'b11)
      return 0;

    // Validate descriptor physical address width
    if(((descriptor & 64'h0000_FFFF_FFFF_F000) >> ADDRESSWIDTH) != 0)
      return 0;

    // Extract next-level physical page base
    tableBase = '0;
    tableBase[ADDRESSWIDTH-1:12] = descriptor[ADDRESSWIDTH-1:12];
    `uvm_info(get_type_name(),$sformatf("ASID=%0d VA=%0h Level=%0d Index=%0h Entry=%0h Descriptor=%0h NextBase=%0h",selectedAsid,virtualAddress,currentLevel,pageIndex,entryAddress,descriptor,tableBase),UVM_HIGH)

  end

  //==================================================
  // Final page descriptor validation
  //==================================================
  // Check access flag

  if(!descriptor[10])
    return 0;

  // Check whether final physical page is registered
  // Actual data need not exist in memory

  if(!dataPage.exists(tableBase))
    return 0;

  //==================================================
  // Calculate final physical address
  //==================================================

  // Extract lower page offset bits from VA
  pageOffset = virtualAddress & ((pageSize * 1024) - 1);
  // Add offset to final physical page base
  physicalAddress = tableBase + pageOffset;
  translationSuccess = 1;
  `uvm_info(get_type_name(),$sformatf("Translation completed: ASID=%0d VA=%0h PA=%0h",selectedAsid,virtualAddress,physicalAddress),UVM_MEDIUM)

  return physicalAddress;
endfunction : pageWalker

//==================================================
// Read memory
//==================================================

function bit [63:0] chiSubordinateNodeDriverProxy::readMemory(
  input longint address,
  output bit readSuccess
);
  readSuccess = 0;
  // Validate physical address

  if(address < 0 ||
     (address >> ADDRESSWIDTH) != 0 ||
     address % 8 != 0)
    return '0;

  // Check whether memory location exists
  if(!memory.exists(address))
    return '0;

  readSuccess = 1;
  return memory[address];

endfunction : readMemory

//==================================================
// Write memory
//==================================================

function bit chiSubordinateNodeDriverProxy::writeMemory(
  input longint address,
  input bit [63:0] data
);

  // Validate physical address

  if(address < 0 ||
     (address >> ADDRESSWIDTH) != 0 ||
     address % 8 != 0)
    return 0;
  // Store descriptor or actual transaction data
  memory[address] = data;
  return 1;
endfunction : writeMemory

//==================================================
// Display stored memory contents
//==================================================

function void chiSubordinateNodeDriverProxy::displayMemory();

  foreach(memory[address]) begin
    `uvm_info(get_type_name(),$sformatf("Memory Address = %0h Data = %016h",address,memory[address]),UVM_HIGH)
  end

endfunction : displayMemory

function void chiSubordinateNodeDriverProxy::receiveRequest(input chiStruct flit);
  chiSubordinateNodeTx tx;
  tx = chiSubordinateNodeTx::type_id::create("receivedRequest");
  chiSubordinateNodeSeqItemConverter::toClassReqFlit(flit, tx);
  requestQueue.push_back(tx);
endfunction : receiveRequest

function void chiSubordinateNodeDriverProxy::receiveWriteData(input chiStruct flit);
  chiSubordinateNodeTx tx;
  tx = chiSubordinateNodeTx::type_id::create("receivedWriteData");
  chiSubordinateNodeSeqItemConverter::toClassDataFlit(flit, tx);
  writeDataQueue.push_back(tx);
endfunction : receiveWriteData

function bit chiSubordinateNodeDriverProxy::sendResponse(
  output chiStruct flit, output chiSubordinateNodeTx tx);
  flit = '0;
  tx = null;
  if (responseQueue.size() == 0) return 0;
  tx = responseQueue.pop_front();
  if (tx == null) return 0;
  chiSubordinateNodeSeqItemConverter::fromClassRespFlit(tx, flit);
  return 1;
endfunction : sendResponse

function bit chiSubordinateNodeDriverProxy::sendReadData(
  output chiStruct flit, output chiSubordinateNodeTx tx);
  flit = '0;
  tx = null;
  if (readDataQueue.size() == 0) return 0;
  tx = readDataQueue.pop_front();
  if (tx == null) return 0;
  chiSubordinateNodeSeqItemConverter::fromClassDataFlit(tx, flit);
  return 1;
endfunction : sendReadData

function void chiSubordinateNodeDriverProxy::handleTransmissionCompletion(
  input chiSubordinateNodeTx tx,
  input bit isDataFlit,
  input bit transmissionSuccess);
  if (tx == null) return;
  if (!transmissionSuccess) abortedTransmissionCount++;
  else if (isDataFlit) transmittedDataCount++;
  else transmittedResponseCount++;
  // TODO: update outstanding transaction state.
endfunction : handleTransmissionCompletion

//==================================================
// Process incoming request
//==================================================

function void chiSubordinateNodeDriverProxy::processRequest();
  chiSubordinateNodeTx requestHandle;

  if(requestQueue.size() == 0)
    return;

  requestHandle = requestQueue.pop_front();

  if(requestHandle == null)
    return;

  case(requestHandle.opcode)
    readNoSnp: begin
      processReadRequest(requestHandle);
    end
    default: begin
      // Other request opcodes will be handled later
    end
  endcase

endfunction : processRequest

//==================================================
// Process read request
//==================================================

function void chiSubordinateNodeDriverProxy::processReadRequest(
  input chiSubordinateNodeTx requestHandle
);
  longint physicalAddress;
  longint lastAddress;
  int unsigned numberOfBytes;

  if(requestHandle == null)
    return;

  physicalAddress = requestHandle.addr;

  if(requestHandle.size > 6)
    return;

  numberOfBytes = 1 << requestHandle.size;

  if(physicalAddress < 0 ||
     (physicalAddress >> ADDRESSWIDTH) != 0)
    return;

  if(physicalAddress % numberOfBytes != 0)
    return;

  lastAddress = physicalAddress + numberOfBytes - 1;

  if((lastAddress >> ADDRESSWIDTH) != 0)
    return;

  if(requestHandle.order == 2'b10 ||
     requestHandle.order == 2'b11) begin
    generateReadReceipt(requestHandle);
  end

  generateReadData(requestHandle);

endfunction : processReadRequest

//==================================================
//  Generate read data
//==================================================

function void chiSubordinateNodeDriverProxy::generateReadData(
  input chiSubordinateNodeTx requestHandle
);
  bit [511:0] transactionData;
  bit [DW-1:0] flitData;
  bit [(DW/8)-1:0] byteEnable;
  int unsigned numberOfBytes;
  int unsigned bytesPerFlit;
  int unsigned numberOfFlits;
  int unsigned byteIndex;
  int unsigned laneOffset;
  int unsigned dataId;
  longint physicalAddress;
  longint flitAddress;

  if(requestHandle == null)
    return;

  if(requestHandle.size > 6)
    return;

  physicalAddress = requestHandle.addr;
  numberOfBytes = 1 << requestHandle.size;
  bytesPerFlit = DW/8;

  if(!readTransactionData(physicalAddress,requestHandle.size,transactionData))
    return;

  laneOffset = physicalAddress % bytesPerFlit;
  numberOfFlits = (laneOffset + numberOfBytes + bytesPerFlit - 1)/bytesPerFlit;
  flitAddress = physicalAddress - laneOffset;

  for(int flitIndex = 0; flitIndex < numberOfFlits; flitIndex++) begin
    flitData = '0;
    byteEnable = '0;

    for(int lane = 0; lane < bytesPerFlit; lane++) begin
      if((flitIndex * bytesPerFlit + lane) >= laneOffset) begin
        byteIndex = flitIndex * bytesPerFlit + lane - laneOffset;

        if(byteIndex < numberOfBytes) begin
          flitData[lane*8 +: 8] = transactionData[byteIndex*8 +: 8];
          byteEnable[lane] = 1'b1;
        end
      end
    end

    // DataID represents position within cache line in units of 16 bytes
    dataId = (flitAddress & 64'h3F)/16;
    prepareCompData(requestHandle,flitData,byteEnable,dataId);
    flitAddress += bytesPerFlit;
  end

endfunction : generateReadData

//==================================================
//  Prepare CompData
//==================================================

function void chiSubordinateNodeDriverProxy::prepareCompData(
  input chiSubordinateNodeTx requestHandle,
  input bit [DW-1:0] readData,
  input bit [(DW/8)-1:0] byteEnable,
  input int dataId
);
  chiSubordinateNodeTx compDataHandle;

  if(requestHandle == null)
    return;

  compDataHandle = chiSubordinateNodeTx::type_id::create("compData");

  compDataHandle.opcode = compData;
  compDataHandle.srcId = chiSubordinateNodeAgentConfigHandle.snNodeId;
  compDataHandle.tgtId = requestHandle.srcId;
  compDataHandle.txnId = requestHandle.txnId;
  compDataHandle.data = readData;
  compDataHandle.dataId = dataId;
  compDataHandle.be = byteEnable;
  compDataHandle.resp = '0;
  compDataHandle.respErr = '0;

  readDataQueue.push_back(compDataHandle);

endfunction : prepareCompData

//==================================================
//  Generate ReadReceipt
//==================================================

function void chiSubordinateNodeDriverProxy::generateReadReceipt(
  input chiSubordinateNodeTx requestHandle
);
  chiSubordinateNodeTx readReceiptHandle;

  if(requestHandle == null)
    return;

  readReceiptHandle = chiSubordinateNodeTx::type_id::create("readReceipt");

  readReceiptHandle.opcode = readReceipt;
  readReceiptHandle.srcId = chiSubordinateNodeAgentConfigHandle.snNodeId;
  readReceiptHandle.tgtId = requestHandle.srcId;
  readReceiptHandle.txnId = requestHandle.txnId;
  readReceiptHandle.respErr = '0;

  responseQueue.push_back(readReceiptHandle);

endfunction : generateReadReceipt

//==================================================
// Read 64-bit storage memory
//==================================================

function bit [63:0] chiSubordinateNodeDriverProxy::readStorageMemory(
  input longint address,
  output bit readSuccess
);
  readSuccess = 0;

  if(address < 0 ||
     (address >> ADDRESSWIDTH) != 0 ||
     address % 8 != 0)
    return '0;

  // Return descriptors for configured page table pages
  if(tablePage.exists(address & ~64'hFFF)) begin
    readSuccess = 1;
    if(memory.exists(address))
      return memory[address];
    return '0;
  end

  // Return zero for unwritten storage locations
  if(!storageMemory.exists(address)) begin
    readSuccess = 1;
    return '0;
  end

  readSuccess = 1;
  return storageMemory[address];

endfunction : readStorageMemory

//==================================================
// Read complete transaction data
//==================================================

function bit chiSubordinateNodeDriverProxy::readTransactionData(
  input longint address,
  input int unsigned size,
  output bit [511:0] transactionData
);
  int unsigned numberOfBytes;
  int unsigned byteOffset;
  longint currentAddress;
  longint alignedAddress;
  longint previousAddress;
  longint lastAddress;
  bit [63:0] memoryData;
  bit readSuccess;

  transactionData = '0;
  previousAddress = -1;

  if(size > 6)
    return 0;

  numberOfBytes = 1 << size;

  if(address < 0 ||
     (address >> ADDRESSWIDTH) != 0)
    return 0;

  lastAddress = address + numberOfBytes - 1;

  if((lastAddress >> ADDRESSWIDTH) != 0)
    return 0;

  for(int byteIndex = 0; byteIndex < numberOfBytes; byteIndex++) begin
    currentAddress = address + byteIndex;
    alignedAddress = currentAddress & ~64'h7;
    byteOffset = currentAddress[2:0];

    if(alignedAddress != previousAddress) begin
      memoryData = readStorageMemory(alignedAddress,readSuccess);
      if(!readSuccess)
        return 0;
      previousAddress = alignedAddress;
    end

    transactionData[byteIndex*8 +: 8] = memoryData[byteOffset*8 +: 8];
  end

  return 1;

endfunction : readTransactionData

`endif


