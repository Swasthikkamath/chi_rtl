`ifndef CHIVIRTUALSEQUENCEPKG_INCLUDED
`define CHIVIRTUALSEQUENCEPKG_INCLUDED

package chiVirtualSequencePkg;
  `include "uvm_macros.svh"
  import uvm_pkg::*;
  import chiGlobalsPkg::*;
  import requestNodeSequencePkg::*;
  import subordinateNodeSequencePkg::*;
  import chiEnvPkg::*;
  import chiRequestNodePkg::*; // SIM-FIX: the sequence names uvm_sequencer#(chiRequestNodeTx); imports are not transitive

  `include "chiVirtualBaseSequence.sv"

endpackage

`endif 
