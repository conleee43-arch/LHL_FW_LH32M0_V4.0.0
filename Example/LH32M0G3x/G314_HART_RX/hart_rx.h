/******************************************************************************
 * 版权所有：苏州领慧立芯科技有限公司
 * Copyright (c) 2020-2025 Suzhou Legendsemi Technology Co., Ltd.
 ******************************************************************************
 * All rights reserved. Distributed under MIT license.
 * The file is encoded in UTF-8 without signature.
 ******************************************************************************/

/* Define to prevent recursive inclusion -------------------------------------*/
#ifndef __HART_RX_H
#define __HART_RX_H

#ifdef __cplusplus
extern "C" {
#endif

/* Includes ------------------------------------------------------------------*/
#include "lh32m0xx_lhl.h"

/* Exported define -----------------------------------------------------------*/
/* HART 物理接口引脚定义 (pGPIO0, 对应 LHE2700 modem) */
#define HART_RX_PORT                pGPIO0
#define HART_RX_CD_PIN              GPIO_PIN_0  /* P0.0: modem pin 6, CD 载波检测输入 (高=检测到载波) */
#define HART_RX_RXD_PIN             GPIO_PIN_1  /* P0.1: modem pin 10, SIN0 解调输入 */
#define HART_RX_TXD_PIN             GPIO_PIN_2  /* P0.2: modem pin 7, SOUT0 空闲高 (只配不发) */
#define HART_RX_RTS_PIN             GPIO_PIN_3  /* P0.3: modem pin 8, 空闲高=解调开、调制关 */

/* 指示灯定义 (pGPIO2) */
#define HART_RX_LED_PORT            pGPIO2
#define HART_RX_LED_PIN             GPIO_PIN_0  /* P2.0: 推挽输出，拉低关灯，拉高点亮约 31uA */

/* UART0 与接收缓冲参数 (1200bps 8O1, APB2 / PCLK2 = 2MHz) */
#define HART_RX_UART                pUART0
#define HART_RX_BAUDRATE            (1200U)
#define HART_RX_BUF_SIZE            (64U)       /* 必须为 2 的幂 */
#define HART_RX_END_GAP_MS          (3U)        /* CD 回低且距末字节 >= 3ms 判定一包收完 */

/* Exported functions --------------------------------------------------------*/
LHL_StatusTypeDef hart_rx_init(void);
void hart_rx_poll(void);
void hart_rx_uart0_irq_handler(void);

#ifdef __cplusplus
}
#endif

#endif /* __HART_RX_H */

/*********************************End of File**********************************/
