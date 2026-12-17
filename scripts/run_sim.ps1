# LockPick 테스트벤치 실행 (Vivado 2020.1 xsim, 프로젝트와 별도 폴더에서)
#
# 사용법 (Final 폴더에서):
#   powershell -ExecutionPolicy Bypass -File scripts\run_sim.ps1              # 12개 전부
#   powershell -ExecutionPolicy Bypass -File scripts\run_sim.ps1 tb_lcd_ctrl  # 일부만
#
# 결과 : build\sim\xsim_<tb>.out  (각 테스트벤치가 "TB_xxx: ALL PASS" 또는 "FAIL ..." 출력)

param([string[]]$Tbs)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Bin  = 'C:\Xilinx\Vivado\2020.1\bin'
$Work = Join-Path $Root 'build\sim'

if (-not $Tbs -or $Tbs.Count -eq 0) {
    $Tbs = @('tb_servo_pwm', 'tb_dip_sel', 'tb_seg7_scan', 'tb_game_timer', 'tb_lcd_ctrl',
             'tb_lfsr_rand', 'tb_match_dwell', 'tb_piezo_tone', 'tb_step_ctrl',
             'tb_bonus_roll', 'tb_rank_mem', 'tb_lockpick_top')
}

if (Test-Path $Work) { Remove-Item -Recurse -Force $Work }
New-Item -ItemType Directory -Force $Work | Out-Null
Push-Location $Work
try {
    $srcs = @(Get-ChildItem (Join-Path $Root 'Final.srcs\sources_1\new\*.v')) +
            @(Get-ChildItem (Join-Path $Root 'Final.srcs\sim_1\new\*.v')) | ForEach-Object { $_.FullName }

    & "$Bin\xvlog.bat" @srcs *> xvlog.out
    Select-String -Path xvlog.out -Pattern 'ERROR|WARNING' | ForEach-Object { $_.Line }

    $failed = 0
    foreach ($tb in $Tbs) {
        & "$Bin\xelab.bat" -debug off $tb -s $tb *> "xelab_$tb.out"
        Select-String -Path "xelab_$tb.out" -Pattern 'ERROR' | ForEach-Object { $_.Line }
        & "$Bin\xsim.bat" $tb -R *> "xsim_$tb.out"
        $res = Select-String -Path "xsim_$tb.out" -Pattern 'FAIL|ERROR|ALL PASS' | Select-Object -First 20
        $res | ForEach-Object { $_.Line }
        if (-not ($res | Where-Object { $_.Line -match 'ALL PASS' })) { $failed++ }
    }
    if ($failed -eq 0) { Write-Output "== ALL $($Tbs.Count) TESTBENCHES PASS ==" }
    else               { Write-Output "== $failed TESTBENCH(ES) FAILED ==" ; exit 1 }
}
finally { Pop-Location }
