# LockPick 보드 프로그램 (JTAG, Final\lockpick.bit -> xc7s75)
# Vivado GUI 가 열려 있어도 동작함 (같은 hw_server localhost:3121 에 붙음)
#
# 사용법 (Final 폴더에서):
#   C:\Xilinx\Vivado\2020.1\bin\vivado.bat -mode batch -nojournal -nolog -source scripts\program.tcl
#
# 성공하면 "DONE_PIN: 1" 과 "PROGRAM_OK" 출력

set root [file normalize [file join [file dirname [info script]] ..]]
set bit  [file join $root lockpick.bit]

open_hw_manager
if {[catch {connect_hw_server -url localhost:3121} err]} { puts "CONNECT_ERR: $err"; exit 1 }
puts "TARGETS: [get_hw_targets]"
if {[llength [get_hw_targets]] == 0} { puts "NO_TARGET (보드 전원·JTAG 케이블 확인)"; exit 1 }
if {[catch {open_hw_target [lindex [get_hw_targets] 0]} err]} { puts "OPEN_TARGET_ERR: $err"; exit 1 }
puts "DEVICES: [get_hw_devices]"
set dev [lindex [get_hw_devices xc7s75*] 0]
if {$dev eq ""} { puts "NO_XC7S75"; exit 1 }
current_hw_device $dev
set_property PROGRAM.FILE $bit $dev
set_property PROBES.FILE {} $dev
if {[catch {program_hw_devices $dev} err]} { puts "PROGRAM_ERR: $err"; exit 1 }
refresh_hw_device $dev
puts "DONE_PIN: [get_property REGISTER.IR.BIT5_DONE $dev]"
close_hw_target
disconnect_hw_server
close_hw_manager
puts "PROGRAM_OK"
