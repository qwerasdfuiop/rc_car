# I2C read performance: polling, interrupt and DMA

[English project README](../../README.md) | [한국어 프로젝트 README](../../README.ko.md)

## Objective

Compare three STM32 HAL I2C memory-read methods for a six-byte MPU6050 acceleration read and examine the overhead of DMA setup for a short transfer.

## Conditions

| Item | Value |
| --- | --- |
| MCU | STM32F446RE |
| CPU / trace cycle frequency | 168 MHz |
| I2C bus clock | 100 kHz |
| Sensor | MPU6050 |
| Payload | 6 bytes |
| Configured OverturnTask period | 2 ms |
| Tool | SEGGER SystemView |
| Analysis window | 1.5 to 25.5 ms (24 ms) |
| Task activations | 12 per method |

The trace initialization records confirm the 168 MHz cycle frequency. The I2C clock, payload and task period are experiment settings; these are not inferred from the timestamps alone. The raw traces are from the original three experiments, not three configurations of the current interrupt-based firmware.

## Raw data

| Method | Original CSV | HAL API |
| --- | --- | --- |
| Polling | [Polling.csv](Polling.csv) | HAL_I2C_Mem_Read |
| Interrupt | [interrupt.csv](interrupt.csv) | HAL_I2C_Mem_Read_IT |
| DMA | [DMA.csv](DMA.csv) | HAL_I2C_Mem_Read_DMA |

Original CSV contents are preserved. The interrupt capture contains an old marker name, `Stop I2C DMA read`, which is not evidence of DMA use: the relevant ISR events in that capture are I2C1_EV.

## Reanalysis methodology

1. Convert the integer cycle timestamp (`timestampint`) to microseconds by dividing it by 168.
2. Select the OverturnTask `Task Run` events in the half-open interval [1500, 25500) µs. For each activation, select the first subsequent `vTaskDelayUntil` event. Ignore a resumed OverturnTask `Task Run` event before that delay call. The delay event may be labeled Scheduler in the exported trace.
3. For each of the 12 activations, subtract the initial Task Run timestamp from the delay-call timestamp. Calculate the arithmetic mean, minimum and maximum. This measures **elapsed time** and may include preemption; it is not exclusive task CPU time or I2C completion latency.
4. Select ISR Enter events for I2C1_EV, I2C1_ER and DMA1_Stream0 in the same window. Match each with the next ISR Exit with the same context. Sum the corresponding elapsed ISR times and divide by 12 task activations to obtain mean cumulative relevant ISR time per activation. UART and unrelated interrupts are excluded. This is a window-based normalization, not a guarantee that each ISR belongs to a particular read.

## Results

| Metric | Polling | Interrupt | DMA |
| --- | ---: | ---: | ---: |
| Task activations | 12 | 12 | 12 |
| Mean task elapsed time (µs) | 845.1 | 28.4 | 317.5 |
| Minimum task elapsed time (µs) | 842.2 | 25.2 | 315.1 |
| Maximum task elapsed time (µs) | 854.1 | 35.4 | 326.4 |
| Relevant ISR entries | 0 | 156 | 12 |
| Total relevant ISR elapsed time (µs) | 0.0 | 1047.8 | 219.0 |
| Mean cumulative relevant ISR time per activation (µs) | 0.0 | 87.3 | 18.3 |

The interrupt capture shows I2C1_EV activity; the DMA capture shows DMA1_Stream0 activity. No selected I2C/DMA ISR entry occurs in the polling window.

## HAL source analysis

In the STM32 HAL I2C memory-read DMA path, `HAL_I2C_Mem_Read_DMA()` calls `I2C_RequestMemoryRead()` before enabling the DMA request. The address-phase operation involves polling for status flags rather than delegating the whole transaction to DMA.

For an 8-bit register address read, the write device address, register address and read device address each require nine clock pulses including ACK:

27 clocks / 100,000 Hz = 270 µs.

This is an idealized lower-level clock-count estimate excluding START, repeated START and software overhead, not a measured CPU duration. The address-phase polling helps explain why the DMA task elapsed time was longer than the interrupt task elapsed time in these captures.

## Conclusion and limitations

For this short read, interrupt mode showed the shortest elapsed time from the task activation to its delay call, while DMA showed lower relevant ISR time than interrupt mode. The two measurements describe different quantities and must not be added to estimate CPU utilization or interpreted as complete transfer latency.

These are reanalysis results for one recorded window per method, not repeated independent trials or worst-case guarantees. Overall CPU utilization and exclusive task CPU time were not reliably reproduced from the exported event summaries, so no such percentage is claimed here. Results for larger transfers or different clock rates require additional experiments.
