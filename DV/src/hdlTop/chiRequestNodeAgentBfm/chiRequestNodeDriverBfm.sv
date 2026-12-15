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
  // COMPILE-FIX: was "output"; chiRequestNodeRespGetLcrd reads it, and an
  // output clockvar cannot be read. TXRSPLCRDV is driven by the receiver.
  input txRespLcrdv = chiInterfaceHandle.TXRSPLCRDV;
  //here heirarchicak mapping of signals must be done to clocking block variables 
  // COMPILE-FIX: every clockvar below is used by a task in this file but was
  // never declared.
  output txLinkActiveReq = chiInterfaceHandle.TXLINKACTIVEREQ;
  input  txLinkActiveAck = chiInterfaceHandle.TXLINKACTIVEACK;
  input  rxLinkActiveReq = chiInterfaceHandle.RXLINKACTIVEREQ;
  output rxLinkActiveAck = chiInterfaceHandle.RXLINKACTIVEACK;
  input  txReqLcrdShv    = chiInterfaceHandle.TXREQLCRDSHV;
  output txReqFlitPend   = chiInterfaceHandle.TXREQFLITPEND;
  output txReqFlitV      = chiInterfaceHandle.TXREQFLITV;
  output txReqFlitRp     = chiInterfaceHandle.TXREQFLITRP;
  output txReqSharedCrd  = chiInterfaceHandle.TXREQSHAREDCRD;
  output txReqFlit       = chiInterfaceHandle.TXREQFLIT;
  output txDataFlitPend  = chiInterfaceHandle.TXDATFLITPEND;
  output txDataFlitV     = chiInterfaceHandle.TXDATFLITV;
  output txDataFlit      = chiInterfaceHandle.TXDATFLIT;
  output txRespFlitPend  = chiInterfaceHandle.TXRSPFLITPEND;
  output txRespFlitV     = chiInterfaceHandle.TXRSPFLITV;
  output txRespFlit      = chiInterfaceHandle.TXRSPFLIT;
  output rxSnpLcrdShv    = chiInterfaceHandle.RXSNPLCRDSHV;
  output rxSnpLcrdv      = chiInterfaceHandle.RXSNPLCRDV;
  input  rxSnpFlitPend   = chiInterfaceHandle.RXSNPFLITPEND;
  input  rxSnpFlitRP     = chiInterfaceHandle.RXSNPFLITRP;
  input  rxSnpSharedCrd  = chiInterfaceHandle.RXSNPSHAREDCRD;
  input  rxSnpFlit       = chiInterfaceHandle.RXSNPFLIT;
  output rxDataLcrdv     = chiInterfaceHandle.RXDATLCRDV;
  input  rxDataFlitPend  = chiInterfaceHandle.RXDATFLITPEND;
  input  rxDataFlitV     = chiInterfaceHandle.RXDATFLITV;
  input  rxDataFlit      = chiInterfaceHandle.RXDATFLIT;
  output rxRespLcrdv     = chiInterfaceHandle.RXRSPLCRDV;
  input  rxRespFlitPend  = chiInterfaceHandle.RXRSPFLITPEND;
  input  rxRespFlitV     = chiInterfaceHandle.RXRSPFLITV;
  input  rxRespFlit      = chiInterfaceHandle.RXRSPFLIT;
endclocking 

// COMPILE-FIX: this task did not parse ("end @(chiRequestNodeCb);" is not a
// do-while terminator, and it had one "end" too many). Nothing calls it: every
// call in chiRequestNodeDriverProxy is commented out. Body kept as a comment.
/*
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
*/

task chiRequesterNodeWaitForReset();
  do begin 
    @(chiRequestNodeCb);
  end while(chiRequestNodeCb.reset==1);
endtask 

// SIM-FIX: added for the driver proxy's reset thread. It must first see reset
// asserted; waiting only for "reset == 0" returned on the first clock.
task chiRequesterNodeWaitForResetAssert();
  do begin 
    @(chiRequestNodeCb);
  end while(chiRequestNodeCb.reset==0);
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

  // COMPILE-FIX: clockvar drives must use "<=", not "=" (all of them below)
  chiRequestNodeCb.txReqFlitPend <=1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txReqFlitV<=1;
  chiRequestNodeCb.txReqFlitRp <= chiStructHandle.TXREQFLITRP;
  chiRequestNodeCb.txReqSharedCrd <= chiStructHandle.TXREQSHAREDCRD;
  chiRequestNodeCb.txReqFlit <= chiStructHandle.TXREQFLIT;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txReqFlitV<=0;
  chiRequestNodeCb.txReqFlitPend <=0;
endtask 

task chiRequestNodeDataGetLcrd(output chiStruct chiStructHandle); // COMPILE-FIX: chiStructHandle was written but not declared; the proxy passes one
  chiRequestNodeCb.txLinkActiveReq<=1;
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);

  
  // COMPILE-FIX: chiInterface has no TXDATLCRDSHV (shared credits exist only
  // on REQ and SNP), so the txDataLcrdShv term and its copy are removed.
  while(|(chiRequestNodeCb.txDataLcrdv)==0 /*&& |(chiRequestNodeCb.txDataLcrdShv)==0*/) begin  
    @(chiRequestNodeCb); 
  end 
  chiStructHandle.TXDATALCRDV = chiRequestNodeCb.txDataLcrdv;
  //chiStructHandle.TXDATALCRDSHV = chiRequestNodeCb.txDataLcrdShv;
  
endtask 

task chiRequestNodeDataDriveFlit(input chiStruct chiStructHandle);
  chiRequestNodeCb.txLinkActiveReq<=1;
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);
  
  chiRequestNodeCb.txDataFlitPend <=1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txDataFlitV<=1;
  chiRequestNodeCb.txDataFlit <= chiStructHandle.TXDATAFLIT;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txDataFlitV<=0;
  chiRequestNodeCb.txDataFlitPend <=0;

endtask 

task chiRequestNodeRespGetLcrd(output chiStruct chiStructHandle); // COMPILE-FIX: chiStructHandle was written but not declared; the proxy passes one
  chiRequestNodeCb.txLinkActiveReq<=1;
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);

  // COMPILE-FIX: chiInterface has no TXRSPLCRDSHV (shared credits exist only
  // on REQ and SNP), so the txRespLcrdShv term and its copy are removed.
  while(|(chiRequestNodeCb.txRespLcrdv)==0 /*&& |(chiRequestNodeCb.txRespLcrdShv)==0*/) begin
    @(chiRequestNodeCb); 
  end 
  chiStructHandle.TXRESPLCRDV = chiRequestNodeCb.txRespLcrdv;
  //chiStructHandle.TXRESPLCRDSHV = chiRequestNodeCb.txRespLcrdShv;
  
endtask

task chiRequestNodeRespDriveFlit(input chiStruct chiStructHandle);
  chiRequestNodeCb.txLinkActiveReq<=1;
  do begin 
    @(chiRequestNodeCb);
  end while(!chiRequestNodeCb.txLinkActiveAck);
  
  chiRequestNodeCb.txRespFlitPend <=1;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txRespFlitV<=1;
  chiRequestNodeCb.txRespFlit <= chiStructHandle.TXRSPFLIT;
  @(chiRequestNodeCb);
  chiRequestNodeCb.txRespFlitV<=0;
  chiRequestNodeCb.txRespFlitPend <=0;
endtask 


task chiRequestNodeSnpDriveLcrd(input int resourcePlane,input int numOfCycles,bit shared=0 ); // COMPILE-FIX: default for shared; the proxy calls it with 2 arguments//we are selecting the resource plane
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
  // COMPILE-FIX: "=" not "<=": an output argument is copied out when the task
  // returns, before a nonblocking update would land, so the caller got stale values.
  chiStructHandle.rxSnpFlitRp = chiRequestNodeCb.rxSnpFlitRP;
  chiStructHandle.rxSnpSharedCrd = chiRequestNodeCb.rxSnpSharedCrd;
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

  while(chiRequestNodeCb.rxDataFlitPend==0) begin // COMPILE-FIX: was rxDataFliPend 
    @(chiRequestNodeCb);
  end 
 
  do begin 
    @(chiRequestNodeCb);
  end while(chiRequestNodeCb.rxDataFlitV);
  chiStructHandle.rxDataFlit = chiRequestNodeCb.rxDataFlit;
  chiRequestNodeCb.rxLinkActiveAck <=0; // COMPILE-FIX: was rxDataActiveAck, no such signal     
endtask

task chiRequestNodeRespDriveLcrd(input int numOfCycles); // COMPILE-FIX: numOfCycles was used but not declared (same signature as chiRequestNodeDataDriveLcrd)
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

  while(chiRequestNodeCb.rxRespFlitPend==0) begin // COMPILE-FIX: was rxRespFliPend 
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
