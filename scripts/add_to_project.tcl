# Vivado GUI 의 Tcl Console 에서 실행 : 모든 소스·제약·테스트벤치를 Final.xpr 에 등록
#   source C:/Users/0727c/Desktop/something/Final/scripts/add_to_project.tcl
# 이미 등록된 파일은 경고만 나오고 넘어간다.

set root [file normalize [file join [file dirname [info script]] ..]]

add_files -norecurse [glob [file join $root Final.srcs sources_1 new *.v]]
add_files -fileset constrs_1 -norecurse [file join $root Final.srcs constrs_1 new lockpick.xdc]
add_files -fileset sim_1 -norecurse [glob [file join $root Final.srcs sim_1 new *.v]]
set_property top lockpick_top [current_fileset]
set_property top tb_lockpick_top [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "ADD_OK"
