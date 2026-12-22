# STM32F446RE · FreeRTOS RC Car

[English](README.md) | **한국어**

STM32F446RE 기반 RC카에 **무선 조종, 차동 구동, 전복 감지, 통신 Fail-safe, 배터리 상태 표시**를 통합한 개인 임베디드 시스템 프로젝트입니다. 슈퍼루프로 기능을 먼저 구현한 뒤 FreeRTOS로 기능별 실행을 분리하고, 인터럽트·메시지 큐·DMA·세마포어 및 **SEGGER SystemView**를 활용해 동작을 분석하고 있습니다.

**Tech Stack** · C · STM32F446RE (Cortex-M4) · STM32CubeIDE/CubeMX · HAL/LL · FreeRTOS (CMSIS-RTOS2) · UART · I2C · SPI · ADC/DMA · PWM · SEGGER SystemView

> **브랜치 안내:** [`main`](https://github.com/qwerasdfuiop/rc_car/tree/main)은 슈퍼루프 구현, [`freertos`](https://github.com/qwerasdfuiop/rc_car/tree/freertos)은 최신 RTOS 구현 및 계측 실험입니다. 아래 FreeRTOS 내용은 **`freertos` 브랜치(2026-12-22 확인 기준)**를 설명합니다. README가 있는 `main` 코드에 RTOS 태스크가 구현되어 있다는 뜻은 아닙니다.

## 시연 영상

| RC카 주행 | RC카 전복 감지 |
| --- | --- |
| [![RC카 주행 영상](https://img.youtube.com/vi/-2_4NrNCeEc/hqdefault.jpg)](https://youtu.be/-2_4NrNCeEc) | [![RC카 전복 영상](https://img.youtube.com/vi/I-h8Pc95VRc/hqdefault.jpg)](https://www.youtube.com/watch?v=I-h8Pc95VRc) |
| [주행 영상 보기](https://youtu.be/-2_4NrNCeEc) | [전복 영상 보기](https://www.youtube.com/watch?v=I-h8Pc95VRc) |

위 썸네일을 클릭하면 YouTube에서 각 시연 영상을 볼 수 있습니다.

## 1. 프로젝트 개요

| 구분 | 내용 |
| --- | --- |
| 개발 형태 | 개인 프로젝트 |
| MCU | ST NUCLEO-F446RE / STM32F446RET6 |
| 운영 방식 | 슈퍼루프 구현 → FreeRTOS 기반 멀티태스크 구조 |
| 무선 수신 | FlySky FS-iA6B, iBus 32바이트 프레임, USART1 RX 인터럽트 |
| 모터 | TB6612FNG 듀얼 모터 드라이버, TIM1 PWM 및 GPIO 방향 제어 |
| 관성 센서 | MPU6050, I2C1, 3축 가속도 |
| 표시 | MAX7219 + 8×8 LED 매트릭스, SPI1 |
| 전압 측정 | 배터리 분압 → ADC1, DMA 순환 전송 |
| 개발·분석 | STM32CubeIDE, ST-LINK, SEGGER SystemView |

### 하드웨어 구성

```mermaid
flowchart LR
    RX["FS-iA6B 수신기"] -->|"iBus · USART1"| MCU["STM32F446RE"]
    IMU["MPU6050"] -->|"I2C1"| MCU
    BAT["배터리 / 분압 회로"] -->|"ADC1 + DMA"| MCU
    MCU -->|"TIM1 PWM + GPIO"| MOTOR["TB6612FNG → 좌·우 DC 모터"]
    MCU -->|"SPI1 + LOAD"| DISP["MAX7219 → 8×8 LED"]
    MCU <-->|"USART2"| PC["PC 시리얼 터미널"]
```

실제 핀 배치·클록·인터럽트 설정은 해당 브랜치의 [`test.ioc`](https://github.com/qwerasdfuiop/rc_car/blob/freertos/test.ioc)를 참조하세요.

## 2. 주요 기능

| 기능 | 구현 방식 |
| --- | --- |
| 조종 입력 | USART1 RXNE 인터럽트에서 iBus 헤더를 확인하고 32바이트 프레임 수집 |
| 데이터 검증 | 프레임 체크섬 확인 후 조종 채널 파싱 |
| 차동 조향 | 스로틀·조향 입력을 좌우 모터 명령으로 혼합, PWM 듀티 및 회전 방향 제어 |
| 통신 Fail-safe | 정상 프레임 처리 후 100ms 타임아웃 또는 수신 Failsafe 표시 시 PWM 0 |
| 전복 보호 | MPU6050의 Z축 가속도 부호를 반복 확인해 전복 플래그 설정 및 정지 |
| 배터리 표시 | ADC/DMA로 갱신한 측정값을 전압 단계로 환산하여 LED 매트릭스에 출력 |
| 실행 분석 | SystemView에 ISR 진입·종료 및 I2C 전송 계측 마커 기록 |

## 3. FreeRTOS 소프트웨어 아키텍처

### 태스크와 실행 조건

| 태스크 | 우선순위 | 코드 설정 | 주요 역할 |
| --- | --- | --- | --- |
| `ControlTask` | High | 1ms | 타임아웃 검사, 보호 플래그 확인 및 모터 제어 |
| `ReceiverTask` | AboveNormal | 큐 수신 시 실행 | 체크섬 검사, 채널 파싱, 수신 상태 갱신 |
| `OverturnTask` | Normal | 2ms | MPU6050 가속도 읽기 및 전복 상태 판단 |
| `DisplayTask` | Low | 4ms | 배터리 전압 환산 및 LED 표시 |

주기 태스크는 `vTaskDelayUntil()`로 실행 시점을 관리하고, 수신 태스크는 `osMessageQueueGet(..., osWaitForever)`로 대기합니다. 위 주기는 **요청한 지연값**이며 실측 최악 응답시간이나 주기 보장치를 의미하지 않습니다. `DisplayTask`의 주석에는 200ms로 남아 있지만, 실제 호출 인자는 **4ms**입니다.

### 이벤트 및 데이터 흐름

```mermaid
flowchart TD
    USART["USART1 RXNE ISR"] -->|"32B 프레임 복사"| Q["iBusRxQueue\n3 × 32B"]
    Q --> RX["ReceiverTask\n검증·파싱"]
    RX --> STATE["조종 채널 / 정상 프레임 시각 / Failsafe"]
    STATE --> CONTROL["ControlTask"]
    MPU["MPU6050"] -->|"I2C1 인터럽트 읽기"| OVERTURN["OverturnTask"]
    I2C_CB["I2C 완료/오류 콜백"] -->|"accelDoneSem"| OVERTURN
    OVERTURN --> FLAG["전복 플래그"]
    FLAG --> CONTROL
    CONTROL --> PWM["TIM1 PWM / GPIO / 경고 LED"]
    ADC["ADC1 순환 DMA"] --> DISPLAY["DisplayTask"]
    DISPLAY --> SPI["MAX7219 / LED 매트릭스"]
```

**UART 수신 처리 설계:** ISR에서 수신 프레임을 조립해 큐로 복사하고, `ReceiverTask`에서 체크섬 검사와 파싱을 수행합니다. 이렇게 ISR 수신 버퍼와 태스크가 처리하는 프레임을 분리하여, 처리 도중 수신 버퍼가 다음 프레임으로 덮어써지는 문제를 방지하도록 구성했습니다. 큐는 32바이트 프레임 3개를 담을 수 있으며 **가득 찼을 때의 별도 복구 처리는 아직 구현되지 않았습니다.** 파싱된 `iBus` 구조체의 대입 및 일부 읽기에는 임계구역을 적용했습니다.

관련 코드: [UART ISR](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/stm32f4xx_it.c) · [태스크 및 제어](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/main.c) · [iBus 처리](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/FS-iA6B.c)

## 4. 핵심 구현

### 4.1 PWM 차동 구동

좌·우 모터 출력은 조종기 스틱의 중립값 `1500`을 기준으로 계산합니다.

```c
int16_t throttle = go_back - 1500;
int16_t steer = left_right - 1500;

int16_t left_motor  = throttle - steer;
int16_t right_motor = throttle + steer;
```

출력의 부호에 따라 모터 드라이버의 방향 GPIO를 바꾸고, 크기를 TIM1 비교 레지스터(`CCR1`, `CCR2`)에 반영합니다. 이 구현은 별도의 조향 서보가 아닌 **두 모터의 속도 차이를 이용한 차동 조향**입니다.

### 4.2 Fail-safe 및 전복 보호

- **통신 끊김:** 정상 체크섬 프레임을 마지막으로 처리한 시각부터 100ms 이상 경과하면 `sigfail_flag` 설정
- **수신기 Failsafe:** 파싱 결과에서 Failsafe 신호를 감지하면 `sigfail_flag` 설정
- **전복:** `Az < 0`가 5회 연속 관찰되면 `overturn_flag` 설정
- **정지:** 두 플래그 중 하나라도 설정되면 좌·우 PWM 비교값을 0으로 설정하고 적색 LED 점등
- **전복 해제:** `Az >= 0`이면서 `RH` 채널이 1400~1600 범위 밖일 때 전복 플래그 해제

전복 로직은 현재 **가속도 Z축 부호 기반의 간단한 조건 판정**입니다. 센서 장착 방향과 동적 가속도에 영향을 받을 수 있으며, 칼만 필터나 센서 융합을 구현한 상태는 아닙니다.

### 4.3 MPU6050 I2C 읽기: 인터럽트 및 완료 이벤트

최신 `freertos` 브랜치의 `MPU6050_Read_Accel()`은 가속도 레지스터 `0x3B`부터 6바이트를 `HAL_I2C_Mem_Read_IT()`로 요청합니다. I2C 완료/오류 콜백에서는 상태를 갱신하고 ISR용 세마포어 API로 `accelDoneSem`을 알립니다.

**현재 구현·검토 사항:** `osSemaphoreAcquire(accelDoneSemHandle, 0)`는 대기시간이 0입니다. 완료 신호가 없으면 기존 `Az`가 유지될 수 있고, 이전 요청의 완료 신호를 소비할 수도 있습니다. 매 호출에서 새 샘플을 확보한다고 보장하지 않습니다.

관련 코드: [MPU6050 드라이버](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/MPU6050.c) · [I2C 콜백](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/main.c)

### 4.4 배터리 측정 및 MAX7219 표시

ADC1은 12비트로 배터리 분압 신호를 변환하고, DMA2 순환 모드로 측정값을 갱신합니다. `DisplayTask`는 다음과 같이 전압과 8단계 표시값을 계산합니다.

```c
batVolt  = (adcVal & 0xFFF) * 0.002417f;
batLevel = batVolt / 7.4f / 0.125f + 1;
batLevel = batLevel > 8 ? 8 : batLevel;
```

MAX7219에는 SPI1로 **레지스터 주소 1바이트 + 데이터 1바이트**를 전송하고 LOAD 핀을 토글합니다. 초기화 시 Display Test 해제(`0x0F`), 정상 동작(`0x0C`), Scan Limit(`0x0B`), Intensity(`0x0A`), No-Decode(`0x09`)를 설정합니다. 현재 전압 환산 및 단계화는 프로젝트 내 경험적 설정이며 실제 배터리 잔량(SOC)을 정밀하게 추정하는 알고리즘은 아닙니다.

관련 코드: [MAX7219 드라이버](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/max7219.c)

## 5. 트러블슈팅 및 실측 기반 개선

### 5.1 I2C 버스 복구

MCU 리셋 시 간헐적으로 MPU6050이 응답하지 않는 문제가 발생해 SDA 전압을 직접 확인했고, SDA가 LOW 상태로 유지되는 현상을 관찰했습니다. MCU가 전송 중 리셋되면서 슬레이브가 남은 클록을 기다리고 있을 가능성을 가설로 세웠습니다.

`I2C1_BusRecover()`를 HAL I2C 초기화 전에 실행하도록 구현했습니다.

1. SDA(PB7)와 SCL(PB8)을 풀업이 설정된 오픈드레인 GPIO로 구성하고 두 핀을 해제합니다.
2. SDA가 LOW인 동안 SCL을 최대 16회 토글합니다(LOW/HIGH 각 1ms).
3. SDA LOW → SCL HIGH → SDA HIGH 순서로 STOP 조건 생성을 시도합니다.
4. HAL I2C 초기화를 수행합니다.

복구 로직 적용 후 센서 응답이 정상화되는 것을 확인했습니다. 리셋과 전송의 정확한 인과관계는 직접 검증하지 않았으며, 현재 구현은 초기화 시점의 복구를 위한 것으로 런타임 복구 및 성공 여부의 명시적 검증은 포함하지 않습니다.

관련 코드: [I2C1_BusRecover()](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/main.c)

### 5.2 I2C Polling / Interrupt / DMA 비교

DMA가 항상 CPU의 처리 부담을 줄이는 최선의 방식인지 확인하기 위해 MPU6050의 6바이트 읽기를 세 가지 방식으로 구현하고 SEGGER SystemView로 분석했습니다.

조건: STM32F446RE 168 MHz, I2C 100 kHz, OverturnTask 설정 주기 2 ms, 분석 구간 1.5~25.5 ms, 방식별 12회.

| 지표 | Polling | Interrupt | DMA |
| --- | ---: | ---: | ---: |
| 태스크 시작~지연 함수 호출 평균 경과 시간 (µs) | 845.1 | 28.4 | 317.5 |
| 1회당 관련 ISR 평균 누적 시간 (µs) | 0.0 | 87.3 | 18.3 |

DMA 방식에서는 `HAL_I2C_Mem_Read_DMA()` 내부의 `I2C_RequestMemoryRead()`가 DMA를 활성화하기 전에 주소 전송 및 상태 확인을 폴링으로 처리합니다. 100 kHz에서 주소 단계의 27개 클록은 이상적으로 약 270 µs이며, START/반복 START 및 소프트웨어 오버헤드는 제외한 값입니다. 이 경로는 DMA 방식에서도 태스크의 경과 시간이 길게 관측되는 이유를 설명합니다.

**결론:** 이 짧은 I2C 읽기 실험에서 Interrupt 방식의 태스크 경과 시간이 가장 짧았습니다. 경과 시간은 순수 CPU 실행 시간, 전체 CPU 사용률 또는 I2C 전송 완료 시간이 아니므로, 모든 전송 조건에서 Interrupt 방식이 우월하다고 단정하지 않습니다.

[실험 조건, 산출 방법 및 원본 SystemView CSV (영문)](measurements/i2c/README.md)

## 6. 소스 구성

| 경로 | 용도 |
| --- | --- |
| [`Core/Src/main.c`](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/main.c) | MCU 초기화, 모터/보호 로직, 태스크 본문, I2C 콜백 |
| [`Core/Src/stm32f4xx_it.c`](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/stm32f4xx_it.c) | USART, DMA, I2C 인터럽트 진입점 및 SystemView ISR 마커 |
| [`Core/Src/FS-iA6B.c`](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/FS-iA6B.c) | iBus 체크섬, 채널 파싱, 100ms 타임아웃 검사 |
| [`Core/Src/MPU6050.c`](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/MPU6050.c) | MPU6050 초기화 및 센서 데이터 읽기 |
| [`Core/Src/max7219.c`](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/max7219.c) | MAX7219 레지스터 제어와 표시 |
| [`Core/Inc/FreeRTOSConfig.h`](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Inc/FreeRTOSConfig.h) | FreeRTOS 커널 설정 |
| [`test.ioc`](https://github.com/qwerasdfuiop/rc_car/blob/freertos/test.ioc) | CubeMX 핀, DMA, 인터럽트, FreeRTOS 설정 |

## 7. 빌드·실행

```bash
git clone https://github.com/qwerasdfuiop/rc_car.git
cd rc_car
git switch freertos
```

1. STM32CubeIDE에서 **File → Import → General → Existing Projects into Workspace**로 가져옵니다.
2. `test.ioc`의 핀 배치와 실제 하드웨어 배선을 확인합니다.
3. 프로젝트를 빌드하고 ST-LINK로 NUCLEO-F446RE에 다운로드합니다.
4. iBus 수신, 모터 PWM, 통신 끊김, 전복·복구, 배터리 표시를 순서대로 확인합니다.
5. 실행시간 계측이 필요하면 해당 브랜치에 포함된 SystemView 설정과 디버그 환경을 별도로 확인합니다.

슈퍼루프 구현을 확인하려면 `git switch main`으로 전환하세요.

## 8. 남은 과제

- [ ] I2C 인터럽트 완료를 소비하는 시점과 센서값 갱신 순서를 명확히 분리하고, 오류/타임아웃 경로 정리
- [ ] 큐 포화·프레임 드롭 계측 및 처리 정책 추가
- [ ] 공유 상태·플래그의 동기화 범위 검토
- [ ] 태스크 실행시간, 주기 지터, ISR 시간, 통신 장애 후 정지 지연을 동일 조건에서 계측
- [ ] I2C 비교 실험의 전체 CPU 사용률 산출 방법 검증 및 추가 계측
- [ ] 모터 PWM 범위 제한 및 중립 구간, 전복 판정 노이즈 대응 개선
- [ ] 배터리 전압 환산 보정 및 추가 테스트 결과·실물 사진 정리

---

**프로젝트 목표:** STM32 주변장치를 단순히 구동하는 수준을 넘어, 인터럽트-태스크 간 데이터 전달·실시간 제어·보호 로직·실측 기반 성능 분석을 하나의 소형 임베디드 시스템에서 연습하고 검증하는 것입니다.
