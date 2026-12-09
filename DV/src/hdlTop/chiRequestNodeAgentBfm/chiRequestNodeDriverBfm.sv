`ifndef CHIREQUESTNODEDRIVERBFM_INCLUDED
`define CHIREQUESTNODEDRIVERBFM_INCLUDED

interface chiRequestNodeDriverBfm(chiInterface chiInterfaceHandle); // here define the ports in correct manner preferably use wire or logic data type //if there is going to be passive data type use wire (if there is no reset task which drives 'z
  timeunit 1ns;
  timeprecision 1ps;
import chiGlobalsPkg::*;

clocking chiRequestNodeCb@(posedge chiInterfaceHandle.clk);
  default input #1step output #1step;
  input reset = chiInterfaceHandle.reset;
  input txReqLcrdv = chiInterfaceHandle.TXREQLCRDV;
  input txRspLcrdv = chiInterfaceHandle.TXRSPLCRDV;
  input txDataLcrdv = chiInterfaceHandle.TXDATLCRDV;
  output txRespLcrdv = chiInterfaceHandle.TXRSPLCRDV;
  //here heirarchicak mapping of signals must be done to clocking block variables 
endclocking 

task checkForCreditAvailability(input channelNameEnum channelNameEnumHandle,int count);
  if(count ==0) begin 
    do begin 
      if(channelNameEnumHandle ==txReq) begin 
        $rose(chiRequestNodeCb.txReqLcrdv);
      end 
      if(channelNameEnumHandle == txData) begin
        $rose(chiRequestNodeCb.txDataLcrdv);
      end 
      if(channelNameEnumHandle == txResp)begin
        $rose(chiRequestNodeCb.txRspLcrdv);
      end 
    end @(chiRequestNodeCb);
   end 
  end
endtask

task chiRequesterNodeWaitForReset();
  do begin 
    @(chiRequestNodeCb);
  end while(chiRequestNodeCb.reset==1);
endtask 

task chiRequestNodeReqGetLcrd(output int resourcePlane);
  //drive activating signals + wait for lcrd 
endtask 

task chiRequestNodeReqDriveFlit(input chiStruct chiStructHandle);
  
endtask 

task chiRequestNodeDataGetLcrd();

endtask 

task chiRequestNodeDataDriveFlit(input chiStruct chiStructHandle);

endtask 

task chiRequestNodeRespGetLcrd();

endtask

task chiRequestNodeRespDriveFlit(input chiStruct chiStructHandle);
endtask 


task chiRequestNodeSnpDriveLcrd(input int resourcePlane,input int numOfCycles);//we are selecting the resource plane
  repeat(numOfCycles)begin 
     @(chiRequestNodeCb);
  end 
  chiRequestNodeCb.txRespLcrdv<=1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txRespLcrdv<=0;
endtask


task chiRequestNodeSnpGetFlit(output chiStruct chiStructHandle);
endtask

task chiRequestNodeDataDriveLcrd();
endtask


task chiRequestNodeDataGetFlit(output chiStruct chiStructHandle);
endtask

task chiRequestNodeRespDriveLcrd();
endtask


task chiRequestNodeRespGetFlit(output chiStruct chiStructHandle);
endtask


endinterface 

`endif 
