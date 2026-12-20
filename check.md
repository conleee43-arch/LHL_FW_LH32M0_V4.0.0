 | 模块 | 缺陷符号 / 场景 | 源码根因 | 正确替代方案 |
 | :--- | :--- | :--- | :--- |
 | **ADC** | `LHL_ADC_GetPending(ADCx, flag)` | `lh32m0g3x_adc.c` 对非 `ADC_IT_ERR` 参数直接恒返 `SET`；对 `ADC_IT_ERR(0x2)` 错按 `0x2` 与 `ADC_STATUS_x` 相与（实际错误位是 `ADC_FLAG_ERR = 0x0800`） | 禁用该函数；中断/轮询中直接判断 `(pADC->ADC_STATUS_0 & ADC_FLAG_RDY)` / `ADC_STATUS_1` |
-| **ADC** | `ADC_InitTypeDef.Reference` | `.h` 注释误写“单位 V”，但 `LHL_ADC_GetTemperature()` 公式 `3022000.0f / Reference` 强制要求 **mV** | 一律传 **mV**（如 `2500.0f`）；片温测量必须满足 `ADC_1` + `TEMPP/TEMPN` + `ADC_PGA_GAIN_1` + `ADC_CODE_BIPOLAR`；RTD 比例测量填 `Rref` 欧姆值 |
-| **ADC** | `LHL_ADC_DualChannelSequencerInit()` | `.c` 内部注释掉了 `LHL_ADC_SetSync(ENABLE)`，且定序器写配置时会把 `INTERRUPT_CONTROL_0` 覆写为 0 | 调用后手动补 `LHL_ADC_SetSync(ENABLE)` + 双路 `LHL_ADC_DMACmd()`；配置与接收数组必须 `__ALIGN(128)`（单路定序器 `__ALIGN(32)`）；依赖 `DMA1_CH1_IRQn` 判完成 |
+| **ADC** | `ADC_InitTypeDef.Reference` | `.h` 注释误写“单位 V”，但 `LHL_ADC_GetTemperature()` 公式 `3022000.0f / Reference` 强制要求 **mV** | 测温用 **mV**（如 `2500.0f`）；注意同一字段 `LHL_ADC_GetVoltage()` 按**伏**使用，两函数不可共用同一 Reference 取值，照“一律传 mV”执行电压换算会错 1000 倍；片温测量必须满足 `ADC_1` + `TEMPP/TEMPN` + `ADC_PGA_GAIN_1` + `ADC_CODE_BIPOLAR`；RTD 比例测量填 `Rref` 欧姆值 |
+| **ADC** | `LHL_ADC_DualChannelSequencerInit()` | `.c` 内部注释掉了 `LHL_ADC_SetSync(ENABLE)`，且定序器写配置时会把 `INTERRUPT_CONTROL_0` 覆写为 RESET 值 `0x4` | 调用后手动补 `LHL_ADC_SetSync(ENABLE)` + 双路 `LHL_ADC_DMACmd()`；配置与接收数组必须 `__ALIGN(128)`（单路定序器 `__ALIGN(32)`）；依赖 `DMA1_CH1_IRQn` 判完成 |
 | **ADC** | `LHL_ADC_StopBurnoutCurrent(ADCx)` | 清除了双路共用的 `BURNOUT_STRENTH_Msk`，停其中一路会把另一路强度也清零 | 双路共用断线检测时，停用一路后须重新配置另一路 |
 | **ADC** | `LHL_ADC_StartBiasVoltage()` / 可选辅助 API | `IEXC`/`Burnout`/`Bias`/`TempSensor` 等按需可选辅助函数不自动开 `AFEEN` 时钟；`StartBiasVoltage` 直接整体覆写 `IO_CONTROL_VBIAS` | 仅在业务需要时按需启用；若启用，必须放在 `LHL_REF_Init()` 或 `LHL_ADC_Init()` 之后调用；多脚偏置需按位或一次性传入 |
 | **DMA** | `LHL_DMA_ITConfig(h, it, DISABLE)` | `.c` 漏写 `~`（写成 `reg->DMA_DESN_CSR &= DMA_IT;`），会把 `ESG`/`DREQ`/`MAJORELINK` 等全部控制位误清零 | 严禁传 `DISABLE`；改用 `NVIC_DisableIRQ()` 或直接 `((DMA_DES_N_TypeDef *)(DMA_DES_N_BASE + 32u * ch))->DMA_DESN_CSR &= ~DMA_IT;` |
@@ -27,10 +27,10 @@
 | **TIM** | `LHL_TIM_OC_Init(..., TIM_CHANNEL_2)` | `.c` 配置 CH2 时仍硬编码写 `TIMx->CCR1 = Pulse` | 配完 CH2 后立即补调 `LHL_TIM_OC_SetCompare(TIMx, TIM_CHANNEL_2, pulse)`，且不要在其后依赖未重设的 CH1 `CCR1` |
 | **TIM** | `LHL_TIM_OC_Stop(TIMx, ch)` | 内部会关闭整个定时器计数 `CEN` | 仅需关单通道输出时改用 `LHL_TIM_OC_Cmd(TIMx, ch, DISABLE)` |
 | **BTIM** | `LHL_BTIM_Stop(BTIMER)` / `GetPending(BTIMER)` | `Stop(BTIMER)` 把 `&=` 误写成 `%=` 无法停 `BTIMER_1`；`GetPending(BTIMER)` 落入 `else` 分支错读 `TFLG_0` | 停止级联模式分别调 `LHL_BTIM_Stop(BTIMER_0); LHL_BTIM_Stop(BTIMER_1);`；级联中断内传 `BTIMER_1` |
-| **XLINK** | `LHL_XLINK_Init()` 配 `XLINK0_OUTPUT_LPTIM2_CL` | 函数内部用 `& 0x0F` 截断偏移，导致 `0x0010` 变成 `0x00`，实际误写 `ED0` | 直接写 `pCROSSLINK->CROSS_LINK0_SEL4 = (pCROSSLINK->CROSS_LINK0_SEL4 & ~0x1FU) | (uint32_t)input;`（见 `docs/26_LH32M0G_XLINK.md` §5.4） |
+| **XLINK** | `LHL_XLINK_Init()` 配 `XLINK0_OUTPUT_LPTIM2_CL` | 函数内部用 `& 0x0F` 截断偏移，导致 `0x0010` 变成 `0x00`，实际误写 `ED0` | 直接写 `pCROSSLINK->CROSS_LINK0_SEL4 = (pCROSSLINK->CROSS_LINK0_SEL4 & ~0x1FU) | ((uint32_t)input & 0x1FU);`（见 `docs/26_LH32M0G_XLINK.md` §5.4） |
 | **RCC** | `GetSystemClockFreq()` / `GetClocksFreq()` / `CalibrateHSI()` / `ClockConfig(LSE)` | 前两者漏写 `>> RCC_CFGR_SWS_Pos`，切非 HSI 时钟源算错并反写 `SystemCoreClock`；`CalibrateHSI(32000000)` `uint32_t` 乘法溢出；`ClockConfig(LSE)` 按位与误把 `P1.0` 配成 `EXTCLKIN`；`ITConfig(uint8_t)` 截断 `0x100` | 用 `SystemCoreClockUpdate()` + `GetHCLK/PCLK1/PCLK2Freq()`；校准缩放至 `<= 16MHz`；切 LSE 若 `P1.0` 已占用改底层 `SYSCLKConfig`；切频后补 `LHL_SetTickReload(SystemCoreClock)` |
 | **MIO** | `LHL_MIO_UARTInit()` / `pMIO` | `DISABLE` 分支把 `TIMCTL` 误写成 `SHIFTCTL`；`lh32m0g3x.h` 的 `pMIO` 指向已删除的 `MIO_TypeDef` 直接编译报错 | 寄存器基址必须用 `lh32m0g3x_mio.h` 的 **`MIO`**；单向模拟 UART 时，禁用方向的 Timer 索引应避开有效 Shifter |
-| **SPI** | `LHL_SPI_ITConfig(pSPIx, it1 \| it2, ...)` | 源码用 `==` 匹配单个枚举而非按位与，合并传入会丢失 `RXNE` 等中断 | 逐个中断源分开调用 `LHL_SPI_ITConfig()` |
+| **SPI** | `LHL_SPI_ITConfig(pSPIx, it1 \| it2, ...)` | 源码用编码字节 `itpos = SPI_IT >> 4` 位置解码（形参是单值编码而非位标志集），合并传入会丢失 `RXNE` 等中断 | 逐个中断源分开调用 `LHL_SPI_ITConfig()` |
 | **DAC** | `LHL_DAC_Init(&DAC_Init)` | 8 个结构体字段无掩码左移按位或后整字覆写 `pDAC->CTRL`，未初始化栈垃圾会污染控制位，且会原地改写结构体 | 调用前必须 `memset(&DAC_Init, 0, sizeof(DAC_Init))` 并显式赋值全部 8 个字段，不可传 `const` 结构体 |
 | **MCAL** | `MACL_*mul*()` | 未开 `MCALEN` 时钟、无返回值、内部调 `printf`、未加 `volatile` | 生产环境使用 `docs/30_LH32M0G_MCAL.md` 安全封装；**禁用** `lh32m0g3x.h` 末尾错误的 `ADDR_MACL_* (0x400234xx)`，正确基址是 `pMACL (0x40024000)` |
 
@@ -53,7 +53,7 @@
 - **POWER**：`PWR_MODE_SPECIAL`
 - **MIO / common**：`MIO_SetShifterConfig`、`MIO_SetTimerConfig`、`MIO_GetShifterBufferAddress`、`MIO_RegisterHandleIRQ`、`MIO_UnregisterHandleIRQ`、`MIO_SetPinConfig`、`SDK_Malloc`、`SDK_Free`、`SDK_DelayAtLeastUs`
 - **OWI**：不存在 `lh32m0g3x_owi.c` 与任何 `LHL_OWI_*` 函数
-- **GPIO**：`GPIO_Speed_2MHz/25MHz/50MHz/100MHz`（未定义兼容宏）、`GPIO_PIN_8~15`、`GPIO_PIN_All`
+- **GPIO**：`GPIO_PIN_8~15`、`GPIO_PIN_All`、`GPIO_Speed_2/25/50/100MHz` 在 `gpio.h` 均有定义（gpio.h:44-47、108-116），**不在禁用之列**；本芯片各端口无对应物理脚，引用前按端口核对
 
 ---
 
@@ -88,3 +88,25 @@
 | **`printf` 无任何输出** | 1. 误用 `USE_LHL_PRINTF`（应为 `LHL_UART_PRINTF`）；2. Keil 未勾选 `Use MicroLIB`；3. 波特率不满足 `< PCLKx / 16` |
 | **RS485 发送最后 1~2 字节丢失/乱码** | 只判断了 `TXE`/`THRE` 就拉低 DE/RE，必须轮询等待 `LHL_UART_GetFlag(pUARTx, UART_FLAG_TEMT) == SET` |
 | **链接报错 Undefined symbol `LHL_MIO_*` / `LHL_XLINK_*` / `qfp_*`** | `Template_Minimal.uvprojx` 的 `lhl` 组默认不含 `lh32m0g3x_mio.c`、`lh32m0g3x_xlink.c` 与 `qfplib-m0-full.a`，需手动加入工程组 |
+
+---
+
+## 6. 七遍复核增补（原文档未载，2026-12-04 七遍复核发现）
+
+> 来源：2026-12-04 对本仓 SDK 源码 + Reference Manual CN PreB 的七遍复核（源码三遍 + 手册对账一遍 + 定义层/流程级/反向查三遍），见 `SDK_errata_七遍复核总结_2026-12-04.md`。以下条目原文档未载，补入后才无盲区；其中 DMA CopyTCD 一条最实。
+
+| 模块 | 新增发现 | 依据 | 应对 |
+| :--- | :--- | :--- | :--- |
+| **DMA** | `LHL_DMA_CopyTCD` 先写 CSR、后写 BITER，带 Auto_Start 的 TCD 装载即被激活，大循环次数按 BITER 旧残值执行 | 手册 §7.5 明注 START 位必须最后写；SG 模式 `GenerateTCD` 会把 Auto_Start 打进 CSR，Init 的 SG 路径正用 CopyTCD 装载 | 装载 TCD 时先写 BITER、最后写 CSR（含 START）；或避开 SG + Auto_Start 组合 |
+| **I2C** | `LHL_I2C_Write` 只等 TXE 不等 BTF 就发 STOP，末字节有时序违规/被截风险；Read 路径等 BTF 的代码还被注释掉 | 手册 §21 要求 EV8_2（BTF 置位、末字节真正发完）时安排 STOP | 发 STOP 前轮询等 BTF 置位 |
+| **PWR** | 深睡进入序列不清 EXTI_PR 与 RTC 闹钟标志 | 手册 §3.3.2.1 明文不清则进入流程被跳过、程序继续运行；`LHL_PWR_SetPowerMode`/`LHL_PWR_EnterSleep` 均未清 | 调 `LHL_PWR_EnterSleep` 前自行清一遍 EXTI_PR 与 RTC 闹钟标志（归属 SDK 缺步还是应用层，两遍判断不一，事实一致） |
+| **RCC** | `LHL_RCC_ClockConfig` 切 LSE/LSI 前不使能、不等就绪，单独切低速时钟必然超时，且 SW 留在未就绪目标源上不回滚 | 函数内无 LSEON/LSERDY 等待 | 切 LSE/LSI 前先调 `LHL_RCC_LSEConfig`（本身合规）使能并等就绪，再调 ClockConfig |
+| **LPTIM** | `LHL_LPTIM_Start`/`PWM_Start` 运行中改 CMR 不查 TCF | 手册 §16 要求启用后只有 CSR[TCF]=1 才能改 CMR | 运行中调周期/占空比前先等 TCF=1；首次启动无碍 |
+| **SPI** | `LHL_SPI_Init` 全程不清 SPE，CR1 保留掩码 0x3040 恰含 SPE 位；对已使能的口重配改 CPOL/CPHA 时违规 | 手册 §19 明文“改变 CPOL/CPHA 前必须先清 SPE” | 重配前先清 SPE；冷启动首次 Init 无碍 |
+| **FLASH** | `LHL_FLASH_Program` 的中断问题比 §1 写的更糟：PRIMASK 在第一个字的等待循环里就被恢复，从第二个字起写 Flash 是在中断开启状态下执行，与函数头“写入过程关闭全局中断”自述矛盾；且 Timeout 是全程共享预算 | flash.c:104-151；手册 §2.5.3.1 编程期间读 Flash 会被暂停 | 见 §1 FLASH 行替代方案（`FLASH_ProgramWords_Safe()`）；勿依赖该函数返回的 `LHL_OK`，须回读校验 |
+| **ADC** | `LHL_ADC_DualChannelSequencerInit` 的 Dummy 赋值不止冲 `INTERRUPT_CONTROL_0`，还把每步的 CONFIGURATION_0、CONFIGURATION_1、FILTER_1 统一覆写为当前活寄存器值 | adc.c 定序器写配置循环 | 配置数组里预置的逐通道配置会被冲掉，调用后须重填逐通道配置 |
+| **DAC** | `LHL_DAC_Init` 组合值不含 DAC_EN，只调 Init 不调 `LHL_DAC_Start` 不会出波形；Init 开头清 EN 的一句被随后的整字覆写抵消，是死代码 | 手册 §13.3 每个输出模式都要求 DAC_EN=1 | 调完 Init 必须调 `LHL_DAC_Start` 才输出 |
+| **ADC** | 手册 §12.3.2.6.2 的失调/增益校准流程（OFFSET_x/GAIN_x）在 SDK 中无任何 API，Init 也不写 OFFSET/GAIN | adc.c/.h 从不引用这两个寄存器组，InitTypeDef 无对应字段 | 要校准只能绕过 SDK 直写寄存器 |
+| **头文件潜伏点** | `GPIO_SMT_RESET` 写 0，手册为 **0xFF**（260 个 RESET 宏中唯一错的一个）；`GPIO_TypeDef.INT_SEL` 结构体偏移 0x3C，手册为 **0x13C**；LPTIM 的 RCR、MIO 六组缓冲寄存器结构体缺失；只读/只写寄存器在结构体里一律标 `__RW`，无编译期防护 | 手册寄存器表 vs 器件头文件全量对账 | 按 `GPIO_SMT_RESET` 写 DeInit 会清掉 8 脚施密特使能；`pGPIOx->INT_SEL` 是陷阱，用厂家 `INT_SEL_ADDR`/`pINT_SEL` 旁路；缺失寄存器只能自算地址使用 |
+
+**口径注脚**：§5“IWDG 约 20 秒”是 LSI 32kHz 标称值（实算 19.97 秒）；手册表 34 按 40kHz 算约 16 秒，LSI 实际散布 30~60kHz 对应超时约 10.6~21.3 秒，以实测为准。
