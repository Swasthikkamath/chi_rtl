wvCreateWindow
wvOpenFile -win $_nWave2 \
           {/fetools/work_area/frontend/Batch_10/Ayush/chi/chi_rtl/DV/sim/synopsysSim/nova.fsdb}
wvSetPosition -win $_nWave2 {("G1" 0)}
wvOpenFile -win $_nWave2 \
           {/fetools/work_area/frontend/Batch_10/Ayush/chi/chi_rtl/DV/sim/synopsysSim/novas.fsdb}
wvGetSignalOpen -win $_nWave2
wvGetSignalSetScope -win $_nWave2 "/_\$novas_unit__1"
wvGetSignalSetScope -win $_nWave2 \
           "/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle"
wvSetPosition -win $_nWave2 {("G1" 14)}
wvSetPosition -win $_nWave2 {("G1" 14)}
wvAddSignal -win $_nWave2 -clear
wvAddSignal -win $_nWave2 -group {"G1" \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/CLK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RESETn} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXDATFLITV} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXDATLCRDV} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXLINKACTIVEACK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXLINKACTIVEACKCHK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXLINKACTIVEREQ} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXLINKACTIVEREQCHK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITCHK\[17:0\]} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITPEND} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITPENDCHK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITRP\[0:0\]} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITV} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITVCHK} \
}
wvAddSignal -win $_nWave2 -group {"G2" \
}
wvSelectSignal -win $_nWave2 {( "G1" 1 2 3 4 5 6 7 8 9 10 11 12 13 14 )} 
wvSetPosition -win $_nWave2 {("G1" 14)}
wvSetPosition -win $_nWave2 {("G1" 14)}
wvSetPosition -win $_nWave2 {("G1" 14)}
wvAddSignal -win $_nWave2 -clear
wvAddSignal -win $_nWave2 -group {"G1" \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/CLK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RESETn} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXDATFLITV} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXDATLCRDV} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXLINKACTIVEACK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXLINKACTIVEACKCHK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXLINKACTIVEREQ} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXLINKACTIVEREQCHK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITCHK\[17:0\]} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITPEND} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITPENDCHK} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITRP\[0:0\]} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITV} \
{/hdlTop/sn\[0\]/snf/chiSubordinateNodeAgentBfmHandle/chiInterfaceHandle/RXREQFLITVCHK} \
}
wvAddSignal -win $_nWave2 -group {"G2" \
}
wvSelectSignal -win $_nWave2 {( "G1" 1 2 3 4 5 6 7 8 9 10 11 12 13 14 )} 
wvSetPosition -win $_nWave2 {("G1" 14)}
wvGetSignalClose -win $_nWave2
verdiDockWidgetMaximize -dock windowDock_nWave_2
wvSelectSignal -win $_nWave2 {( "G1" 7 )} 
wvSelectSignal -win $_nWave2 {( "G1" 7 )} 
wvSetCursor -win $_nWave2 742351.011459 -snap {("G1" 7)}
wvSetCursor -win $_nWave2 114919.055375 -snap {("G1" 5)}
wvSetCursor -win $_nWave2 114919.055375 -snap {("G1" 5)}
wvSetCursor -win $_nWave2 124130.781759 -snap {("G1" 4)}
wvSetCursor -win $_nWave2 134987.459283 -snap {("G1" 1)}
wvSetCursor -win $_nWave2 144857.166124 -snap {("G1" 1)}
wvSetCursor -win $_nWave2 154891.368078 -snap {("G1" 1)}
wvSetCursor -win $_nWave2 163938.599349 -snap {("G1" 1)}
wvSetCursor -win $_nWave2 174466.286645 -snap {("G1" 1)}
wvSetCursor -win $_nWave2 174466.286645 -snap {("G1" 1)}
wvSetCursor -win $_nWave2 184007.003257 -snap {("G1" 1)}
debExit
