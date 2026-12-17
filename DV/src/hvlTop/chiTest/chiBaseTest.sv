`ifndef CHIBASETEST_INCLUDED
`define CHIBASETEST_INCLUDED


class chiBaseTest extends uvm_test;
  `uvm_component_utils(chiBaseTest)
  chiEnv chiEnvHandle;
  chiEnvConfig chiEnvConfigHandle;
//  longint levelIntermidiateAddress[][longint];
  longint normalMemoryPageStartingAddress[$];
  longint ioMemoryPageStartingAddress[$];
  longint tlbPageStartingAddress[$];
  int arrRnNodeIdQueue[$] = '{'h280,'h 301,'h 482, 'h143, 'h244};
  extern function new(string name="chiBaseTest",uvm_component parent=null);
  extern virtual function void build_phase(uvm_phase phase);
  extern virtual function void end_of_elaboration_phase(uvm_phase phase);
  extern virtual task run_phase(uvm_phase phase);
  extern virtual function void setUpEnvConfig();
  extern virtual function void setUpRequestNodeConfig();
  extern virtual function void setUpSubordinateNodeConfig();
  extern virtual function void setUpRequestNodeLocalProcessorConfig(int numOfLocalProcessor,int requestNodeId);
  extern virtual function void setUpStartingAddress();
  extern virtual function void setUpAsidBaseAddress();
  extern virtual function void setUpWalkerAddress();
  extern function automatic void dump_tlb_walker_map(string fname = "tlbAddressWalkerAddressMap.txt" );
endclass
function chiBaseTest::new(string name="chiBaseTest",uvm_component parent=null);
  super.new(name,parent);
endfunction 

function void chiBaseTest::setUpRequestNodeLocalProcessorConfig(int numOfLocalProcessor,int requestNodeId);
  chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requestNodeId].requestNodeLocalProcessorConfigHandle = new[numOfLocalProcessor];
  foreach(chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requestNodeId].requestNodeLocalProcessorConfigHandle[i]) begin 
    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requestNodeId].requestNodeLocalProcessorConfigHandle[i] = requestNodeLocalProcessorConfig :: type_id :: create($sformatf("requestNodeLocalProcessorConfig[%d]",i));
  end 
endfunction 

function void chiBaseTest::setUpRequestNodeConfig();
  chiEnvConfigHandle.chiRequestNodeAgentConfigHandle = new[chiEnvConfigHandle.numOfRequestNode];
  foreach(chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i]) begin 
    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i] = chiRequestNodeAgentConfig :: type_id :: create($sformatf("chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[%d]",i));
  
    if(!(uvm_config_db#(virtual chiRequestNodeDriverBfm) :: get(this,"",$sformatf("chiRequestNodeDriverBfmHandle[%d]",i),chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].chiRequestNodeDriverBfmHandle)))begin 
      `uvm_fatal("uvm_test_top","failed to get driver bfm")
    end 
   
    if(!(uvm_config_db#(virtual chiRequestNodeMonitorBfm) :: get(this,"",$sformatf("chiRequestNodeMonitorBfmHandle[%d]",i),chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].chiRequestNodeMonitorBfmHandle)))begin 
      `uvm_fatal("uvm_test_top","failed to get Monitor bfm")
    end 
    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].is_active = uvm_active_passive_enum'(UVM_ACTIVE);
    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeTypeEnumHandle = RN_TYPE[i]; // DUT-CONNECT: same type as its fabric port
    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].rnNodeId = arrRnNodeIdQueue.pop_front();
  
    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle = new[chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].localProcessorCount];

    foreach(chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j]) begin
      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j] = requestNodeLocalProcessorConfig :: type_id :: create($sformatf("chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[%d].chiRequestNodeLocalProcessorConfigHandle[%d]",i,j));  
      
      std::randomize(chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].securityLevelHandle)with{chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].securityLevelHandle inside {[0:4]};};

      //upate the base address for tlb based on asid 
      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].gptCacheGranuleSize = 6; //64 byte (2^6)
      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].gptNumOfWays=4;
      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].gptCacheSize = FOUREKILOBYTES;

      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].tlbCacheGranuleSize = 3;
      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].tlbNumOfWays=4;
      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].tlbCacheSize = FOUREKILOBYTES;

      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].dataCacheGranuleSize = 6;
      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].dataNumOfWays=4;
      chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[i].requestNodeLocalProcessorConfigHandle[j].gptCacheSize = FOUREKILOBYTES;
    end 
  end 
 // here test engineer can set the required type and local processor count for
 // each agent config 
 // and then set call setUpRequestNodeLocalProcessorConfig to create config
 // for each request node and then set config for each 
endfunction

function void chiBaseTest :: setUpStartingAddress();
  for(int i=normalMemAddressMapStartingAddress ; i<=tlbAddressMapEndingAddress; i += (pageSize *1024) )begin 
    if(i % (pageSize*1024) !=0) begin
      automatic int quotient;
      quotient = i /(pageSize*1024);
      i = (quotient +1) *(pageSize * 1024);
    end 
    if(i<normalMemAddressMapEndingAddress) begin
      normalMemoryPageStartingAddress.push_back(i); //default 256*2 num of page address //2 num of process 
    end 
    else if(i<ioAddressMapEndingAddress) begin 
      ioMemoryPageStartingAddress.push_back(i); //512 page address 
    end 
    else begin 
      tlbPageStartingAddress.push_back(i); //(512 +512) *2 
    end 
  end 
endfunction 

function void chiBaseTest :: setUpAsidBaseAddress();
  for(int subordinate=0;subordinate < chiEnvConfigHandle.numOfSubordinateNode ; subordinate++)begin
    if(chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].mainMemory ==1) begin 
      std::randomize(chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].programBasedBaseAddress) with{foreach(chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].programBasedBaseAddress[process1])chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].programBasedBaseAddress[process1] inside{tlbPageStartingAddress};};
      for(int i=0 ; i < tlbPageStartingAddress.size() ;i++) begin 
        for(int j=0;j<numOfProcess;j++) begin 
          if(tlbPageStartingAddress[i] == chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].programBasedBaseAddress[j])begin 
            tlbPageStartingAddress.delete(i);
            //break;
          end 
        end 
      end 
    end 
  end 
endfunction 

function void chiBaseTest:: setUpWalkerAddress();
  foreach(chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate]) begin 
    if(chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].mainMemory == 1) begin
      for(int process=0; process<numOfProcess ; process++) begin 
        longint levelIntermidiateAddress[][longint];
        levelIntermidiateAddress = new[level];
        foreach(chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].addressRangeTlbInfoStructHandle[tlbInfo]) begin  //only 1 set (0 to 1MB  by default )  
          for(int address=chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].addressRangeTlbInfoStructHandle[tlbInfo].startAddress ; address <= chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].addressRangeTlbInfoStructHandle[tlbInfo].endAddress ; address += pageSize*1024)begin  
            static int normalMemCount;
            static int ioMemCount;
            automatic longint partSelectIndex;
            automatic longint levelIndex;
            automatic int quotient;

           // count++;
             if(address % (pageSize*1024) != 0) begin 
               quotient = address/(pageSize*1024);
               address = (quotient +1) * (pageSize*1024);
             end 

            for(int levels =0 ; levels<level ; levels++) begin 
              automatic longint localAddress;
              automatic int usedBits;
              automatic byte mairbyte;
              automatic bit[($clog2(( pageSize* 1024  )/8))-1:0] partSelect;
              usedBits = ($clog2(pageSize * 1024)) + (level * ($clog2(( pageSize* 1024)/8)));
              if(levels ==0) begin 
                if(usedBits == ADDRESSWIDTH) begin 
                  partSelectIndex= ADDRESSWIDTH -1;
                end 
                else begin 
                  partSelectIndex = ADDRESSWIDTH - (ADDRESSWIDTH -usedBits)-1; //44;
                end 
              end 
              for(int i=partSelectIndex,j=$high(partSelect) ;i>(partSelectIndex -($clog2(( pageSize* 1024 )/8))) ;i--,j--) begin 
                partSelect[j] = address[i];
              end 

              partSelectIndex = partSelectIndex - ($clog2(( pageSize* 1024  )/8)); //47 38 
              
              if(levels ==0) begin 
                levelIndex = chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].programBasedBaseAddress[process];
                levelIndex = levelIndex + ((partSelect)* 8);  // 0 to 
              end 
              else begin 
                levelIndex = levelIntermidiateAddress[levels-1][levelIndex];  
                levelIndex = levelIndex + ((partSelect)* 8);  
              end 
              if(levelIntermidiateAddress[levels].exists(levelIndex)) begin  //0 1 ( level 1, level2 , level 3 , level 4 )
                localAddress = levelIntermidiateAddress[levels][levelIndex];
              end 
              else begin
                if(levels != level-1) begin 
                  std::randomize(localAddress) with{localAddress inside{tlbPageStartingAddress};}; //7000
                  for(int i=0 ;i < tlbPageStartingAddress.size();i++) begin 
                    if(tlbPageStartingAddress[i] == localAddress)begin 
                      tlbPageStartingAddress.delete(i);
                      break;
                    end
                  end
                  levelIntermidiateAddress[levels][levelIndex] = localAddress; 
                end 
                else begin //normal or io 
                  automatic int startingIndex;
                  startingIndex = (chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].addressRangeTlbInfoStructHandle[tlbInfo].tlbConfigStructHandle.ATTRINDX) * 8;
                  mairbyte = MAIR[startingIndex +: 8];
                  if(mairbyte[7:4] == 0)begin 
                    std::randomize(localAddress) with{localAddress inside{ioMemoryPageStartingAddress};};
                    for(int i=0 ;i < ioMemoryPageStartingAddress.size();i++) begin 
                      if(ioMemoryPageStartingAddress[i] == localAddress)begin 
                        ioMemoryPageStartingAddress.delete(i);
                        break;
                      end
                    end
                    levelIntermidiateAddress[levels][levelIndex] = localAddress;
                  end 
                  else begin 
                    std::randomize(localAddress) with{localAddress inside{normalMemoryPageStartingAddress};};
                    for(int i=0 ;i < normalMemoryPageStartingAddress.size();i++) begin 
                      if(normalMemoryPageStartingAddress[i] == localAddress)begin 
                        normalMemoryPageStartingAddress.delete(i);
                        break;
                      end
                    end
                    levelIntermidiateAddress[levels][levelIndex] = localAddress;
                  end 
                end 
              end 
              chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].addressRangeTlbInfoStructHandle[tlbInfo].walkerLevelAddress[process][address][levels] = localAddress;
              if(levels == level-1) begin 
                for(int requester=0;requester<chiEnvConfigHandle.numOfRequestNode ; requester++) begin 
                  automatic int startingIndex;
                  startingIndex = (chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[subordinate].addressRangeTlbInfoStructHandle[tlbInfo].tlbConfigStructHandle.ATTRINDX) * 8;
                  mairbyte = MAIR[startingIndex +: 8];
                  if(mairbyte[7:4] == 0)begin
                    ioMemCount++;
                    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requester].chiRequestNodeIoMemSamConfigHandle = new[ioMemCount](chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requester].chiRequestNodeIoMemSamConfigHandle);
                    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requester].chiRequestNodeIoMemSamConfigHandle[ioMemCount-1].physicalAddress = localAddress;
                    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requester].chiRequestNodeIoMemSamConfigHandle[ioMemCount-1].homeNodeTypeEnumHandle = HNI;
                  end 
                  else  begin 
                    normalMemCount++;
                    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requester].chiRequestNodeNormalMemSamConfigHandle = new[normalMemCount](chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requester].chiRequestNodeNormalMemSamConfigHandle);
                    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requester].chiRequestNodeNormalMemSamConfigHandle[normalMemCount-1].physicalAddress = localAddress;
                    chiEnvConfigHandle.chiRequestNodeAgentConfigHandle[requester].chiRequestNodeNormalMemSamConfigHandle[normalMemCount-1].homeNodeTypeEnumHandle = HNF;
                  end 
                end 
              end 
            end 
          end 
        end 
      end 
    end 
  end 
endfunction

function void chiBaseTest::setUpSubordinateNodeConfig();
  setUpStartingAddress();
  chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle = new[chiEnvConfigHandle.numOfSubordinateNode];
  foreach(chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[i]) begin
    chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[i] = chiSubordinateNodeAgentConfig :: type_id :: create($sformatf("chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[%d]",i));
    chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[i].is_active = uvm_active_passive_enum'(UVM_ACTIVE);
    chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[i].subordinateNodeTypeEnumHandle = SN_TYPE[i]; // DUT-CONNECT: same type as its fabric port
  end
  //update the tlb base address based on asid 
  chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[0].mainMemory = 1;
  setUpAsidBaseAddress();
  chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[0].numOfTlbInfo = 3;
  chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[0].addressRangeTlbInfoStructHandle = new[chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[0].numOfTlbInfo]; //now user can specify the shareability(which address rannge is snoopable and which is not using this config property )
 //below is basic level address map done if needed user can override this config before sequence is called or override in build phase 
 // each agent config
  //chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[0].addressRangeTlbInfoStructHandle[0] = '{startAddress:0,endAddress:((1<<20)/2)-1,tlbConfigStructHandle:'{PBHA:0,DBM:0,TYPE:0,NS:1,NG:1,ATTRINDX:3,SH:2,VALID:1,reserved1:0,reserved2:0,reserved3:0,reserved4:0,reserved5:0},walkerLevelAddress:'{0:'{default:'{level{0}}},1:'{default:'{level{0}}}    }};
  chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[0].addressRangeTlbInfoStructHandle[0] = '{startAddress:0,endAddress:((1<<20)/2)-1,tlbConfigStructHandle:'{PBHA:0,DBM:0,TYPE:0,NS:1,NG:1,ATTRINDX:3,SH:2,VALID:1,reserved1:0,reserved2:0,reserved3:0,reserved4:0,reserved5:0},walkerLevelAddress:'{ numOfProcess{'{default:'{level{0}}}}}};
  chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[0].addressRangeTlbInfoStructHandle[1] = '{startAddress:((1<<20)/2),endAddress:(1<<20)-1,tlbConfigStructHandle:'{PBHA:0,DBM:0,TYPE:0,NS:0,NG:1,ATTRINDX:5,SH:2,VALID:1,reserved1:0,reserved2:0,reserved3:0,reserved4:0,reserved5:0},walkerLevelAddress:'{numOfProcess{'{default:'{level{0}}}}}};
  chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[0].addressRangeTlbInfoStructHandle[2] = '{startAddress:(1<<20),endAddress:(1<<20)*2,tlbConfigStructHandle:'{PBHA:0,DBM:0,TYPE:0,NS:0,NG:1,ATTRINDX:0,SH:0,VALID:1,reserved1:0,reserved2:0,reserved3:0,reserved4:0,reserved5:0},walkerLevelAddress:'{numOfProcess{'{default:'{level{0}}}}}};
endfunction

function void chiBaseTest::setUpEnvConfig();
  chiEnvConfigHandle = chiEnvConfig :: type_id :: create("chiEnvConfigHandle");
  chiEnvConfigHandle.numOfRequestNode = NUMOFREQUESTNODE;
  chiEnvConfigHandle.numOfSubordinateNode = NUMOFSUBORDINATENODE; 
  setUpSubordinateNodeConfig();
  setUpRequestNodeConfig();
  setUpWalkerAddress();
  dump_tlb_walker_map("tlbAddressWalkerAddressMap.txt");  
//$display("hey life depends on this %p",chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[0].addressRangeTlbInfoStructHandle[0]);
endfunction 

function void chiBaseTest::build_phase(uvm_phase phase);
  super.build_phase(phase);
  //levelIntermidiateAddress = new[level];
  setUpEnvConfig();
  uvm_config_db#(chiEnvConfig) :: set(this,"chiEnvHandle","chiEnvConfigHandle",chiEnvConfigHandle);
  chiEnvHandle = chiEnv :: type_id :: create("chiEnvHandle",this);
endfunction 

function void chiBaseTest::end_of_elaboration_phase(uvm_phase phase);
  uvm_root::get().print_topology();
endfunction 

// Put this in the same scope as walkerLevelAddress (module or class).
// numOfProcess and level must be constants (parameter/localparam).

function void chiBaseTest::dump_tlb_walker_map(string fname = "tlbAddressWalkerAddressMap.txt");
  int     fd;
  longint key;
  string  sep;
  chiSubordinateNodeAgentConfig sub;

  fd = $fopen(fname, "w");
  if (fd == 0) begin
    `uvm_error(get_type_name(), $sformatf("Cannot open %s", fname))
    return;
  end

  sep = {18{"-"}};
  for (int l = 0; l < level; l++)
    sep = {sep, "-+-", {18{"-"}}};

  $fdisplay(fd, "TLB Address Walker Address Map");
  $fdisplay(fd, "Processes: %0d  Levels: %0d\n", numOfProcess, level);

  foreach (chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[s]) begin
    sub = chiEnvConfigHandle.chiSubordinateNodeAgentConfigHandle[s];
    if (sub.mainMemory != 1) continue;

    foreach (sub.addressRangeTlbInfoStructHandle[t]) begin
      $fdisplay(fd, "#### Subordinate %0d | TLB range %0d : 0x%h - 0x%h ####\n", s, t,
                sub.addressRangeTlbInfoStructHandle[t].startAddress,
                sub.addressRangeTlbInfoStructHandle[t].endAddress);

      for (int p = 0; p < numOfProcess; p++) begin
        $fdisplay(fd, "==================== Process %0d (%0d entries) ====================",
                  p, sub.addressRangeTlbInfoStructHandle[t].walkerLevelAddress[p].num());

        if (sub.addressRangeTlbInfoStructHandle[t].walkerLevelAddress[p].num() == 0) begin
          $fdisplay(fd, "  <no entries>\n");
          continue;
        end

        $fwrite(fd, "%18s", "VA");
        for (int l = 0; l < level; l++)
          $fwrite(fd, " | %18s", $sformatf("Level %0d", l));
        $fwrite(fd, "\n%s\n", sep);

        if (sub.addressRangeTlbInfoStructHandle[t].walkerLevelAddress[p].first(key)) begin
          do begin
            $fwrite(fd, "0x%h", key);
            for (int l = 0; l < level; l++)
              $fwrite(fd, " | 0x%h", sub.addressRangeTlbInfoStructHandle[t].walkerLevelAddress[p][key][l]);
            $fwrite(fd, "\n");
          end while (sub.addressRangeTlbInfoStructHandle[t].walkerLevelAddress[p].next(key));
        end
        $fwrite(fd, "%s\n\n", sep);
      end
    end
  end

  $fclose(fd);
  `uvm_info(get_type_name(), $sformatf("Address map written to %s", fname), UVM_LOW)
endfunction

task chiBaseTest::run_phase(uvm_phase phase);
  chiVirtualBaseSequence chiVirtualBaseSequenceHandle; // SIM-FIX: nothing was started, so the test ended at time 0
  super.run_phase(phase);
  phase.raise_objection(this,"raised objection from the test");
  chiVirtualBaseSequenceHandle = chiVirtualBaseSequence :: type_id :: create("chiVirtualBaseSequenceHandle");
  chiVirtualBaseSequenceHandle.chiEnvConfigHandle = chiEnvConfigHandle;
  chiVirtualBaseSequenceHandle.start(chiEnvHandle.chiVirtualSequencerHandle);
  phase.drop_objection(this,"drop objection from the test");
endtask 


`endif 
