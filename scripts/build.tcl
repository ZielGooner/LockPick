# LockPick 비트스트림 빌드 (non-project 모드, Final.xpr 를 건드리지 않음)
#
# 사용법 (Final 폴더에서):
#   C:\Xilinx\Vivado\2020.1\bin\vivado.bat -mode batch -nojournal -nolog -source scripts\build.tcl
#
# 결과 : build\impl\ (util.rpt, timing.rpt, drc.rpt), 비트스트림은 Final\lockpick.bit

set root [file normalize [file join [file dirname [info script]] ..]]
set out  [file join $root build impl]
file mkdir $out
cd $out

read_verilog [glob [file join $root Final.srcs sources_1 new *.v]]
read_xdc     [file join $root Final.srcs constrs_1 new lockpick.xdc]

synth_design -top lockpick_top -part xc7s75fgga484-1
opt_design
place_design
route_design

report_utilization    -file util.rpt
report_timing_summary -file timing.rpt
report_drc            -file drc.rpt
write_bitstream -force [file join $root lockpick.bit]
puts "BUILD_OK: [file join $root lockpick.bit]"
