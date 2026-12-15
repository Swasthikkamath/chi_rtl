`ifndef CHIVIRTUALSEQUENCER_INCLUDED
`define CHIVIRTUALSEQUENCER_INCLUDED

  class chiVirtualSequencer extends uvm_sequencer;
    `uvm_component_utils(chiVirtualSequencer)

    extern function new(string name="chiVirtualSequencer",uvm_component parent=null);

    chiRequestNodeSequencer chiRequestNodeSequencerHandle[NUMOFREQUESTNODE];
    chiSubordinateNodeSequencer chiSubordinateNodeSequencerHandle[NUMOFSUBORDINATENODE];
  endclass

  function chiVirtualSequencer::new(string name="chiVirtualSequencer",uvm_component parent=null);
    super.new(name,parent);
  endfunction 


 `endif

