/******************************************************************************
 * 版权所有：苏州领慧立芯科技有限公司
 * Copyright (c) 2020-2025 Suzhou Legendsemi Technology Co., Ltd.
 ******************************************************************************
 * All rights reserved. Distributed under MIT license.
 * The file is encoded in UTF-8 without signature.
 ******************************************************************************/

/* Includes ------------------------------------------------------------------*/
#include "lh32m0xx_lhl.h"

/* Private define ------------------------------------------------------------*/
#define GPIO_TOGGLE_INTERVAL_MS       500u

/* 默认保护 SWD 调试口 (P2.3=SWCLK, P2.4=SWDIO)；
 * 若量产或脱离调试器确实需要翻转 P2.3/P2.4，将其改为 1u */
#define GPIO_INCLUDE_SWD_PINS         0u

/* 芯片物理 GPIO 位宽为 8-bit (Pin 0~7)，严禁使用 GPIO_PIN_All 或 GPIO_PIN_8~15 */
#define GPIO0_DIGITAL_PINS            (GPIO_PIN_0 | GPIO_PIN_1 | GPIO_PIN_2 | GPIO_PIN_3 | \
                                       GPIO_PIN_4 | GPIO_PIN_5 | GPIO_PIN_6 | GPIO_PIN_7)
#define GPIO1_DIGITAL_PINS            (GPIO_PIN_0 | GPIO_PIN_1 | GPIO_PIN_2 | GPIO_PIN_3 | \
                                       GPIO_PIN_4 | GPIO_PIN_5 | GPIO_PIN_6 | GPIO_PIN_7)
#define GPIO2_DIGITAL_PINS            (GPIO_PIN_0 | GPIO_PIN_1 | GPIO_PIN_2)
#define GPIO2_SWD_PINS                (GPIO_PIN_3 | GPIO_PIN_4)

/* Global variables ----------------------------------------------------------*/
volatile uint32_t g_toggleCount = 0u;

/* Private declaration -------------------------------------------------------*/
void SystemClock_Config(void);
static void GPIO_AllDigitalOutput_Init(void);

/* Functions -----------------------------------------------------------------*/
int main(void)
{
    /* 上电后IWDG默认开启，若无处理约20秒后复位 */
    LHL_IWDG_Stop();

    /* 1. 配置系统时钟到16MHz (HCLK=PCLK1=PCLK2=16MHz) */
    SystemClock_Config();

    /* 2. 初始化SysTick，提供1mS时基 */
    LHL_SysTick_Init(LHL_TICK_PRIO_LOWEST);

    /* 3. 配置全部数字GPIO为推挽输出并初始化为低电平 */
    GPIO_AllDigitalOutput_Init();

    /* 4. 每间隔 500ms 同步翻转一次所有已配置的数字输出引脚 */
    while (1)
    {
        LHL_Delay(GPIO_TOGGLE_INTERVAL_MS);
        LHL_GPIO_TogglePin(pGPIO0, GPIO0_DIGITAL_PINS);
        LHL_GPIO_TogglePin(pGPIO1, GPIO1_DIGITAL_PINS);
        LHL_GPIO_TogglePin(pGPIO2, GPIO2_DIGITAL_PINS);
#if (GPIO_INCLUDE_SWD_PINS != 0u)
        LHL_GPIO_TogglePin(pGPIO2, GPIO2_SWD_PINS);
#endif
        g_toggleCount++;
    }
}

/* 初始化全部数字GPIO为推挽输出（默认保留 P2.3/P2.4 SWD 调试功能） */
static void GPIO_AllDigitalOutput_Init(void)
{
    GPIO_InitTypeDef GPIO_InitStructure;

    /* 复位所有端口到默认状态（不影响 SWD） */
    LHL_GPIO_DeInit();

    /* 显式清零并填充全部字段，避免栈随机值污染 DR/CON0 */
    memset(&GPIO_InitStructure, 0, sizeof(GPIO_InitStructure));
    GPIO_InitStructure.Mode           = GPIO_MODE_OUTPUT_PP;
    GPIO_InitStructure.Current        = GPIO_CURRENT_4mA;
    GPIO_InitStructure.Pull           = GPIO_NOPULL;
    GPIO_InitStructure.SchmittTrigger = DISABLE;
    GPIO_InitStructure.Alternate      = GPIOx_AF_GPIO;

    /* P0.0 ~ P0.7 */
    GPIO_InitStructure.Pin = GPIO0_DIGITAL_PINS;
    LHL_GPIO_Init(pGPIO0, &GPIO_InitStructure);
    LHL_GPIO_ResetPins(pGPIO0, GPIO0_DIGITAL_PINS);

    /* P1.0 ~ P1.7 */
    GPIO_InitStructure.Pin = GPIO1_DIGITAL_PINS;
    LHL_GPIO_Init(pGPIO1, &GPIO_InitStructure);
    LHL_GPIO_ResetPins(pGPIO1, GPIO1_DIGITAL_PINS);

    /* P2.0 ~ P2.2 */
    GPIO_InitStructure.Pin = GPIO2_DIGITAL_PINS;
    LHL_GPIO_Init(pGPIO2, &GPIO_InitStructure);
    LHL_GPIO_ResetPins(pGPIO2, GPIO2_DIGITAL_PINS);

#if (GPIO_INCLUDE_SWD_PINS != 0u)
    /* 释放 SWD 之前留出 2000ms 救砖窗口；P2.3/P2.4 须使用 AF1 (GPIO2_3_AF_GPIO) */
    LHL_Delay(2000u);
    GPIO_InitStructure.Pin       = GPIO2_SWD_PINS;
    GPIO_InitStructure.Alternate = GPIO2_3_AF_GPIO; /* 与 GPIO2_4_AF_GPIO 同为 1 */
    LHL_GPIO_Init(pGPIO2, &GPIO_InitStructure);
    LHL_GPIO_ResetPins(pGPIO2, GPIO2_SWD_PINS);
#endif
}

/* 使用内部HSI时钟，将HCLK/APB时钟统一配置到16MHz */
void SystemClock_Config(void)
{
    RCC_ClockInitTypeDef Clock_InitStructure;

    Clock_InitStructure.SYSCLKSource   = RCC_SYSCLK_SRC_HSI_DIV2; /* 32MHz HSI / 2 = 16MHz */
    Clock_InitStructure.AHBCLKDivider  = RCC_SYSCLK_DIV1;         /* HCLK = 16MHz */
    Clock_InitStructure.APB1CLKDivider = RCC_HCLK_DIV1;           /* PCLK1 = HCLK = 16MHz */
    Clock_InitStructure.APB2CLKDivider = RCC_HCLK_DIV1;           /* PCLK2 = HCLK = 16MHz */

    if (LHL_RCC_ClockConfig(&Clock_InitStructure, LHL_NRM_TIMEOUT) != LHL_OK)
    {
        while (1)
        {
        }
    }
}

/*********************************End of File**********************************/
