`ifndef REQUESTNODESEQUENCEPKG
`define REQUESTNODESEQUENCEPKG

package requestNodeSequencePkg;
  `include "uvm_macros.svh"
  import uvm_pkg ::*;
  
  import chiGlobalsPkg::*; // SIM-FIX: the sequence uses read/write (transTypeEnum); package imports are not transitive
  import chiRequestNodePkg::*;

  `include "requestNodeBaseSequence.sv"



endpackage

`endif 
