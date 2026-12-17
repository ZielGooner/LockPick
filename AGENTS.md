# LockPick — FPGA 텀프로젝트 인계 문서

논리회로설계및실험 3분반 12조 텀프로젝트. 서보모터를 자물쇠 다이얼로 쓰는 해제 게임을
Verilog 로 구현해 HBE-Combo II-DLD 보드(Xilinx Spartan-7 **xc7s75fgga484-1**)에 올린다.
개발 도구는 **Vivado 2020.1** (`C:\Xilinx\Vivado\2020.1\bin`).

## 현재 상태 (2026-12-07 기준)

- 구현 5단계 모두 완료. 제안서의 모듈 15개 + 최상위 `lockpick_top` 통합.
- 12-07 추가 (모두 시뮬레이션·빌드 통과, **보드 확인 전**) :
  - **스텝모터** (`step_ctrl`, 해제마다 회전). 한 바퀴 스텝 수 `STEPS_PER_REV`=200·속도 `STEP_MS`=5 는 추정값,
    방향 오른쪽/왼쪽도 보드에서 확인 필요.
  - **랭킹 시스템** : 이름 입력(`name_entry`), 보너스 룰렛 Full Color LED(`bonus_roll`), Top 5(`rank_mem`),
    제한 시간 4분, `#` = 랭킹 화면, **`0` = 리셋** (KEY11 = L1, 보드에서 0 키인지 확인 필요). Full Color LED 극성(1 = 켜짐 가정)·노랑(R+G) 색감은 보드 확인 필요.
- 테스트벤치 12개 모두 통과 (`scripts\run_sim.ps1`).
- 비트스트림 빌드 : 오류·critical warning 0, DRC 위반 0, WNS 약 986ns, LUT 1337 (2.8%).
- **보드에서 전체 게임 동작 확인됨** (스텝모터 추가 전, 사용자 확인).
- 일정 : 15주차(12-14) 통합·보드 확인, **16주차(12-21) 최종 발표·데모**. 최종 보고서 남음.

### 남은 일 / 주의

1. 최종 보고서에 아래 "제안서와 달라진 점" 반영 (특히 정답음 동작).
2. Final.xpr 에 설계 16개·테스트벤치 9개·lcd_model·xdc 등록됨 (12-07, top = `lockpick_top` / sim top = `tb_lockpick_top`).
   **12-07 추가 파일 미등록** : `step_ctrl, name_entry, bonus_roll, rank_mem` 과 `tb_step_ctrl, tb_bonus_roll, tb_rank_mem`
   (아래 스크립트로 등록).
   새 파일을 추가하면 GUI Tcl Console 에서 `source C:/Users/0727c/Desktop/something/Final/scripts/add_to_project.tcl`.
3. 보드 프로그램이 `End of startup status: LOW` / `No devices detected` 로 실패하면 JTAG 케이블 연결 불량.
   케이블 재연결 후 GUI 에서 Open Target 으로 장치가 잡히는지 확인하고 다시 `program.tcl` (12-07 경험).
4. Vivado GUI 가 보통 Final.xpr 를 열어 둔 상태다. **`.xpr` 를 직접 편집하지 말 것.**
   검증·빌드는 아래 스크립트(프로젝트와 분리된 `build\` 폴더)로 한다.
   GUI 가 프로젝트를 열고 있을 때 batch 로 프로젝트를 열어 고치면 GUI 가 덮어쓰므로, 프로젝트 변경은 GUI Tcl Console 로.

## 폴더 구조

```
Final/
├─ AGENTS.md                      이 문서
├─ Final.xpr                      Vivado 프로젝트 (GUI 용, 직접 편집 금지)
├─ lockpick.bit                   최신 비트스트림 (보드에 올라가 있는 것)
├─ Final.srcs/
│  ├─ sources_1/new/*.v           설계 20개 파일 (모듈 19 + top)
│  ├─ constrs_1/new/lockpick.xdc  핀 배치 (장치 7종 전부)
│  └─ sim_1/new/*.v               테스트벤치 12개 + lcd_model.v
├─ scripts/
│  ├─ run_sim.ps1                 테스트벤치 실행 (xvlog/xelab/xsim)
│  ├─ build.tcl                   합성~비트스트림 (non-project)
│  ├─ program.tcl                 JTAG 으로 보드에 올리기
│  └─ add_to_project.tcl          GUI 프로젝트에 파일 등록
└─ build/                         스크립트 출력 (지워도 됨)
```

## 명령 (Final 폴더에서, PowerShell)

```powershell
# 테스트벤치 12개 전부 (약 2분)
powershell -ExecutionPolicy Bypass -File scripts\run_sim.ps1
# 일부만 : PowerShell 안에서 쉼표로 (-File 로는 첫 번째 이름만 전달됨)
& .\scripts\run_sim.ps1 tb_lcd_ctrl,tb_lockpick_top

# 비트스트림 빌드 (약 2분) -> Final\lockpick.bit, 보고서는 build\impl\*.rpt
C:\Xilinx\Vivado\2020.1\bin\vivado.bat -mode batch -nojournal -nolog -source scripts\build.tcl

# 보드에 올리기 (성공 시 "DONE_PIN: 1", "PROGRAM_OK")
C:\Xilinx\Vivado\2020.1\bin\vivado.bat -mode batch -nojournal -nolog -source scripts\program.tcl
```

빌드 후 확인 : 콘솔 출력에 `ERROR` / `CRITICAL WARNING` 이 없고 `BUILD_OK` 가 나왔는지,
`build\impl\drc.rpt` 의 `Violations found: 0`, `build\impl\timing.rpt` 의 WNS 가 양수인지.

## 작업 방식 (사용자 선호)

- 논리는 **테스트벤치로 직접 검증**하고, 사용자에게는 보드에서만 알 수 있는 물리적 사실만 확인 요청.
- 변경할 때마다 : 관련 테스트벤치 수정/추가 → 전체 시뮬레이션 통과 → 빌드 → (요청 시) 보드 프로그램.
- "program device 해줘" = `scripts\program.tcl` 실행.
- 답변·주석은 한국어.

## 보드 (HBE-Combo II-DLD) — 보드에서 확인 완료

- 보드 설정 : **클럭 선택기 1MHz**, 키패드 **KEYPAD SWITCH(개별 버튼) 모드**, **PIEZO ENABLE ON**
- 키는 누르면 1, DIP 는 ON 이면 1. 7-seg 세그먼트는 1 = 켜짐, 자리 선택(S0~S7)은 0 = 선택.
- 확인된 사실 : `*` = KEY10 (L7), 7-seg **S0 가 맨 왼쪽**, 서보 펄스 700~2300µs 문제없음, LCD 초기화·타이밍 정상.
- 핀 출처 : `C:\Users\0727c\Desktop\교재 pdf\논리회로설계및실험\Xilinx S7 Pin Map.xlsx`

| 신호 | 핀 |
|---|---|
| clk (FPGA_CLK1) | B6 (`create_clock -period 1000`, CLOCK_DEDICATED_ROUTE 불필요) |
| key_1 / key_2 / key_star / key_zero / key_sharp | K4 (KEY01) / N8 (KEY02) / L7 (KEY10) / L1 (KEY11) / K6 (KEY12) |
| dip[0..7] (DIP_SW1..8) | Y1 W3 U2 T1 W4 W1 V4 U4 |
| led[0..7] (LED_D1..8) | L4 M4 M2 N7 M7 M3 M1 N5 |
| seg_data[0..7] = a,b,c,d,e,f,g,dp | F1 F5 E2 E4 J1 J3 J7 H2 |
| seg_com[0..7] = S0..S7 | H4 H6 G1 G3 L6 K1 K3 K5 |
| lcd_d[0..7] / lcd_e / lcd_rs / lcd_rw | A4 B2 C3 D4 A2 C5 C1 D1 / A6 / G6 / D6 |
| piezo / servo | Y21 / AA22 |
| step[3:0] = {A, B, /A, /B} | Y20 Y22 AA20 AA21 (6주차 실습과 같은 순서) |
| fled_r / fled_g / fled_b [0..3] (Full Color LED 1~4) | R : T2 U1 P2 R3 / G : U5 V1 R7 T6 / B : U3 W2 R5 T3 |

## 게임 규칙 (구현된 동작)

| 상태 | LCD 1줄 / 2줄 | 동작 |
|---|---|---|
| S0 대기 | `LOCKPICK GAME` / `* START  # RANK` | `*` → S6 |
| S6 이름 | `ENTER NAME` / ` >A  _  _   *:OK` | 영문 3글자 : 2 다음 글자, 1 이전 글자 (A↔Z 순환), `*` 확정. 3번째 확정 순간의 자유 카운터 값을 LFSR 시드로 → S1 |
| S1 난수 | `LOCKPICK GAME` / `rand setting...` | 0~180 정수 8개 생성, 3초 |
| S2 시작 | `Game Start!` / (빈 줄) | 3초 |
| S3 진행 | `MM:SS` + 오른쪽 끝 하트 / 시간 바 | 아래 참고 |
| S4 보너스 | `MM:SS     BONUS!` / `MONEY      $300` | 8칸 해제 후 남은 시간 동안. 아래 참고. 0:00 → 랭킹 저장 → S8 |
| S8 결과 | `ZCB        $300` / `RANK 1` 또는 `NO RANK` | `*` → S0 (LED·7-seg 초기화) |
| S5 실패 | `BLOWED UP!!!` / `BROKEN` 또는 `TIME OVER` | `*` → S0. 랭킹에 안 들어감 |
| S7 랭킹 | `1.ZCB      $300` / `2.KIM     -$100` | `#` 로 들어옴. Top 5 를 1초마다 한 칸씩 아래로 순환 (빈 칸 `4.---`). `*` → S0 |

상태 번호 : `4'd0`~`4'd8` (S0 대기, 1 난수, 2 시작, 3 진행, 4 보너스, 5 실패, 6 이름, 7 랭킹, 8 결과).

S3 진행 :
- 시작 시 하트 3, **04:00**, 서보 90도, 해제 기록 0, 점수 0.
- 키패드 1 / 2 : 서보 −1 / +1도 (0~180 제한), 0.3초 이상 누르면 0.05초마다 반복. S3 에서만 동작.
- DIP i 하나만 ON → i번 칸 선택. DIP 0개 `SELECT DIP 1-8`, 2개 이상 `MULTI DIP ERROR`,
  이미 해제한 칸 `ALREADY OPEN` 을 2줄에 표시하고 `*` 무시 (하트 유지).
- `*` : 각도 == 목표면 해제 (LED i 점등, 7-seg i번째 자리에 목표 각도 일의 자리, 서보 90도).
  다르면 하트 −1, 경고음.
- **정답음 : 정답 각도에 도달하면 0.5초 뒤 반드시 울림** (그 사이 벗어나도 울림, 대기 중 재도달은 1번으로 침).
- 8칸 해제 → S4 보너스, 하트 0 → S5 BROKEN, 0:00 → S5 TIME OVER. 타이머는 S3·S4 에서 계속 감소.
- 시간 바 : 16칸 × 5열 = 80단계, 3초마다 1열 감소 (80 × 3초 = 4분).
- **스텝모터** : 칸을 해제할 때마다 그 칸 7-seg 숫자 d 에 대해 36도 × (d+1) (0 → 36도, 9 → 360도) 회전.
  게임마다 1번째 해제 오른쪽, 2번째 왼쪽, … 번갈아. 지금 위치에서 상대 회전, 게임 끝·리셋에도 되돌리지 않음.
  회전 중 또 해제하면 순서대로 이어서 돈다. `#` 리셋은 회전 중지.
- **보너스 (S4)** : Full Color LED 4개가 0.1초마다 빨강·노랑(R+G)·초록 중 무작위 (같은 색).
  `*` → 그 순간 색으로 초록 +100달러 (정답음), 노랑 0, 빨강 −100달러 (경고음). 결과 색을 0.5초 멈춰 보여 주고
  (그동안 `*` 무시) 다시 돈다. 점수 범위 −99900 ~ +99900달러. 보너스가 아니면 LED 꺼짐.
- **랭킹** : 4분이 다 되면 (이름, 점수) 를 Top 5 에 정렬 삽입. 같은 점수는 먼저 세운 기록이 위. 실패한 판은 안 넣음.
  전원을 끄거나 프로그램을 다시 올리면 지워짐 (`#` 로는 안 지워짐).
- `0` (KEY11) : 언제든 **리셋** → S0 대기 화면 (게임 모듈 리셋, 랭킹·LCD 는 유지).
- `#` (KEY12) : 언제든 **게임 중단 + 랭킹 화면** (게임 모듈 리셋, 랭킹·LCD 는 유지). `0`·`#` 동시면 `0` 우선.
- 전원 투입 시 자동 리셋 → S0 (랭킹도 지움).

## 모듈 (Final.srcs/sources_1/new)

모든 순차 모듈은 **clk 하나(1MHz)** 로 동작하고 `tick_1ms` 를 enable 로 쓴다 (분주 클럭 없음).
모든 리셋은 동기식 `rst` (active high).

| 모듈 | 역할 |
|---|---|
| `lockpick_top` | 최상위. `rst_por`(전원 투입만 : `rank_mem`, `lcd_ctrl`) / `rst`(전원 투입, `0`, `#` : 나머지, `#` 만이면 `to_rank`), 19개 모듈 연결. Full Color LED 색 변환. parameter `CLK_HZ`, `TICK_CYC`(시뮬레이션 축소용), `SERVO_MIN_US/MAX_US`, `STEPS_PER_REV`, `STEP_MS` |
| `clk_div` | 1ms 틱 |
| `key_in` (x3) | 2단 동기화, 10ms 디바운스, `key_press`(누름 펄스), `key_rep`(누름 + 300ms 후 50ms 반복) |
| `dip_sel` | DIP 8비트 디바운스, `none/one/multi` (`d & (d-1) == 0` 로 1개 판별), `sel_idx` |
| `lfsr_rand` | 16비트 LFSR x¹⁶+x¹⁴+x¹³+x¹¹+1 (`fb = q[15]^q[13]^q[12]^q[10]`), 시드 0→1. **값 하나마다 8번 시프트**, 하위 8비트 181 이상은 버림. `wr_en/wr_idx/wr_data`, `gen_done` |
| `rand_mem` | 8칸 × 8비트. 저장 시 일의 자리(mod 10, 비교·뺄셈)도 저장 → `ones[31:0]` |
| `game_fsm` | S0~S8 (`4'd0`~`4'd8`), `solved[7:0]`, `enter_name/start_game/enter_play/unlock/wrong/save_rank` 펄스, `naming/playing/bonus/timer_run`, `match_en`, `dip_msg`(0 바, 1 DIP 0개, 2 다중, 3 이미 해제), S1·S2 3초, `rank_idx`(S7 에서 1초마다 0→4 순환). `rst` 때 `rst_to_rank`=1 이면 S7 |
| `game_timer` | BCD(분, 초 십, 초 일) 카운트다운 4:00→0:00, `bar_level` 80→0 (3000ms마다), `time_zero` |
| `heart_cnt` | 3 → 오답마다 −1, `zero` |
| `angle_ctrl` | 0~180 ±1, `load90` |
| `servo_pwm` | 20ms 주기, 펄스 = `MIN_US + (angle*STEP_Q8)>>8` (기본 700~2300µs), 주기 시작에서만 폭 갱신 |
| `match_dwell` | 도달(match 상승 또는 선택 칸 변경) → 500ms 뒤 `ok_pulse` (이름은 제안서 그대로 둠) |
| `piezo_tone` | 정답음 1047Hz 0.1초, 경고음 262Hz 0.3초, 경고음 우선 |
| `lcd_ctrl` | (화면 : 위 상태 표. 점수는 7칸 오른쪽 정렬 `     $0`, `  -$100`, `-$99900`) 50ms 대기 → 0x38×3, 0x08, 0x01, 0x06, 0x0C → CGRAM 6글자(0 하트, 1~5 = 1~5열 블록) → 0x80+16글자, 0xC0+16글자 무한 반복(약 3.4ms/화면). 글자는 입력에서 조합회로로 생성. E high 2µs, 바이트 간 100µs, 0x38·0x01 뒤 5ms. RW=0 고정 |
| `seg7_scan` | 1ms마다 S0→S7 스캔, `digits[4k+3:4k]`, `en[k]`, 4'hA = '-' |
| `led_out` | `led = solved` |
| `name_entry` | 3글자 × 5비트 (0 = A … 25 = Z), `pos` 0~2 (3 = 끝), `inc/dec/ok`, 3번째 확정에 `done` |
| `bonus_roll` | 매 클럭 도는 16비트 LFSR 하위 8비트로 색 (0~84 빨강, 85~169 노랑, 170~255 초록), 0.1초마다 갱신. `stop` → 점수 ±1 (100달러 단위, ±999 제한), 0.5초 유지. 점수 2진 `score_n`(랭킹 비교) + 부호·BCD `score_bcd`(표시) 를 함께 센다 |
| `rank_mem` | 5칸 (이름, `score_n`, `score_bcd`). `save` 때 넣을 자리 p = 점수가 새 점수 이상인 칸 수, p~3 을 아래로 밀고 p 에 저장 (p=5 면 저장 안 함). `new_rank` = p. rst = 전원 투입만 |
| `step_ctrl` | 해제(`unlock`) 펄스 + 그 칸 일의 자리 → 스텝 수 round((d+1)·`STEPS_PER_REV`/10) 를 8칸 대기열에 넣고 `STEP_MS` 마다 1상 여자 1스텝. 오른쪽 = `0001→0010→0100→1000`. 마지막 스텝 뒤 `STEP_MS` 유지 후 코일 끔. 상(phase)은 rst 로 초기화 안 함 |

## 테스트벤치 (Final.srcs/sim_1/new)

| 파일 | 확인 내용 |
|---|---|
| `tb_servo_pwm` | 0/45/90/180도 펄스 폭, 20ms 주기 |
| `tb_dip_sel` | DIP 256가지 전부, 5ms 흔들림 무시 |
| `tb_seg7_scan` | 자리 순서, 숫자 패턴, 꺼진 자리 |
| `tb_game_timer` | 999/1000ms 경계, 바 감소 (3초), 240초 0:00, 정지·재시작 (tick = 매 클럭) |
| `tb_lcd_ctrl` | `lcd_model` 로 화면 재현. 전원 대기, 초기화, CGRAM, 상태별 화면 32가지(손으로 적은 기대값 : 이름 입력, 보너스 점수 자릿수·음수, 결과 순위·NO RANK, 랭킹 빈 칸·5→1 순환 포함), 타이밍 |
| `tb_lfsr_rand` | 최대 주기 65535, 참조 모델 일치, 시드 0, 1600개 분포 |
| `tb_match_dwell` | 500ms 지연, 벗어나도 울림, 지나가기 3번 → 1번, 선택 변경, en=0 |
| `tb_piezo_tone` | 실제 시간 기준 주파수·길이, 경고음 우선 |
| `tb_step_ctrl` | 스텝 수(36°×(d+1)), 방향 번갈아, 새 게임 = 오른쪽부터, 연달아 해제 시 순서대로, 리셋 시 정지, 항상 한 상만·이웃 상으로만, 스텝 간격, 2048스텝 모터 반올림 |
| `tb_bonus_roll` | 꺼짐/켜짐, 0.1초 경계에서만 색 변화, 300번 분포(각 25~42%), `*` 점수·펄스·0.5초 유지·유지 중 무시, 무작위 400번 참조 모델(2진·BCD), 0 넘어 음수, ±999 제한(색 force), clear |
| `tb_rank_mem` | 차례 삽입, 같은 점수 순서, 음수, 꽉 찼을 때 밖/동점, 새 1등이 5등 밀어냄, 무작위 300개 참조 모델, rst |
| `tb_lockpick_top` | 게임 3판 전체 (성공+보너스+결과 / 하트 소진 / 시간 초과) + 이름 입력(`ZCB`, A→Z 순환), 보너스 `*` 8번 점수·LED 색, 4:00 에 결과·랭킹 저장, 실패 판 미저장, `#` → 랭킹 화면 (기록 유지, 1초 순환, 5→1), 진행 중 `#`, `0` 리셋 (랭킹·진행 중, 기록 유지, `0`+`#` 동시 → `0`), LCD 화면·타이밍, 7-seg, 소리 요청, 스텝모터 최종 위치. `TICK_CYC=10` 으로 게임 시간을 100배 축소 (LCD·서보·피에조 주파수는 실제 시간) |
| `lcd_model` | HD44780 쓰기 모델 : DDRAM/CGRAM, `line1/line2`, `frames`(0x80 횟수), 타이밍 오류 카운트 |

### 테스트벤치 작성 시 겪은 함정 (xsim 2020.1)

- `integer v; ... v[k]` 비트 선택이 0 으로 읽힘 → `reg [7:0]` 변수에서 비트를 뽑을 것.
- task 의 `inout` 인자는 task 가 끝날 때만 반영됨 → 키 누르기는 번호로 선택해 전역 reg 를 직접 바꿈 (`press(K1)`).
- 같은 `posedge` 에서 상태 변화를 기록하는 블록과 확인하는 코드가 경쟁 → 기록은 `always @(state)` 로.
- `check()` 는 `cond !== 1'b1` 로 판정해 x 도 실패 처리.
- LCD 모델은 E 의 X→0 을 쓰기로 보면 안 됨 (실제 0→1→0 펄스만 처리).
- `wait_frames` 등에서 task 인자를 `wait()` 조건에 직접 쓰면 경고 → 지역 변수로 복사.
- `tb_lockpick_top` 은 게임 시간만 100배 축소, LCD 는 실제 시간 → `check_screen` 한 번이 게임 시간 약 0.7초. 게임 시간 간격은 내부 신호가 바뀌는 시각으로 잴 것.

## 제안서와 달라진 점 (최종 보고서 반영)

1. **정답음** : 제안서 "정답 각도 0.5초 유지 시 0.1초" → 구현 "정답 각도 **도달 0.5초 후** 0.1초 (벗어나도 울림)". 사용자 요청으로 변경.
2. **리셋 키 추가** : `#` (KEY12) 와 전원 투입 자동 리셋 (제안서에 리셋 입력 없음).
3. **서보 펄스 폭** : 제안서 0.5~2.5ms → 9주차 실습 값 0.7~2.3ms 사용 (보드 확인).
4. **LFSR** : 값 하나마다 8번 시프트 (1번씩이면 이웃 값이 7비트 겹쳐 비슷해짐). 최대 주기·분포 검증.
5. **LCD** : FSM 과 handshake 없이 32글자를 계속 다시 쓰는 구조.
6. **일의 자리** : 난수 저장 시점에 mod 10 을 계산해 함께 저장.
7. 키 디바운스 10ms, 1·2 동시 누름 무시, S3 밖에서는 1·2 무시.
8. **스텝모터 추가** (12-07, 제안서에 없음) : 해제마다 36°×(일의 자리+1), 오른쪽/왼쪽 번갈아.
9. **랭킹 시스템 추가** (12-07) : 이름 3글자 입력, 8칸 해제 후 남은 시간 동안 Full Color LED 룰렛 보너스
   (초록 +100 / 노랑 0 / 빨강 −100달러), 점수 Top 5 랭킹 화면 (`#`).
10. **제한 시간 3분 → 4분** (시간 바 3초마다 1열). 리셋 키 `#` → `0` (KEY11), `#` 는 "게임 중단 + 랭킹 화면".
11. 성공 화면 `UNLOCK SUCCESS!` 는 보너스·결과 화면으로 바뀜. 대기 화면 2줄 `* START  # RANK`.

## 참고 자료 (로컬)

- 제안서 : `C:\Users\0727c\Downloads\12조-LockPick-텀프로젝트-제안서.pdf`
- 발표자료 : `C:\Users\0727c\Downloads\12조-LockPick-발표자료.pdf`
- 핀맵 : `C:\Users\0727c\Desktop\교재 pdf\논리회로설계및실험\Xilinx S7 Pin Map.xlsx`
- 실습 자료·코드 : `C:\Users\0727c\Desktop\교재 pdf\논리회로설계및실험\*.pdf`, `C:\Users\0727c\Desktop\something\week*_project_3\`
  (PDF 는 `pdftotext -layout -enc UTF-8` 로 텍스트 추출 가능)
- 역할 : 조준환 — key_in, dip_sel, lfsr_rand·rand_mem, game_fsm, angle_ctrl·servo_pwm, match_dwell·piezo_tone /
  김태훈 — lcd_ctrl, seg7_scan, led_out, game_timer·heart_cnt, 문서
