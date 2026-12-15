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

task chiRequestNodeReqGetLcrd(output chiStruct chiStructHandle);
  chiRequestNodeCb.txLinkActiveReq<=1;
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);

  while(|(chiRequestNodeCb.txReqLcrdv)==0 && |(chiRequestNodeCb.txReqLcrdShv)==0) begin 
    @(chiRequestNodeCb);
  end

  chiStructHandle.TXREQLCRDV = chiRequestNodeCb.txReqLcrdv;
  chiStructHandle.TXREQLCRDSHV = chiRequestNodeCb.txReqLcrdShv;
  //drive activating signals + wait for lcrd 
endtask 

task chiRequestNodeReqDriveFlit(input chiStruct chiStructHandle); 
  chiRequestNodeCb.txLinkActiveReq<=1;
   do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);

  chiRequestNodeCb.txReqFlitPend =1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txReqFlitV=1;
  chiRequestNodeCb.txReqFlitRp = chiStructHandle.TXREQFLITRP;
  chiRequestNodeCb.txReqSharedCrd = chiStructHandle.TXREQSHAREDCRD;
  chiRequestNodeCb.txReqFlit = chiStructHandle.TXREQFLIT;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txReqFlitV=0;
  chiRequestNodeCb.txReqFlitPend =0;
endtask 

task chiRequestNodeDataGetLcrd();
  chiRequestNodeCb.txLinkActiveReq<=1;
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);

  
  while(|(chiRequestNodeCb.txDataLcrdv)==0 && |(chiRequestNodeCb.txDataLcrdShv)==0) begin  
    @(chiRequestNodeCb); 
  end 
  chiStructHandle.TXDATALCRDV = chiRequestNodeCb.txDataLcrdv;
  chiStructHandle.TXDATALCRDSHV = chiRequestNodeCb.txDataLcrdShv;
  
endtask 

task chiRequestNodeDataDriveFlit(input chiStruct chiStructHandle);
  chiRequestNodeCb.txLinkActiveReq<=1;
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);
  
  chiRequestNodeCb.txDataFlitPend =1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txDataFlitV=1;
  chiRequestNodeCb.txDataFlit = chiStructHandle.TXDATAFLIT;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txDataFlitV=0;
  chiRequestNodeCb.txDataFlitPend =0;

endtask 

task chiRequestNodeRespGetLcrd();
  chiRequestNodeCb.txLinkActiveReq<=1;
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);

  while(|(chiRequestNodeCb.txRespLcrdv)==0 && |(chiRequestNodeCb.txRespLcrdShv)==0) begin
    @(chiRequestNodeCb); 
  end 
  chiStructHandle.TXRESPLCRDV = chiRequestNodeCb.txRespLcrdv;
  chiStructHandle.TXRESPLCRDSHV = chiRequestNodeCb.txRespLcrdShv;
  
endtask

task chiRequestNodeRespDriveFlit(input chiStruct chiStructHandle);
  chiRequestNodeCb.txLinkActiveReq<=1;
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);
  
  chiRequestNodeCb.txRespFlitPend =1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txRespFlitV=1;
  chiRequestNodeCb.txRespFlit = chiStructHandle.TXRSPFLIT;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txRespFlitV=0;
  chiRequestNodeCb.txRespFlitPend =0;
endtask 


task chiRequestNodeSnpDriveLcrd(input int resourcePlane,input int numOfCycles,bit shared );//we are selecting the resource plane
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.rxLinkActiveReq);
  
  chiRequestNodeCb.rxLinkActiveAck <=1;

  repeat(numOfCycles)begin 
     @(chiRequestNodeCb);
  end 
  if(shared)begin 
    chiRequestNodeCb.rxSnpLcrdShv <=1;
    @(chiRequestNodeCb);
    chiRequestNodeCb.rxSnpLcrdShv <=0;
    return;
  end 
  chiRequestNodeCb.rxSnpLcrdv[resourcePlane]<=1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.rxSnpLcrdv[resourcePlane]<=0;
  chiRequestNodeCb.rxLinkActiveAck <=1;      
endtask


task chiRequestNodeSnpGetFlit(output chiStruct chiStructHandle);
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.rxLinkActiveReq);
  
  chiRequestNodeCb.rxLinkActiveAck <=1;

  while(chiRequestNodeCb.rxSnpFlitPend==0) begin 
    @(chiRequestNodeCb);
  end 
 
  do begin 
    @(chiRequestNodeCb);
  end while(|chiRequestNodeCb.rxSnpFlitRP==0 && chiRequestNodeCb.rxSnpSharedCrd==0);
  chiStructHandle.rxSnpFlitRp <= chiRequestNodeCb.rxSnpFlitRP;
  chiStructHandle.rxSnpSharedCrd <= chiRequestNodeCb.rxSnpSharedCrd;
  chiStructHandle.rxSnpFlit = chiRequestNodeCb.rxSnpFlit;
  chiRequestNodeCb.rxLinkActiveAck <=0;     
endtask

task chiRequestNodeDataDriveLcrd(input int numOfCycles);
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.rxLinkActiveReq);
  
  chiRequestNodeCb.rxLinkActiveAck <=1;

  repeat(numOfCycles)begin 
     @(chiRequestNodeCb);
  end 
  chiRequestNodeCb.rxDataLcrdv<=1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.rxDataLcrdv<=0;
  chiRequestNodeCb.rxLinkActiveAck <=0;      
endtask


task chiRequestNodeDataGetFlit(output chiStruct chiStructHandle);
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.rxLinkActiveReq);
  
  chiRequestNodeCb.rxLinkActiveAck <=1;

  while(chiRequestNodeCb.rxDataFliPend==0) begin 
    @(chiRequestNodeCb);
  end 
 
  do begin 
    @(chiRequestNodeCb);
  end while(chiRequestNodeCb.rxDataFlitV);
  chiStructHandle.rxDataFlit = chiRequestNodeCb.rxDataFlit;
  chiRequestNodeCb.rxDataActiveAck <=0;     
endtask

task chiRequestNodeRespDriveLcrd();
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.rxLinkActiveReq);
  
  chiRequestNodeCb.rxLinkActiveAck <=1;

  repeat(numOfCycles)begin 
     @(chiRequestNodeCb);
  end 
  chiRequestNodeCb.rxRespLcrdv<=1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.rxRespLcrdv<=0;
  chiRequestNodeCb.rxLinkActiveAck <=0;      
endtask


task chiRequestNodeRespGetFlit(output chiStruct chiStructHandle);
   do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.rxLinkActiveReq);
  
  chiRequestNodeCb.rxLinkActiveAck <=1;

  while(chiRequestNodeCb.rxRespFliPend==0) begin 
    @(chiRequestNodeCb);
  end 
 
  do begin 
    @(chiRequestNodeCb);
  end while(chiRequestNodeCb.rxRespFlitV);
  chiStructHandle.rxRespFlit = chiRequestNodeCb.rxRespFlit;
  chiRequestNodeCb.rxLinkActiveAck <=0;      
endtask


endinterface 

`endif 
