`ifndef CHIINTERFACE_INCLUDED
`define CHIINTERFACE_INCLUDED

interface chiInterface #(
    parameter int REQ_FLIT_WIDTH = 256,
    parameter int RSP_FLIT_WIDTH = 128,
    parameter int SNP_FLIT_WIDTH = 256,
    parameter int DAT_FLIT_WIDTH = 128,
    parameter int NUM_RP_REQ = 1,
    parameter int NUM_RP_SNP = 1
)(input clk,input reset);
  timeunit 1ns;
  timeprecision 1ps;
  bit[3:0]qos;
  // Resource plane index widths
    localparam int REQ_RP_WIDTH = (NUM_RP_REQ <= 1) ? 1 : $clog2(NUM_RP_REQ);
    localparam int SNP_RP_WIDTH = (NUM_RP_SNP <= 1) ? 1 : $clog2(NUM_RP_SNP);

    // DUT-CONNECT: the RTL fabric (rtl/link/chi_link_port.sv) uses this
    // interface as its port type. Everything below up to the next banner is
    // what the fabric needs beyond the DV signals: its clock/reset copies and
    // the Issue H interface parity bits (IHI 0050H B13.10), one CHK bit per
    // control wire and one per byte of each flit. With parity off
    // (CFG.parityEn = 0) they hold constant values and the BFMs never touch them.
    localparam int REQ_CHK_WIDTH = (REQ_FLIT_WIDTH + 7) / 8;
    localparam int RSP_CHK_WIDTH = (RSP_FLIT_WIDTH + 7) / 8;
    localparam int SNP_CHK_WIDTH = (SNP_FLIT_WIDTH + 7) / 8;
    localparam int DAT_CHK_WIDTH = (DAT_FLIT_WIDTH + 7) / 8;

    logic CLK;     // written by the fabric, a copy of its clock
    logic RESETn;  // written by the fabric, a copy of its reset (active low)

    // Link and system parity: all written by the fabric
    logic TXLINKACTIVEREQCHK, TXLINKACTIVEACKCHK;
    logic RXLINKACTIVEREQCHK, RXLINKACTIVEACKCHK;
    logic TXSACTIVECHK, RXSACTIVECHK;
    logic SYSCOREQCHK, SYSCOACKCHK;

    // TX channels (node -> fabric): flit parity read by the fabric, 0 here
    // because nothing in the DV generates it. The V/PEND/LCRDV CHK bits are
    // written by the fabric.
    logic [REQ_CHK_WIDTH-1:0] TXREQFLITCHK = '0;
    logic [RSP_CHK_WIDTH-1:0] TXRSPFLITCHK = '0;
    logic [DAT_CHK_WIDTH-1:0] TXDATFLITCHK = '0;
    logic [SNP_CHK_WIDTH-1:0] TXSNPFLITCHK = '0;
    logic TXREQFLITVCHK, TXREQFLITPENDCHK, TXREQLCRDVCHK;
    logic TXRSPFLITVCHK, TXRSPFLITPENDCHK, TXRSPLCRDVCHK;
    logic TXSNPFLITVCHK, TXSNPFLITPENDCHK, TXSNPLCRDVCHK;
    logic TXDATFLITVCHK, TXDATFLITPENDCHK, TXDATLCRDVCHK;

    // RX channels (fabric -> node): flit parity driven by the fabric
    logic [REQ_CHK_WIDTH-1:0] RXREQFLITCHK;
    logic [RSP_CHK_WIDTH-1:0] RXRSPFLITCHK;
    logic [SNP_CHK_WIDTH-1:0] RXSNPFLITCHK;
    logic [DAT_CHK_WIDTH-1:0] RXDATFLITCHK;
    logic RXREQFLITVCHK, RXREQFLITPENDCHK, RXREQLCRDVCHK;
    logic RXRSPFLITVCHK, RXRSPFLITPENDCHK, RXRSPLCRDVCHK;
    logic RXSNPFLITVCHK, RXSNPFLITPENDCHK, RXSNPLCRDVCHK;
    logic RXDATFLITVCHK, RXDATFLITPENDCHK, RXDATLCRDVCHK;
    // ---------------- end of the fabric additions ----------------

    // --------------------------------
    // Link activation signals
    // --------------------------------

    logic TXLINKACTIVEREQ = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic TXLINKACTIVEACK;

    logic RXLINKACTIVEREQ;
    logic RXLINKACTIVEACK = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)

    logic TXSACTIVE;
    logic RXSACTIVE;

    // System coherency signals
    logic SYSCOREQ = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic SYSCOACK;


    // --------------------------------
    // Transmitter side
    // --------------------------------

    // TX REQ
    logic                          TXREQFLITPEND = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic                          TXREQFLITV = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic [REQ_FLIT_WIDTH-1:0]     TXREQFLIT;
    logic [REQ_RP_WIDTH-1:0]       TXREQFLITRP;
    logic                          TXREQSHAREDCRD;
    logic [NUM_RP_REQ-1:0]         TXREQLCRDV;
    logic                          TXREQLCRDSHV;

    // TX RSP
    logic                          TXRSPFLITPEND = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic                          TXRSPFLITV = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic [RSP_FLIT_WIDTH-1:0]     TXRSPFLIT;
    logic                          TXRSPLCRDV;

    // TX SNP
    logic                          TXSNPFLITPEND;
    logic                          TXSNPFLITV;
    logic [SNP_FLIT_WIDTH-1:0]     TXSNPFLIT;
    logic [SNP_RP_WIDTH-1:0]       TXSNPFLITRP;
    logic                          TXSNPSHAREDCRD;
    logic [NUM_RP_SNP-1:0]         TXSNPLCRDV;
    logic                          TXSNPLCRDSHV;

    // TX DAT
    logic                          TXDATFLITPEND = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic                          TXDATFLITV = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic [DAT_FLIT_WIDTH-1:0]     TXDATFLIT;
    logic                          TXDATLCRDV;


    // --------------------------------
    // Receiver side
    // --------------------------------

    // RX REQ
    logic                          RXREQFLITPEND;
    logic                          RXREQFLITV;
    logic [REQ_FLIT_WIDTH-1:0]     RXREQFLIT;
    logic [REQ_RP_WIDTH-1:0]       RXREQFLITRP;
    logic                          RXREQSHAREDCRD;
    logic [NUM_RP_REQ-1:0]         RXREQLCRDV = '0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic                          RXREQLCRDSHV;

    // RX RSP
    logic                          RXRSPFLITPEND;
    logic                          RXRSPFLITV;
    logic [RSP_FLIT_WIDTH-1:0]     RXRSPFLIT;
    logic                          RXRSPLCRDV = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)

    // RX SNP
    logic                          RXSNPFLITPEND;
    logic                          RXSNPFLITV;
    logic [SNP_FLIT_WIDTH-1:0]     RXSNPFLIT;
    logic [SNP_RP_WIDTH-1:0]       RXSNPFLITRP;
    logic                          RXSNPSHAREDCRD;
    logic [NUM_RP_SNP-1:0]         RXSNPLCRDV = '0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)
    logic                          RXSNPLCRDSHV;

    // RX DAT
    logic                          RXDATFLITPEND;
    logic                          RXDATFLITV;
    logic [DAT_FLIT_WIDTH-1:0]     RXDATFLIT;
    logic                          RXDATLCRDV = 1'b0; // DUT-CONNECT: node output, 0 until a BFM drives it (no X into the fabric)

  // COMPILE-FIX: the RN driver BFM reaches every signal below through this
  // modport; listing only qos/clk/reset made each of those references illegal.
  modport chiRequestNodeDriverModport(input qos,input clk,input reset,
    output TXLINKACTIVEREQ, input TXLINKACTIVEACK,
    input RXLINKACTIVEREQ, output RXLINKACTIVEACK,
    output TXREQFLITPEND, output TXREQFLITV, output TXREQFLIT, output TXREQFLITRP,
    output TXREQSHAREDCRD, input TXREQLCRDV, input TXREQLCRDSHV,
    output TXRSPFLITPEND, output TXRSPFLITV, output TXRSPFLIT, input TXRSPLCRDV,
    output TXDATFLITPEND, output TXDATFLITV, output TXDATFLIT, input TXDATLCRDV,
    input RXSNPFLITPEND, input RXSNPFLITV, input RXSNPFLIT, input RXSNPFLITRP,
    input RXSNPSHAREDCRD, output RXSNPLCRDV, output RXSNPLCRDSHV,
    input RXRSPFLITPEND, input RXRSPFLITV, input RXRSPFLIT, output RXRSPLCRDV,
    input RXDATFLITPEND, input RXDATFLITV, input RXDATFLIT, output RXDATLCRDV);
  modport chiRequestNodeMonitorModport(output qos,input clk,input reset);
  modport chiSubordinateNodeDriverModport(input qos,input clk,input reset);
  modport chiSubordinateNodeMonitorModport(output qos,input clk,input reset);
endinterface 

`endif 
