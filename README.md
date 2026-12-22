# STM32F446RE · FreeRTOS RC Car

**English** | [한국어](README.ko.md)

A personal embedded firmware project integrating wireless control, differential motor drive, rollover detection, communication fail-safe logic, and battery status display on an STM32F446RE.

I first implemented the system using a superloop, then migrated it to FreeRTOS to explore task scheduling, interrupt-to-task communication, synchronization, fault handling, and measurement-driven peripheral performance analysis.

**Tech stack:** C · STM32F446RE (Cortex-M4) · STM32CubeIDE/CubeMX · HAL/LL · FreeRTOS (CMSIS-RTOS2) · UART · I2C · SPI · ADC/DMA · PWM · SEGGER SystemView

> **Branches:** [main](https://github.com/qwerasdfuiop/rc_car/tree/main) contains the superloop implementation. [freertos](https://github.com/qwerasdfuiop/rc_car/tree/freertos) contains the current RTOS implementation and instrumentation. The RTOS code described below is on the latter branch.

## Demonstrations

| RC car driving | Rollover detection |
| --- | --- |
| [![RC car driving](https://img.youtube.com/vi/-2_4NrNCeEc/hqdefault.jpg)](https://youtu.be/-2_4NrNCeEc) | [![Rollover demonstration](https://img.youtube.com/vi/I-h8Pc95VRc/hqdefault.jpg)](https://www.youtube.com/watch?v=I-h8Pc95VRc) |
| [Watch driving demo](https://youtu.be/-2_4NrNCeEc) | [Watch rollover demo](https://www.youtube.com/watch?v=I-h8Pc95VRc) |

## 1. Project overview

| Component | Description |
| --- | --- |
| Project type | Personal project |
| MCU | ST NUCLEO-F446RE / STM32F446RET6 |
| Firmware architecture | Superloop → FreeRTOS multitasking |
| Radio receiver | FlySky FS-iA6B; 32-byte iBus frames; USART1 RX interrupts |
| Motor driver | TB6612FNG; TIM1 PWM and GPIO direction control |
| Inertial sensor | MPU6050; I2C1; three-axis acceleration |
| Display | MAX7219 + 8×8 LED matrix; SPI1 |
| Voltage measurement | Battery voltage divider; ADC1 with circular DMA |
| Development and analysis | STM32CubeIDE, ST-LINK, SEGGER SystemView |

```mermaid
flowchart LR
    RX["FS-iA6B receiver"] -->|"iBus · USART1"| MCU["STM32F446RE"]
    IMU["MPU6050"] -->|"I2C1"| MCU
    BAT["Battery / voltage divider"] -->|"ADC1 + DMA"| MCU
    MCU -->|"TIM1 PWM + GPIO"| MOTOR["TB6612FNG → left/right DC motors"]
    MCU -->|"SPI1 + LOAD"| DISP["MAX7219 → 8×8 LED"]
    MCU <-->|"USART2"| PC["PC serial terminal"]
```

See [test.ioc](https://github.com/qwerasdfuiop/rc_car/blob/freertos/test.ioc) for pin assignments, clocks, and interrupt configuration.

## 2. Main features

| Feature | Implementation |
| --- | --- |
| Radio input | USART1 RXNE ISR detects iBus header and assembles 32-byte frames |
| Data validation | Checksum verification and channel decoding |
| Differential steering | Mix throttle and steering commands into left/right PWM and direction outputs |
| Communication fail-safe | Set PWM to zero following a 100 ms valid-frame timeout or receiver fail-safe indication |
| Rollover protection | Detect repeated negative Z-axis acceleration readings and stop the motors |
| Battery display | Convert ADC/DMA readings to voltage levels and display them on the LED matrix |
| Execution analysis | SystemView ISR and I2C instrumentation markers |

## 3. FreeRTOS software architecture

| Task | Priority | Configured interval or trigger | Responsibility |
| --- | --- | --- | --- |
| ControlTask | High | 1 ms | Timeout detection, protection flags, motor control |
| ReceiverTask | AboveNormal | Queue reception | Checksum, channel parsing, receiver state |
| OverturnTask | Normal | 2 ms | Read MPU6050 acceleration and evaluate rollover condition |
| DisplayTask | Low | 4 ms | Convert battery voltage and update LED display |

Periodic tasks use `vTaskDelayUntil()`; the receiver task waits using `osMessageQueueGet(..., osWaitForever)`. The intervals above are configured delays, not verified worst-case timing guarantees. The DisplayTask comment says 200 ms, but its actual delay argument is 4 ms.

```mermaid
flowchart TD
    USART["USART1 RXNE ISR"] -->|"Copy 32-byte frame"| Q["iBusRxQueue: 3 × 32 bytes"]
    Q --> RX["ReceiverTask: validate and parse"]
    RX --> STATE["Channels / valid-frame timestamp / fail-safe"]
    STATE --> CONTROL["ControlTask"]
    MPU["MPU6050"] -->|"I2C1 interrupt read"| OVERTURN["OverturnTask"]
    I2C_CB["I2C completion/error callback"] -->|"accelDoneSem"| OVERTURN
    OVERTURN --> FLAG["Rollover flag"]
    FLAG --> CONTROL
    CONTROL --> PWM["TIM1 PWM / GPIO / warning LED"]
    ADC["ADC1 circular DMA"] --> DISPLAY["DisplayTask"]
    DISPLAY --> SPI["MAX7219 / LED matrix"]
```

### UART data integrity and synchronization

The USART ISR assembles each frame and copies it into a message queue. The receiver task validates and parses the copied frame, preventing a subsequent frame from overwriting the data being parsed. The queue holds three 32-byte frames; a dedicated queue-full recovery policy has not yet been implemented.

Critical sections protect the assignment and selected reads of the shared iBus structure.

Source: [UART ISR](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/stm32f4xx_it.c) · [Tasks and control](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/main.c) · [iBus processing](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/FS-iA6B.c)

## 4. Key firmware implementations

### 4.1 Differential motor drive

Motor commands are calculated relative to the stick neutral value of 1500:

```c
int16_t throttle = go_back - 1500;
int16_t steer = left_right - 1500;
int16_t left_motor  = throttle - steer;
int16_t right_motor = throttle + steer;
```

The sign determines GPIO direction and the magnitude is applied to TIM1 compare registers CCR1 and CCR2. Steering uses the speed difference between two motors rather than a steering servo.

### 4.2 Fail-safe and rollover protection

- **Communication loss:** set `sigfail_flag` if at least 100 ms have elapsed since processing the last valid checksum frame.
- **Receiver fail-safe:** set the signal fail-safe flag when the decoded receiver indicates fail-safe.
- **Rollover:** set `overturn_flag` after five consecutive observations of negative Z-axis acceleration.
- **Stop:** set both PWM compare values to zero and illuminate the red LED if either protection flag is set.
- **Rollover reset:** clear the rollover flag when Z-axis acceleration is nonnegative and the RH channel is outside 1400–1600.

The rollover logic uses a simple acceleration-sign condition. Mounting orientation and dynamic acceleration may affect its behavior; sensor fusion and Kalman filtering are not implemented.

### 4.3 MPU6050 interrupt-driven I2C read

The current FreeRTOS implementation requests six bytes starting at register 0x3B using `HAL_I2C_Mem_Read_IT()`. Completion/error callbacks update the transfer status and signal `accelDoneSem` using an ISR-safe semaphore API.

The call `osSemaphoreAcquire(accelDoneSemHandle, 0)` does not block. If no completion is available, the previous acceleration value may remain unchanged; a pending completion may also belong to a previous request. The implementation therefore does not guarantee a fresh sample on every invocation.

Source: [MPU6050 driver](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/MPU6050.c) · [I2C callbacks](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/main.c)

### 4.4 Battery measurement and display

ADC1 measures the divided battery voltage at 12-bit resolution; DMA2 updates the ADC value in circular mode. DisplayTask converts the measured value into voltage and an eight-level indicator:

```c
batVolt  = (adcVal & 0xFFF) * 0.002417f;
batLevel = batVolt / 7.4f / 0.125f + 1;
batLevel = batLevel > 8 ? 8 : batLevel;
```

The MAX7219 driver sends one register-address byte and one data byte through SPI1 and toggles LOAD. Initialization configures display test (0x0F), shutdown/normal operation (0x0C), scan limit (0x0B), intensity (0x0A), and no-decode mode (0x09). Voltage scaling and level mapping are project-specific settings, not a precise battery state-of-charge estimator.

Source: [MAX7219 driver](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/max7219.c)

## 5. Troubleshooting and measurement-driven improvement

### 5.1 Recovering a stuck I2C bus

An intermittent MPU6050 communication failure occurred following MCU resets. I measured the SDA voltage and observed that the line remained low. I hypothesized that a reset during a transfer could leave the slave waiting for the remaining clock pulses.

I implemented `I2C1_BusRecover()` before HAL I2C initialization:

1. Configure SDA (PB7) and SCL (PB8) as open-drain GPIOs with pull-ups and release both lines.
2. While SDA remains low, toggle SCL up to 16 times, with 1 ms low and 1 ms high intervals.
3. Attempt a STOP condition by driving SDA low, releasing SCL, and releasing SDA.
4. Initialize the HAL I2C peripheral.

Normal sensor communication was observed after applying the routine. The precise reset-to-stuck-bus causal sequence was not directly verified. The implementation runs at startup and does not explicitly verify recovery success or provide runtime bus recovery.

Source: [I2C1_BusRecover()](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/main.c)

### 5.2 Comparing polling, interrupt, and DMA transfers

To investigate whether DMA is always the best choice for reducing CPU workload, I compared three methods for a six-byte MPU6050 read using SEGGER SystemView.

Conditions: STM32F446RE at 168 MHz, I2C at 100 kHz, configured OverturnTask period of 2 ms, 1.5–25.5 ms trace window, 12 task activations per method.

| Metric | Polling | Interrupt | DMA |
| --- | ---: | ---: | ---: |
| Mean elapsed time from task start to delay call (µs) | 845.1 | 28.4 | 317.5 |
| Mean cumulative relevant ISR time per activation (µs) | 0.0 | 87.3 | 18.3 |

I examined the STM32 HAL implementation and found that `HAL_I2C_Mem_Read_DMA()` calls `I2C_RequestMemoryRead()`, which uses polling for the address phase before enabling the DMA request. At 100 kHz, 27 address-phase clock pulses alone take approximately 270 µs, excluding START/repeated START and software overhead. This helps explain the longer task elapsed time observed for DMA compared with interrupt mode.

**Result:** interrupt mode had the shortest task elapsed time in this specific short-read experiment. This metric is not exclusive CPU execution time, overall CPU utilization, or I2C transfer completion latency. The result does not establish a universal performance advantage for interrupt mode.

[Measurement methodology and raw SystemView CSV files](measurements/i2c/README.md)

## 6. Source layout

| Path | Purpose |
| --- | --- |
| [Core/Src/main.c](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/main.c) | Initialization, motor and protection logic, tasks, I2C callbacks |
| [Core/Src/stm32f4xx_it.c](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/stm32f4xx_it.c) | USART, DMA and I2C interrupt handlers and SystemView markers |
| [Core/Src/FS-iA6B.c](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/FS-iA6B.c) | iBus checksum, parsing and timeout check |
| [Core/Src/MPU6050.c](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/MPU6050.c) | Sensor initialization and reads |
| [Core/Src/max7219.c](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Src/max7219.c) | Display register control |
| [Core/Inc/FreeRTOSConfig.h](https://github.com/qwerasdfuiop/rc_car/blob/freertos/Core/Inc/FreeRTOSConfig.h) | FreeRTOS kernel configuration |
| [test.ioc](https://github.com/qwerasdfuiop/rc_car/blob/freertos/test.ioc) | CubeMX configuration |

## 7. Build and run

```bash
git clone https://github.com/qwerasdfuiop/rc_car.git
cd rc_car
git switch freertos
```

1. In STM32CubeIDE, select **File → Import → General → Existing Projects into Workspace**.
2. Check the wiring against the pin configuration in `test.ioc`.
3. Build and flash the NUCLEO-F446RE using ST-LINK.
4. Check iBus reception, motor PWM, communication loss protection, rollover/reset, and battery indication.
5. For timing instrumentation, check the SystemView configuration and debug environment on the branch.

Use `git switch main` to inspect the superloop implementation.

## 8. Future work

- Separate I2C request and completion handling, and refine error/timeout paths.
- Instrument queue saturation and frame drops and define a handling policy.
- Review synchronization of shared state and flags.
- Measure task execution time, period jitter, ISR duration and fail-safe stopping latency under consistent conditions.
- Verify the methodology for overall CPU utilization and extend I2C measurements.
- Refine PWM limits, neutral-zone behavior and rollover noise handling.
- Calibrate battery voltage conversion and document additional tests and hardware photos.

---

**Project objective:** Develop the ability to integrate hardware and firmware, design reliable interrupt-to-task communication and protection logic, and investigate problems through source analysis and direct measurements.
