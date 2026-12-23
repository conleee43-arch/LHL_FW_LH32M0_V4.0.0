# 文档与例程路由

开发前按本表定位文档与最接近例程实读，不凭记忆写代码。例程全集以 `ls Example/LH32M0G3x` 为准（命名多为 `<外设>_<形态>`，如 `ADC_DMA_*`、`UART_*`、`PWR_*`）。

## 全局文档（优先必读）

- `docs/README.md` — 总览与 SDK 缺陷/禁用符号汇总
- `docs/00_系统底座与编码规范.md` — 编码红线、模板、默认时钟、SysTick/Delay/RingBuffer/printf
- `docs/01_芯片资源与冲突检查表.md` — 实例指针/时钟域、P0~P2 AF 表、DMAMUX 27 请求源、32 路 NVIC/共享中断、EXTI 0~13
- `docs/02_外设互联.md` — DMA 4 模式与 SGA TCD、XLINK0/1 路由、PWR 5 模式与 EXTI 唤醒链
- `docs/03_典型多外设组合配方库.md` — 6 套组合配方（定时采集、UART 空闲+ADC、多通道定序、DeepSleep2 唤醒、RTD+DAC+Modbus、MIO+XLINK）
- `docs/LHLX-3-RM-001 LH32M0G3XX Reference Manual_CN_PreB.pdf` — 参考手册 PreB（寄存器/模拟前端/信号链）

## 外设文档规律

`docs/10~32_LH32M0G_<外设>.md` 按外设编号：10 UART、11 ADC、12 DAC、13 GPIO、14 EXTI、15 RCC、16 POWER、17 IWDG、18 TIM、19 BTIM、20 LPTIM、21 RTC、22 SPI、23 I2C、24 DMA、25 DMAMUX、26 XLINK、27 FLASH、28 EEPROM、29 CRC、30 MCAL、31 MIO、32 OWI。驱动源码对应 `Drivers/LHL/LH32M0G3x/{inc,lib}/lh32m0g3x_<外设>.h/.c`（TIM 例外为 `lh32m0g3x_timer.h/.c`；OWI 只有 `.h` 无 `.c`；MCAL 另有 `qfplib-m0-full.h/.a`；MIO 另有 `sdk_mio_common.h`）。

## 关键外设→例程映射（其余按名 ls）

- **ADC/RTD**：`ADC_Single_Polling`、`ADC_Dual_Synchronous_Interrupt`、`ADC_Current_Excitation`、`ADC_Temperature_Sensor`、`ADC_DMA_Scatter_Gather`、`ADC_DMA_Single_Channel_Sequencer`、`ADC_DMA_Dual_Channel_Sequencer`、`High_REF3WRTD`、`2CH3WRTD`
- **DAC/HART**：`DAC_Voltage_Output`、`DAC_Current_Loop`、`G314_HART-TX`、`G314_HART_RX`
- **UART**：`UART_Printf`、`UART_Interrupt`、`UART_DMA_Idle_Interrupt`、`UART_Sleep`
- **低功耗**：`PWR_DeepSleep_EXTI/LPTIM/RTC/LPUART/IWDG`、`PWR_Shutdown`、`PWR_PVD`
- **存储**：`FLASH`、`EEPROM`（原生例程直调 `LHL_EEPROM_Init`，新代码改 `EEPROM_SafeInit`，见 errata 册）
- **MIO**：`MIO_Timer_Interrupt`、`MIO_UART`（`MIO_TM1622B` 为模板空骨架，TM1622B 见 `docs/31_LH32M0G_MIO.md`）
- **OWI**：无官方例程，外部 1-Wire 用 GPIO 开漏替代
- **非显然名**：`CROSS_LINK`（XLINK 硬件路由）、`CYX19`（ADC 应用例程）、`PWM_P05`（TIM1_CH1 在 P0.5 出 PWM）
- **模板/辅助**：`Template_Minimal`（新工程脚手架源）、`SYSTICK`、`RTT_JLINK`（J-Link RTT 日志）
- **应用工程**：`Application/LH32M0Gx/FreeRTOS/`（`port/`+`demo/`）、`Application/LH32M0Gx/IAP_Bootloader/`（`Boot/`+`App1/`+`App2/`+串口 IAP 指南 PDF）
