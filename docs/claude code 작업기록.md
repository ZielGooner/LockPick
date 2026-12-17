# LockPick Claude Code 작업기록

- 기간 : 2026-11-30 (구현 1~5단계) ~ 2026-12-07 (t3code 인계 자료 작성)
- 대상 : `C:\Users\0727c\Desktop\something\Final` (HBE-Combo II-DLD, Spartan-7 xc7s75fgga484-1, Vivado 2020.1)
- 이 문서는 Claude Code 대화에서 오간 요청 → 분석·결정 → 구현 → 검증 결과를 순서대로 기록한 것이다.
  이후 12-07 t3code 작업(스텝모터, 랭킹 시스템, `0` 리셋)은 `docs/t3code 작업기록.md` 에 있고,
  현재 설계의 전체 명세는 `AGENTS.md` 를 기준으로 한다.
  이 문서의 수치(테스트벤치 9개, 3분, LUT 570 등)는 **당시 기준**이다.

---

## 0. 요약

| # | 날짜·시각 | 요청 | 결과 |
|---|---|---|---|
| 1 | 11-30 18:12 | 제안서·발표자료 읽고 구현 방법 분석 (xc7s75fgga484-1) | 핀 배치, 설계 방침, 모듈별 구현 요점, 제안서 보완점 6가지, 구현 순서 5단계 제시 |
| 2 | 11-30 18:14 | 핀맵 파일 위치 알려 줌 | 이미 읽은 핀맵과 같은 파일임을 확인 |
| 3 | 11-30 18:15 | 1단계부터 작성 | 키 입력·서보. 테스트벤치 2개 통과, 빌드 통과 |
| 4 | 11-30 18:22 | 2단계 진행 / "테스트벤치로 테스트하면 되는 거 아니야?" | 작업 방식 합의 (논리는 테스트벤치, 보드는 물리적 사실만). DIP·LED·7-seg. 테스트벤치 4개 통과 |
| 5 | 11-30 18:29 | 3단계 진행 | Text LCD·타이머. 테스트벤치 6개 통과 |
| 6 | 11-30 18:39 | 보드 결과 먼저 공유 | 보드 확인 체크리스트 7항목 제시 |
| 7 | 11-30 18:43 | program device 해줘 | JTAG 으로 3단계 비트스트림 업로드 (DONE=1) |
| 8 | 11-30 18:46 | "다 잘 돼, 4단계 진행" | 보드 확인 완료. 게임 로직 전체. 테스트벤치 9개 통과, 업로드 |
| 9 | 11-30 18:57 | 정답음을 "도달 0.5초 후 무조건" 으로 | `match_dwell` 재작성, 통과, 업로드 |
| 10 | 11-30 19:04 | "5단계 테스트도 다한듯" | 전체 게임 보드 확인 완료. 제안서와 달라진 점 정리 |
| 11 | 11-30 19:05 | 여기서 마무리 | 보드 사실·빌드 방법을 메모리에 기록 |
| 12 | 12-07 18:27 | t3code 로 옮길 내용 만들어줘 | `AGENTS.md`, `CLAUDE.md`, `scripts/` 4개 작성, 시뮬레이션·빌드 재확인 |
| 13 | 12-17 | 대화 내용 전체 문서화 (이름 : claude code 작업기록) | 이 문서 |

(시각은 한국 시간)

---

## 1. 제안서 분석 (11-30)

### 요청
> 제안서와 발표자료를 읽고 어떻게 구현할지 분석. Spartan-7 xc7s75fgga484-1.

읽은 자료 : 제안서, 발표자료, 핀맵(`Xilinx S7 Pin Map.xlsx`), 이전 실습 코드
(4주차 7-seg, 8주차 피에조, 9주차 서보, 11주차 FSM). `Final.xpr` 는 xc7s75fgga484-1 로 만들어져 있고 소스는 비어 있었다.

### 핀 배치 (핀맵 + 실습 기준)

| 신호 | 핀 | 비고 |
|---|---|---|
| clk | B6 (FPGA_CLK1) | 보드 클럭 선택기, 실습은 1MHz |
| 키 1 / 2 / * | K4 (KEY01) / N8 (KEY02) / L7 (KEY10) | `*` = KEY10 은 키패드가 1~9, *, 0, # 순서라는 가정 → 보드 확인 필요 |
| DIP1~8 | Y1 W3 U2 T1 W4 W1 V4 U4 | ON = 1 |
| LED1~8 | L4 M4 M2 N7 M7 M3 M1 N5 | |
| 7-seg a~dp | F1 F5 E2 E4 J1 J3 J7 H2 | 1 = 켜짐 |
| 7-seg 자리 S0~S7 | H4 H6 G1 G3 L6 K1 K3 K5 | 0 = 선택 |
| LCD D0~D7 / E / RS / RW | A4 B2 C3 D4 A2 C5 C1 D1 / A6 / G6 / D6 | RW 0 고정 |
| 피에조 / 서보 | Y21 / AA22 | |

보드 설정 : 키패드 **KEYPAD SWITCH(개별 버튼) 모드**, **PIEZO ENABLE ON** 필요.

### 설계 방침
- **클럭은 1MHz 하나.** `clk_div` 의 1ms 틱은 클럭이 아니라 enable 신호로 쓴다 (분주 클럭을 다른 모듈 clk 에 물리지 않음).
- 모듈마다 `CLK_HZ` 같은 parameter 를 두어 시뮬레이션에서 게임 시간을 줄일 수 있게 한다.
- 제안서 모듈 15개 + 최상위 `lockpick_top`.

### 모듈별 구현 요점 (당시 계획)

| 모듈 | 요점 |
|---|---|
| clk_div | 1ms 틱 |
| key_in | 2단 동기화 → 디바운스 10ms → 누름 펄스, 1·2 는 0.3초 후 50ms 반복 |
| dip_sel | 디바운스, 0개/1개/2개 이상 판별, 칸 번호 |
| lfsr_rand | x¹⁶+x¹⁴+x¹³+x¹¹+1, **값 하나마다 8번 이상 시프트** |
| rand_mem | 8칸 × 8비트, 일의 자리도 같이 저장 → 7-seg 용 mod 10 불필요 |
| game_fsm | S0~S5, 해제 기록 `solved`, 3초 표시 |
| game_timer | BCD 로 직접 세서 MM:SS 변환 없음, 시간 바는 별도 카운터 (2250ms 마다 80→0) |
| heart_cnt / angle_ctrl | 3→0 / 0~180 ±1, 90도 복귀 |
| servo_pwm | 20ms 주기, `MIN_US + (angle × STEP) >> 8` |
| match_dwell | 목표 각도 500ms 유지 시 정답음 (당시 계획, 이후 9절에서 변경) |
| piezo_tone | 정답음·경고음, 경고음 우선 |
| lcd_ctrl | 초기화 + CGRAM 1번, 이후 32글자를 계속 다시 씀. 글자는 조합회로로 → FSM 과 handshake 없음 |
| seg7_scan / led_out | 1ms 스캔, 미해제 자리 끔 / `led = solved` |

### 제안서에서 보완·결정할 점
1. 서보 펄스 : 제안서 0.5~2.5ms vs 9주차 실습 0.7~2.3ms → parameter 로 두고 보드에서 맞춤.
2. 리셋 입력이 없음 → 전원 투입 자동 리셋 + `#` (KEY12, K6) 리셋 제안.
3. LFSR 을 1비트씩 시프트하면 이웃 값 하위 8비트가 7비트 겹침 → 값 사이 8번 이상 시프트.
4. 7-seg S0 가 맨 왼쪽인지 보드 확인 필요.
5. CGRAM 은 5개로도 충분 (꽉 찬 블록 = 내장 0xFF) 하지만 6개도 한도 안이라 그대로.
6. xdc : `create_clock -period 1000`, 모든 핀 `LVCMOS33`.

### 구현 순서 (위험이 큰 것부터)
1. 보드 기본 : top + xdc + clk_div + key_in + angle_ctrl + servo_pwm
2. 간단한 출력 : dip_sel + led_out + seg7_scan
3. LCD : lcd_ctrl + game_timer
4. 게임 로직 : lfsr_rand, rand_mem, game_fsm, heart_cnt, match_dwell, piezo_tone
5. 통합 : 보드에서 전체 동작

---

## 2. 1단계 — 키 입력과 서보 (11-30)

### 만든 파일
| 파일 | 내용 |
|---|---|
| `clk_div.v` | 1ms 틱 |
| `key_in.v` | 디바운스 10ms, 누름 펄스, 0.3초 후 0.05초 반복 |
| `angle_ctrl.v` | 0~180 ±1, 끝에서 멈춤, 90도 복귀, 1·2 동시 입력 무시 |
| `servo_pwm.v` | 20ms PWM, 700~2300µs (9주차 값) |
| `lockpick_top.v` | 최종 포트를 미리 모두 둔 top (안 쓰는 장치는 꺼 둠) |
| `lockpick.xdc` | 장치 7종 핀 전부 |
| `tb_servo_pwm.v`, `tb_lockpick_top.v` | 자체 판정 테스트벤치 |

### 검증
- 서보 : 0°=700µs, 45°=1100µs, 90°=1500µs, 180°=2300µs, 주기 20ms.
- top : 짧게 누름, 채터링, 길게 누름 (1초에 +17), 180°·0° 멈춤, `*` 90° 복귀, `#` 리셋, LED 비트 순서 — 11항목 통과.
- 빌드 : 오류·critical warning 0.

### 문제와 해결
- 처음 빌드에서 xdc 의 `CLOCK_DEDICATED_ROUTE FALSE [get_nets clk_IBUF]` 가 critical warning (해당 넷 없음).
  B6 가 클럭 전용 핀이라 필요 없어서 주석 처리.
- LED 비트 순서 확인에 90(`01011010`, 앞뒤 대칭)을 쓰면 비트 뒤집힘을 못 잡음 → 91 로 확인.
- task 의 `inout` 키 인자는 task 가 끝날 때만 반영됨 → `press(K1)` 처럼 번호로 전역 reg 를 직접 바꾸게 함.

### 프로젝트 등록
Vivado GUI 가 프로젝트를 열고 있어 `.xpr` 는 건드리지 않고, Tcl Console 에서 `add_files` 하도록 명령을 안내.
비트스트림은 `lockpick_stage1.bit` 로 별도 생성.

---

## 3. 2단계 — DIP·LED·7-seg (11-30)

### 작업 방식 합의
> 사용자 : "너가 테스트벤치로 테스트를 하면 되는거 아니야?"

- 답 : 회로 논리는 전부 테스트벤치로 검증한다. 시뮬레이션은 xdc 핀 번호가 맞다고 가정하므로
  보드에서만 알 수 있는 것만 확인 요청 : `*` 키가 L7 인지, S0 가 왼쪽인지, 서보 0~180° 기계 범위, LCD 실제 타이밍.
- 이후 모든 단계에서 이 방식 유지 (AGENTS.md "작업 방식" 에 기록).

### 만든 파일
| 파일 | 내용 |
|---|---|
| `dip_sel.v` | 8비트 디바운스, `none/one/multi`, `sel_idx` |
| `seg7_scan.v` | 1ms 마다 S0→S7, 0~9 와 '-', 자리별 켜기 |
| `led_out.v` | `led = solved` |
| `tb_dip_sel.v`, `tb_seg7_scan.v` | 단위 테스트 |
| `lockpick_top.v` / `tb_lockpick_top.v` | 2단계 데모 로직 / 다시 씀 |

2단계 데모 : DIP 하나만 올리고 `*` → 그 칸 해제 (LED, 7-seg 같은 번호 자리에 현재 각도 일의 자리, 서보 90°).

### 검증
- `tb_dip_sel` : 256가지 조합 전부, 5ms 흔들림 무시.
- `tb_seg7_scan` : 한 번에 한 자리만 선택, 순서, 패턴, 꺼진 자리.
- `tb_lockpick_top` : 29항목 통과. `tb_servo_pwm` 재통과.

### 문제와 해결
- `tb_dip_sel` 이 거의 전부 실패 → 회로가 아니라 xsim 2020.1 에서 `integer v; v[k]` 비트 선택이 0 으로 읽히는 문제.
  `dip_raw[k]` (reg) 에서 비트를 뽑도록 수정.

비트스트림 `lockpick_stage2.bit` (1단계 bit 삭제).

---

## 4. 3단계 — Text LCD 와 180초 타이머 (11-30)

### 만든 파일
| 파일 | 내용 |
|---|---|
| `lcd_ctrl.v` | 50ms 대기 → 0x38×3, 0x08, 0x01, 0x06, 0x0C → CGRAM 6글자 (하트 + 1~5열 블록) → 32글자를 약 3.4ms 마다 다시 씀 |
| `game_timer.v` | 3:00 부터 BCD 카운트다운, 시간 바 2250ms 마다 80→0 |
| `lcd_model.v` | 시뮬레이션용 HD44780 모델 (DDRAM/CGRAM, 화면 재현, 타이밍 검사) |
| `tb_lcd_ctrl.v`, `tb_game_timer.v` | 단위 테스트 |

3단계 데모 : 켜자마자 진행 화면 (03:00, 하트 3, 시간 바). 8칸 해제 → `UNLOCK SUCCESS!`, 0:00 → `BLOWED UP!!!` / `TIME OVER`.

### 검증
- LCD 화면 : 손으로 적은 기대 화면 17개 일치. 예 :
  ```
  [03:00        hhh] [5555555555555555]   하트 3, 바 80
  [02:15         hh] [5555555555553   ]   하트 2, 바 63
  [BLOWED UP!!!    ] [TIME OVER       ]
  ```
- LCD 타이밍 : 1,043번 쓰기 위반 0 (E high 시간, 데이터 유지, 명령 실행 시간, 0x01 뒤 대기).
- 타이머 : 999ms = 3:00, 1000ms = 2:59 경계, 180초에 0:00·바 0 에서 멈춤, 일시정지·재시작.
- 통합 : LCD 1줄 = 타이머 값, DIP 안내 3종, 성공·종료 화면, 재시작, `#` 리셋, 쓰기 19,616번 타이밍 위반 0.

### 문제와 해결
- LCD 모델이 시작 시 E 의 X→0 을 쓰기로 셈 → 실제 0→1→0 펄스만 처리 (`e_was_high`).
- 재시작 직후 화면 기대값을 잘못 적음 (DIP7 이 켜져 있어 바가 나와야 함) → 기대값 수정.

비트스트림 `lockpick_stage3.bit` (2단계 bit 삭제).

---

## 5. 보드 확인 (11-30)

### "보드 결과 먼저 공유" → 확인 체크리스트
| # | 할 일 | 정상이면 |
|---|---|---|
| 1 | 전원 / `#` | `03:00` + 하트 3, 2줄 `SELECT DIP 1-8` |
| 2 | 기다림 | 1초씩 감소, DIP 하나 올리면 바가 2.25초마다 1열 감소 |
| 3 | 1 / 2 짧게·길게 | 1도씩, 길게 누르면 계속 (0→180° 약 9초) |
| 4 | 0°·180° 끝까지 | 떨림·"지잉" 소리 없음 |
| 5 | DIP1 + `*` | LED1, 7-seg **맨 왼쪽**에 숫자, 서보 90° |
| 6 | DIP 0개/2개/이미 연 칸 + `*` | 무시, 2줄 안내 문구 |
| 7 | 8칸 해제 | `UNLOCK SUCCESS!`, `*` 로 재시작 |

### "program device 해줘"
- hw_server (localhost:3121) 에서 xc7s75 를 찾아 `lockpick_stage3.bit` 업로드, DONE 핀 = 1.
- 이후 "program device 해줘" = 이 방식으로 업로드하기로 함.

### 결과 : "다 잘 돼"
보드에서 확인된 사실 : `*` = KEY10 (L7), 7-seg **S0 가 맨 왼쪽**, 서보 700~2300µs 문제없음, LCD 초기화·타이밍 정상.
(메모리와 AGENTS.md 에 기록)

---

## 6. 4단계 — 게임 로직 (11-30)

### 만든 파일
| 모듈 | 내용 |
|---|---|
| `lfsr_rand.v` | `*` 누른 순간 자유 카운터 값을 시드로 (0 → 1). 8번 시프트마다 하위 8비트, 181 이상 버림, 8개 생성 |
| `rand_mem.v` | 8칸 × 8비트, 저장 시 일의 자리 (mod 10 을 비교·뺄셈으로) 도 저장 |
| `game_fsm.v` | S0 대기 ~ S5 실패, 해제 기록, 정답·오답 판정, LCD 안내 문구 선택 |
| `heart_cnt.v` | 하트 3, 오답마다 −1 |
| `match_dwell.v` | 정답 각도 0.5초 유지 시 정답음 (당시) |
| `piezo_tone.v` | 정답음 1047Hz 0.1초, 경고음 262Hz 0.3초, 경고음 우선 |
| `tb_lfsr_rand`, `tb_match_dwell`, `tb_piezo_tone` | 단위 테스트 |

`lockpick_top` 의 단계별 임시 데모 로직은 모두 빼고 이 모듈들로 연결.

### 검증
- LFSR : 다항식 최대 주기 65535 확인, 참조 모델 일치, 시드 0 → 1.
- 분포 : 1,600개를 0~180 10구간으로 → 구간마다 140~175개.
- 정답음 (당시 동작) : 499ms 안 울림, 500ms 1번, 계속 머물러도 1번, 300ms 후 이탈 시 안 울림, 칸 변경 시 새로 셈.
- 피에조 : 반주기 477µs (1048Hz), 1908µs (262Hz), 길이·우선순위.
- 통합 (게임 3판, 59항목 통과) :
  - 게임 1 : 대기 → `*` → `rand setting...` 정확히 3000ms → `Game Start!` 3000ms → 진행. DIP 0개·2개 무시, 오답 시 하트 2·경고음,
    0.5초 머물면 정답음, 해제 시 LED1·7-seg 첫 자리 '9' (목표 169)·서보 90°, 이미 연 칸 무시, 8칸 해제 후 `UNLOCK SUCCESS!` 와 7-seg 8자리.
  - 게임 2 : 목표 8개가 게임 1 과 모두 다름. 오답 3번 → `BLOWED UP!!!` / `BROKEN`.
  - 게임 3 : 진행 시작 후 정확히 180000ms 에 `TIME OVER`.
  - `#` 리셋 → 대기 화면, LCD 타이밍 위반 0.
- 빌드 : 오류·critical warning 0, DRC 0, WNS 990ns, LUT 570 (1.2%), 레지스터 506. `lockpick.bit` 업로드 (DONE=1).

### 문제와 해결 (모두 테스트벤치 쪽)
- `lfsr_rand` 의 마지막 값은 `wr_en` 과 `gen_done` 이 같은 클럭 → 테스트벤치에서 한 클럭 더 기다림.
- 피에조 주파수 측정이 마지막 잘린 반주기를 셈 → 마지막 구간 제외.
- 상태 진입 시각 기록이 같은 `posedge` 에서 확인 코드와 경쟁 → 값이 x 인데 통과로 처리됨.
  기록은 `always @(state)` 로, `check()` 는 `cond !== 1'b1` 로 판정해 x 도 실패 처리.

---

## 7. 정답음 동작 변경 (11-30)

### 요청
> 정답 각도에 도달한 순간 소리가 무조건 나오게 하는데 0.5초 지연을 주도록 하는거야

### 바뀐 동작
| 상황 | 이전 | 이후 |
|---|---|---|
| 도달 후 머묾 | 0.5초 뒤 울림 | 0.5초 뒤 울림 |
| 도달 후 0.05초 만에 벗어남 | 안 울림 | **0.5초 뒤 울림** |
| 대기 0.5초 중 여러 번 지나감 | — | 처음 도달 기준 1번 |
| 소리 난 뒤 다시 도달 | — | 또 0.5초 뒤 1번 |
| 대기 중 DIP 변경 | — | 그래도 울림 |
| DIP 0개·2개·이미 연 칸 | 안 울림 | 안 울림 |

→ 1·2 를 길게 눌러 지나가기만 해도 0.5초 뒤 "삑" — 소리를 듣고 되돌아가며 찾는 방식.

### 수정
- `match_dwell.v` : 도달 (`match` 상승 또는 선택 칸 변경) 순간 500ms 타이머 시작, 끝나면 무조건 `ok_pulse`. 대기 중 도달은 무시.
  모듈 이름은 제안서와 맞추려고 유지.
- `tb_match_dwell.v` : 위 7가지 상황. `tb_lockpick_top.v` : 실제 키 조작으로 "도달 직후 벗어나도 0.5초 뒤 울림".
- 빌드 통과, 업로드 (DONE=1).
- 제안서 [표 6] "정답 각도 0.5초 유지 시 피에조" → 최종 보고서에서 "도달 0.5초 후" 로 고쳐야 함.

---

## 8. 마무리 (11-30)

> "5단계 테스트도 다한듯" → 보드에서 전체 게임 동작 확인. 5단계 구현 순서 완료 (데모 12-21 보다 3주 일찍).

당시 상태 : 모듈 15개 + top, 테스트벤치 9개 통과, `Final/lockpick.bit` 보드에 올라가 있음.

### 최종 보고서에 반영할 점 (당시 정리)
1. 정답음 : "0.5초 유지 시" → "도달 0.5초 후, 벗어나도 울림".
2. 리셋 키 `#` (KEY12) 추가 + 전원 투입 자동 리셋.
3. 서보 펄스 0.5~2.5ms → 0.7~2.3ms (보드 확인).
4. LFSR 값마다 8번 시프트 (최대 주기·분포 검증).
5. LCD 는 FSM 과 handshake 없이 화면 전체를 약 3.4ms 마다 다시 그림.
6. 일의 자리를 난수 저장 시점에 계산.
7. 키 디바운스 10ms, 1·2 동시 누름 무시, S3 밖에서 1·2 무시.

> "여기서 마무리" → 보드 사실, 빌드·프로그램 방법, 정답음 변경을 메모리에 기록.

---

## 9. t3code 인계 자료 (12-07)

### 요청
> t3code로 옮길거라서 옮길 내용 만들어줘

### 만든 파일
| 파일 | 내용 |
|---|---|
| `AGENTS.md` | 인계 문서 : 상태·남은 일, 폴더 구조, 명령, 작업 방식, 보드 설정·핀, 게임 규칙, 모듈·테스트벤치 표, xsim 함정, 제안서와 달라진 점, 참고 자료, 역할 분담 |
| `CLAUDE.md` | `@AGENTS.md` 한 줄 (Codex 는 AGENTS.md, Claude 는 CLAUDE.md 로 같은 문서를 읽음) |
| `scripts/run_sim.ps1` | xvlog/xelab/xsim 로 테스트벤치 실행 (`build\sim`), 전부 통과 시 `== ALL N TESTBENCHES PASS ==` |
| `scripts/build.tcl` | non-project 합성~비트스트림 → `Final/lockpick.bit`, `BUILD_OK` |
| `scripts/program.tcl` | hw_server localhost:3121, xc7s75 프로그램, `DONE_PIN`, `PROGRAM_OK` |
| `scripts/add_to_project.tcl` | GUI 프로젝트에 설계·xdc·테스트벤치 등록, top·sim top 설정 |

그전까지 시뮬레이션·빌드 스크립트는 재부팅 시 지워질 수 있는 임시 폴더에 있었음 → 프로젝트 안으로 옮기고 경로를 스크립트 위치 기준으로 바꿈.

### 확인
- `run_sim.ps1` : 9개 전부 통과.
- `build.tcl` : `BUILD_OK`, DRC 위반 0, `lockpick.bit` 재생성 (소스 동일).
- `program.tcl` : 보드를 다시 쓰므로 실행 안 함.

### 안내한 남은 일
- `Final.xpr` 에 4단계 파일 (모듈 6 + 테스트벤치 3) 미등록 → GUI Tcl Console 에서
  `source C:/Users/0727c/Desktop/something/Final/scripts/add_to_project.tcl`. (이후 t3code 세션에서 등록 완료)
- 폴더가 git 저장소가 아님.

---

## 10. 이후 (t3code, 12-07) — 요약만

자세한 내용은 `docs/t3code 작업기록.md`.
- JTAG 케이블 문제로 업로드 실패 → 케이블 재연결 + GUI Open Target 후 성공.
- 스텝모터 추가 (`step_ctrl`, 해제마다 36°×(일의 자리+1), 오른쪽/왼쪽 번갈아).
- 랭킹 시스템 (`name_entry`, `bonus_roll`, `rank_mem`), 제한 시간 4분, `#` = 랭킹 화면, `0` = 리셋.
- 테스트벤치 12개 통과, 빌드 WNS 986ns·LUT 1337, 업로드.

---

## 11. 작업 중 알게 된 점 (xsim 2020.1 / Vivado)

- `integer v; v[k]` 비트 선택이 0 으로 읽힘 → `reg` 변수에서 비트를 뽑을 것.
- task `inout` 인자는 task 가 끝날 때만 반영 → 전역 reg 를 번호로 선택해 직접 변경.
- 같은 `posedge` 에서 기록·확인이 경쟁 → 기록은 `always @(state)`, 판정은 `!== 1'b1` 로 x 도 실패.
- LCD 모델은 E 의 X→0 을 쓰기로 보면 안 됨.
- 대칭인 값 (90 = `01011010`) 으로는 비트 순서 뒤집힘을 못 잡음.
- B6 는 클럭 전용 핀이라 `CLOCK_DEDICATED_ROUTE FALSE` 불필요 (넣으면 critical warning).
- Vivado GUI 가 `Final.xpr` 를 열고 있을 때 batch 로 프로젝트를 고치면 GUI 가 덮어씀 → 프로젝트 변경은 GUI Tcl Console 로, 검증·빌드는 프로젝트와 분리된 `build\` 폴더에서.

## 12. 파일 목록 (이 대화에서 만든 것)

| 구분 | 파일 |
|---|---|
| 설계 (16) | `lockpick_top, clk_div, key_in, dip_sel, lfsr_rand, rand_mem, game_fsm, game_timer, heart_cnt, angle_ctrl, servo_pwm, match_dwell, piezo_tone, lcd_ctrl, seg7_scan, led_out` |
| 제약 | `lockpick.xdc` |
| 테스트벤치 (9) + 모델 | `tb_servo_pwm, tb_dip_sel, tb_seg7_scan, tb_game_timer, tb_lcd_ctrl, tb_lfsr_rand, tb_match_dwell, tb_piezo_tone, tb_lockpick_top`, `lcd_model` |
| 스크립트 | `scripts/run_sim.ps1, build.tcl, program.tcl, add_to_project.tcl` |
| 문서 | `AGENTS.md`, `CLAUDE.md`, `docs/claude code 작업기록.md` |
| 비트스트림 | `lockpick.bit` (단계별 `lockpick_stage1~3.bit` 는 다음 단계에서 삭제) |
