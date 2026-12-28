`ifndef CHISUBORDINATENODEDRIVERBFM_INCLUDED
`define CHISUBORDINATENODEDRIVERBFM_INCLUDED

interface chiSubordinateNodeDriverBfm(
  chiInterface chiInterfaceHandle
);

  timeunit 1ns;
  timeprecision 1ps;

  import chiGlobalsPkg::*;

  bit driverEnabled;

  function automatic void enableDriver();
    driverEnabled = 1;
  endfunction

  task automatic waitForClock();
    do begin
      @(negedge chiInterfaceHandle.clk);
    end while (chiInterfaceHandle.reset);
  endtask : waitForClock

  //--------------------------------------------------
  // RXREQ and RXDAT receive buffers
  //--------------------------------------------------

  logic [$bits(chiInterfaceHandle.RXREQFLIT)-1:0] reqBuffer[BUFFER_DEPTH];

  logic [$bits(chiInterfaceHandle.RXDATFLIT)-1:0] datBuffer[BUFFER_DEPTH];

  //--------------------------------------------------
  // RXREQ FIFO pointers and counters
  //--------------------------------------------------

  bit [4:0] reqWriteCount;
  bit [4:0] reqReadCount;

  wire [3:0] reqWritePtr = reqWriteCount[3:0];
  wire [3:0] reqReadPtr  = reqReadCount[3:0];

  wire [4:0] reqBufferCount = reqWriteCount - reqReadCount;

  //--------------------------------------------------
  // RXDAT FIFO pointers and counters
  //--------------------------------------------------

  bit [4:0] datWriteCount;
  bit [4:0] datReadCount;

  wire [3:0] datWritePtr = datWriteCount[3:0];
  wire [3:0] datReadPtr  = datReadCount[3:0];

  wire [4:0] datBufferCount = datWriteCount - datReadCount;

  //--------------------------------------------------
  // Outstanding receive credits
  //--------------------------------------------------

  int unsigned reqCreditOutstanding;
  int unsigned datCreditOutstanding;

  //--------------------------------------------------
  // Available transmit credits
  //--------------------------------------------------

  int unsigned txRspCredits;
  int unsigned txDatCredits;

  //--------------------------------------------------
  // Link management variables
  //--------------------------------------------------

  bit rxLinkActiveAck;
  bit txLinkActiveReq;

  //--------------------------------------------------
  // Clocking block
  //--------------------------------------------------

  clocking chiSubordinateNodeCb
    @(posedge chiInterfaceHandle.clk);

    default input #1step output #0;

    // Reset

    input reset =
      chiInterfaceHandle.reset;

    // Link management

    input rxLinkActiveReq =
      chiInterfaceHandle.RXLINKACTIVEREQ;

    inout rxLinkActiveAck =
      chiInterfaceHandle.RXLINKACTIVEACK;

    output txLinkActiveReq =
      chiInterfaceHandle.TXLINKACTIVEREQ;

    input txLinkActiveAck =
      chiInterfaceHandle.TXLINKACTIVEACK;

    // RXREQ channel

    input rxReqFlitV = chiInterfaceHandle.RXREQFLITV;

    input rxReqFlit = chiInterfaceHandle.RXREQFLIT;

    output rxReqLcrdV = chiInterfaceHandle.RXREQLCRDV;

    output rxReqLcrdShV = chiInterfaceHandle.RXREQLCRDSHV;

    // RXDAT channel

    input rxDatFlitV = chiInterfaceHandle.RXDATFLITV;

    input rxDatFlit = chiInterfaceHandle.RXDATFLIT;

    output rxDatLcrdV = chiInterfaceHandle.RXDATLCRDV;

    // TXRSP channel

    input txRspLcrdV = chiInterfaceHandle.TXRSPLCRDV;

    inout txRspFlitV = chiInterfaceHandle.TXRSPFLITV;

    output txRspFlitPend = chiInterfaceHandle.TXRSPFLITPEND;

    output txRspFlit = chiInterfaceHandle.TXRSPFLIT;

    // TXDAT channel

    input txDatLcrdV = chiInterfaceHandle.TXDATLCRDV;

    inout txDatFlitV = chiInterfaceHandle.TXDATFLITV;

    output txDatFlitPend = chiInterfaceHandle.TXDATFLITPEND;

    output txDatFlit = chiInterfaceHandle.TXDATFLIT;

  endclocking : chiSubordinateNodeCb

  //--------------------------------------------------
  // Link management
  //--------------------------------------------------

  task automatic linkManagement();

    @(chiSubordinateNodeCb);

    if (chiSubordinateNodeCb.reset) begin

      rxLinkActiveAck = 1'b0;
      txLinkActiveReq = 1'b0;

    end
    else begin

      // Automatically initiate TX link activation

      txLinkActiveReq = 1'b1;

      // Acknowledge HN link activation

      if (chiSubordinateNodeCb.rxLinkActiveReq)
        rxLinkActiveAck = 1'b1;

      // Partial RX link deactivation handling

      else if (reqCreditOutstanding == 0 && datCreditOutstanding == 0)

        rxLinkActiveAck = 1'b0;

    end

    chiSubordinateNodeCb.rxLinkActiveAck <= rxLinkActiveAck;

    chiSubordinateNodeCb.txLinkActiveReq <= txLinkActiveReq;
    $display("TIME=%0t AFTER ACK ASSIGNMENT: REQ=%0b ACK=%0b",
               $time,
               chiSubordinateNodeCb.rxLinkActiveReq,
               rxLinkActiveAck);

  endtask : linkManagement

  //--------------------------------------------------
  // 1. RXREQ credit management and flit capture
  //--------------------------------------------------

  task automatic chiSubordinateNodeReqDriveLcrd();
    bit [4:0] currentBufferCount;

    @(chiSubordinateNodeCb);

    // Default: no credit grant

    chiSubordinateNodeCb.rxReqLcrdV <= '0;
    chiSubordinateNodeCb.rxReqLcrdShV <= 1'b0;

    if (chiSubordinateNodeCb.reset) begin

      reqWriteCount = reqReadCount;

      reqCreditOutstanding = 0;

    end
    else begin

      //----------------------------------------------
      // Capture incoming request flit
      //----------------------------------------------

      if (chiSubordinateNodeCb.rxReqFlitV &&
          reqCreditOutstanding > 0 &&
          reqBufferCount < BUFFER_DEPTH) begin

        reqBuffer[reqWritePtr] = chiSubordinateNodeCb.rxReqFlit;

        reqWriteCount++;

        reqCreditOutstanding--;

      end

      //----------------------------------------------
      // Grant a request credit to HN
      //----------------------------------------------

      currentBufferCount = reqWriteCount - reqReadCount;
      if (chiSubordinateNodeCb.rxLinkActiveReq &&
          chiSubordinateNodeCb.rxLinkActiveAck &&
          reqCreditOutstanding < MAX_LCREDIT &&
          (int'(currentBufferCount) +
           reqCreditOutstanding) < BUFFER_DEPTH) begin

        chiSubordinateNodeCb.rxReqLcrdV <= 1'b1;
        reqCreditOutstanding++;

      end

    end
    $display("TIME=%0t REQ_FLITV=%0b REQ_LCRDV=%0b REQ_OUTSTANDING=%0d REQ_BUFFER=%0d",
               $time,
               chiSubordinateNodeCb.rxReqFlitV,
               chiInterfaceHandle.RXREQLCRDV,
               reqCreditOutstanding,
               reqBufferCount);

  endtask : chiSubordinateNodeReqDriveLcrd

  //--------------------------------------------------
  // 2. RXDAT credit management and flit capture
  //--------------------------------------------------

  task automatic chiSubordinateNodeDataDriveLcrd();
    bit [4:0] currentBufferCount;

    @(chiSubordinateNodeCb);

    // Default: no credit grant

    chiSubordinateNodeCb.rxDatLcrdV <= 1'b0;

    if (chiSubordinateNodeCb.reset) begin

      datWriteCount = datReadCount;

      datCreditOutstanding = 0;

    end
    else begin

      //----------------------------------------------
      // Capture incoming data flit
      //----------------------------------------------

      if (chiSubordinateNodeCb.rxDatFlitV &&
          datCreditOutstanding > 0 &&
          datBufferCount < BUFFER_DEPTH) begin

        datBuffer[datWritePtr] = chiSubordinateNodeCb.rxDatFlit;

        datWriteCount++;

        datCreditOutstanding--;

      end

      //----------------------------------------------
      // Grant a data credit to HN
      //----------------------------------------------

      currentBufferCount = datWriteCount - datReadCount;
      if (chiSubordinateNodeCb.rxLinkActiveReq &&
          chiSubordinateNodeCb.rxLinkActiveAck &&

          datCreditOutstanding < MAX_LCREDIT &&

          (int'(currentBufferCount) +
           datCreditOutstanding) < BUFFER_DEPTH) begin

        chiSubordinateNodeCb.rxDatLcrdV <= 1'b1;

        datCreditOutstanding++;

      end

    end
    $display("TIME=%0t LINK_REQ=%0b LINK_ACK=%0b DAT_FLITV=%0b DAT_LCRDV=%0b OUTSTANDING=%0d BUFFER=%0d",
               $time,
               chiSubordinateNodeCb.rxLinkActiveReq,
               chiSubordinateNodeCb.rxLinkActiveAck,
               chiSubordinateNodeCb.rxDatFlitV,
               chiInterfaceHandle.RXDATLCRDV,
               datCreditOutstanding,
               datBufferCount);
  endtask : chiSubordinateNodeDataDriveLcrd

  //--------------------------------------------------
  // 3. TXRSP credit management
  //--------------------------------------------------

  task automatic chiSubordinateNodeRespGetLcrd();

    @(chiSubordinateNodeCb);

    if (chiSubordinateNodeCb.reset) begin

      txRspCredits = 0;

    end
    else begin

      // Consume credit when response is transmitted

      if (chiSubordinateNodeCb.txRspFlitV && txRspCredits > 0)

        txRspCredits--;

      // Receive response credit from HN

      if (chiSubordinateNodeCb.txRspLcrdV && txRspCredits < MAX_LCREDIT)

        txRspCredits++;

    end

  endtask : chiSubordinateNodeRespGetLcrd

  //--------------------------------------------------
  // 4. TXDAT credit management
  //--------------------------------------------------

  task automatic chiSubordinateNodeDataGetLcrd();

    @(chiSubordinateNodeCb);

    if (chiSubordinateNodeCb.reset) begin

      txDatCredits = 0;

    end
    else begin

      // Consume credit when data is transmitted

      if (chiSubordinateNodeCb.txDatFlitV && txDatCredits > 0)
        txDatCredits--;

      // Receive data credit from HN

      if (chiSubordinateNodeCb.txDatLcrdV && txDatCredits < MAX_LCREDIT)

        txDatCredits++;

    end

  endtask : chiSubordinateNodeDataGetLcrd

  //--------------------------------------------------
  // 5. Return request flit to Driver Proxy
  //--------------------------------------------------

  task automatic chiSubordinateNodeReqGetFlit(
    output chiStruct chiStructHandle
  );

    // Retrieve at the falling edge to separate
    // FIFO reading from rising-edge capture.

    do begin

      @(negedge chiInterfaceHandle.clk);

    end while (
      chiInterfaceHandle.reset ||
      reqBufferCount == 0
    );

    chiStructHandle = '0;

    // Retrieve oldest request from FIFO

    chiStructHandle.rxReqFlit = reqBuffer[reqReadPtr];

    // Release the corresponding FIFO entry

    reqReadCount++;

  endtask : chiSubordinateNodeReqGetFlit

  //--------------------------------------------------
  // 6. Return data flit to Driver Proxy
  //--------------------------------------------------

  task automatic chiSubordinateNodeDataGetFlit(
    output chiStruct chiStructHandle
  );

    do begin

      @(negedge chiInterfaceHandle.clk);

    end while (
      chiInterfaceHandle.reset ||
      datBufferCount == 0
    );

    chiStructHandle = '0;

    // Retrieve oldest data flit from FIFO

    chiStructHandle.rxDataFlit = datBuffer[datReadPtr];

    // Release the corresponding FIFO entry

    datReadCount++;

  endtask : chiSubordinateNodeDataGetFlit

  //--------------------------------------------------
  // 7. Transmit response flit to HN
  //--------------------------------------------------

  task automatic chiSubordinateNodeRespDriveFlit(input chiStruct chiStructHandle, output bit transmissionSuccess);
    transmissionSuccess = 0;
    do begin
      @(negedge chiInterfaceHandle.clk);
      if (chiInterfaceHandle.reset) return;
    end while (!txLinkActiveReq || !chiInterfaceHandle.TXLINKACTIVEACK || txRspCredits == 0);
    @(chiSubordinateNodeCb);
    if (chiSubordinateNodeCb.reset || !txLinkActiveReq || !chiSubordinateNodeCb.txLinkActiveAck) return;
    chiSubordinateNodeCb.txRspFlitPend <= 1'b1;
    @(chiSubordinateNodeCb);
    if (!chiSubordinateNodeCb.reset && txLinkActiveReq && chiSubordinateNodeCb.txLinkActiveAck) begin
      chiSubordinateNodeCb.txRspFlit <= chiStructHandle.TXRSPFLIT;
      chiSubordinateNodeCb.txRspFlitV <= 1'b1;
      @(chiSubordinateNodeCb);
      transmissionSuccess = !chiSubordinateNodeCb.reset && chiSubordinateNodeCb.txLinkActiveAck && chiSubordinateNodeCb.txRspFlitV;
    end
    chiSubordinateNodeCb.txRspFlitV <= 1'b0;
    chiSubordinateNodeCb.txRspFlitPend <= 1'b0;
    chiSubordinateNodeCb.txRspFlit <= '0;
  endtask : chiSubordinateNodeRespDriveFlit

  //--------------------------------------------------
  // 8. Transmit data flit to HN
  //--------------------------------------------------

  task automatic chiSubordinateNodeDataDriveFlit(input chiStruct chiStructHandle, output bit transmissionSuccess);
    transmissionSuccess = 0;
    do begin
      @(negedge chiInterfaceHandle.clk);
      if (chiInterfaceHandle.reset) return;
    end while (!txLinkActiveReq || !chiInterfaceHandle.TXLINKACTIVEACK || txDatCredits == 0);
    @(chiSubordinateNodeCb);
    if (chiSubordinateNodeCb.reset || !txLinkActiveReq || !chiSubordinateNodeCb.txLinkActiveAck) return;
    chiSubordinateNodeCb.txDatFlitPend <= 1'b1;
    @(chiSubordinateNodeCb);
    if (!chiSubordinateNodeCb.reset && txLinkActiveReq && chiSubordinateNodeCb.txLinkActiveAck) begin
      chiSubordinateNodeCb.txDatFlit <= chiStructHandle.TXDATAFLIT;
      chiSubordinateNodeCb.txDatFlitV <= 1'b1;
      @(chiSubordinateNodeCb);
      transmissionSuccess = !chiSubordinateNodeCb.reset && chiSubordinateNodeCb.txLinkActiveAck && chiSubordinateNodeCb.txDatFlitV;
    end
    chiSubordinateNodeCb.txDatFlitV <= 1'b0;
    chiSubordinateNodeCb.txDatFlitPend <= 1'b0;
    chiSubordinateNodeCb.txDatFlit <= '0;
  endtask : chiSubordinateNodeDataDriveFlit

  //--------------------------------------------------
  // Automatic BFM manager
  //--------------------------------------------------

  initial begin : bfmManager

    // Initialize link control signals

    chiSubordinateNodeCb.rxLinkActiveAck <= 1'b0;
    chiSubordinateNodeCb.txLinkActiveReq <= 1'b0;

    // Initialize receive credit signals

    chiSubordinateNodeCb.rxReqLcrdV <= '0;
    chiSubordinateNodeCb.rxReqLcrdShV <= 1'b0;
    chiSubordinateNodeCb.rxDatLcrdV <= 1'b0;

    // Initialize TXRSP signals

    chiSubordinateNodeCb.txRspFlitV <= 1'b0;
    chiSubordinateNodeCb.txRspFlitPend <= 1'b0;
    chiSubordinateNodeCb.txRspFlit <= '0;

    // Initialize TXDAT signals

    chiSubordinateNodeCb.txDatFlitV <= 1'b0;
    chiSubordinateNodeCb.txDatFlitPend <= 1'b0;
    chiSubordinateNodeCb.txDatFlit <= '0;

    fork

      forever
        linkManagement();

      forever
        chiSubordinateNodeReqDriveLcrd();

      forever
        chiSubordinateNodeDataDriveLcrd();

      forever
        chiSubordinateNodeRespGetLcrd();

      forever
        chiSubordinateNodeDataGetLcrd();

    join

  end : bfmManager

endinterface : chiSubordinateNodeDriverBfm

`endif

