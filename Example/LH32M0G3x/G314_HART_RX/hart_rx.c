/******************************************************************************
 * 版权所有：苏州领慧立芯科技有限公司
 * Copyright (c) 2020-2025 Suzhou Legendsemi Technology Co., Ltd.
 ******************************************************************************
 * All rights reserved. Distributed under MIT license.
 * The file is encoded in UTF-8 without signature.
 ******************************************************************************/

/* Includes ------------------------------------------------------------------*/
#include "hart_rx.h"

/* Private define ------------------------------------------------------------*/
#define HART_RX_BUF_MASK            (HART_RX_BUF_SIZE - 1U)
#define HART_RX_LINE_BUF_SIZE       (280U)
#define HART_RX_LSR_ERR_MASK        (UART_LSR_PE_Msk | UART_LSR_FE_Msk | UART_LSR_OE_Msk | UART_LSR_BI_Msk)

/* Private variables ---------------------------------------------------------*/
static uint8_t s_rx_buf[HART_RX_BUF_SIZE];
static volatile uint8_t s_rx_head = 0U;     /* 仅 ISR 递增，自由回绕 */
static volatile uint8_t s_rx_tail = 0U;     /* 仅主循环临界区内同步清零 */
static volatile uint32_t s_last_rx_tick = 0UL;
static volatile uint32_t s_err_fe = 0UL;
static volatile uint32_t s_err_pe = 0UL;
static volatile uint32_t s_err_oe = 0UL;
static volatile uint32_t s_err_bi = 0UL;
static char s_rx_line[HART_RX_LINE_BUF_SIZE];

/* Exported functions --------------------------------------------------------*/
/**
  * @brief  初始化 HART UART0 物理层接收（GPIO + UART0 1200bps 8O1 + NVIC + P2.0 LED）
  * @retval LHL_OK 成功，其他值表示初始化失败
  */
LHL_StatusTypeDef hart_rx_init(void)
{
    GPIO_InitTypeDef GPIO_InitStructure = {0};
    UART_InitTypeDef UART_InitStructure = {0};
    LHL_StatusTypeDef status;

    /* 1. 先使能 GPIO AHB 时钟，确保预置 OSET/OCLR 在切输出前即刻生效 */
    RCC_AHBPeriphClockCmd(RCC_AHBENR_GPIOEN_Msk, ENABLE);

    /* P0.3 (HART_RTS, modem pin 8): 先拉高再切推挽输出，切完再拉高一次 (高=解调开/调制关) */
    LHL_GPIO_SetPins(HART_RX_PORT, HART_RX_RTS_PIN);
    GPIO_InitStructure.Pin            = HART_RX_RTS_PIN;
    GPIO_InitStructure.Mode           = GPIO_MODE_OUTPUT_PP;
    GPIO_InitStructure.Current        = GPIO_CURRENT_4mA;
    GPIO_InitStructure.Pull           = GPIO_NOPULL;
    GPIO_InitStructure.SchmittTrigger = DISABLE;
    GPIO_InitStructure.Alternate      = GPIOx_AF_GPIO;
    LHL_GPIO_Init(HART_RX_PORT, &GPIO_InitStructure);
    LHL_GPIO_SetPins(HART_RX_PORT, HART_RX_RTS_PIN);

    /* P0.0 (HART_CD, modem pin 6): 输入 + 施密特 ENABLE + AF_GPIO，高=检测到载波 */
    GPIO_InitStructure.Pin            = HART_RX_CD_PIN;
    GPIO_InitStructure.Mode           = GPIO_MODE_INPUT;
    GPIO_InitStructure.Current        = GPIO_CURRENT_4mA;
    GPIO_InitStructure.Pull           = GPIO_NOPULL;
    GPIO_InitStructure.SchmittTrigger = ENABLE;
    GPIO_InitStructure.Alternate      = GPIOx_AF_GPIO;
    LHL_GPIO_Init(HART_RX_PORT, &GPIO_InitStructure);

    /* P0.1 (HART_RXD, modem pin 10): 输入 + 施密特 ENABLE + SIN0 */
    GPIO_InitStructure.Pin            = HART_RX_RXD_PIN;
    GPIO_InitStructure.Mode           = GPIO_MODE_INPUT;
    GPIO_InitStructure.Current        = GPIO_CURRENT_4mA;
    GPIO_InitStructure.Pull           = GPIO_NOPULL;
    GPIO_InitStructure.SchmittTrigger = ENABLE;
    GPIO_InitStructure.Alternate      = GPIO0_1_AF_SIN0;
    LHL_GPIO_Init(HART_RX_PORT, &GPIO_InitStructure);

    /* P0.2 (HART_TXD, modem pin 7): 先拉高再切推挽输出 SOUT0，空闲高只配不发防调制器误触发 */
    LHL_GPIO_SetPins(HART_RX_PORT, HART_RX_TXD_PIN);
    GPIO_InitStructure.Pin            = HART_RX_TXD_PIN;
    GPIO_InitStructure.Mode           = GPIO_MODE_OUTPUT_PP;
    GPIO_InitStructure.Current        = GPIO_CURRENT_4mA;
    GPIO_InitStructure.Pull           = GPIO_NOPULL;
    GPIO_InitStructure.SchmittTrigger = DISABLE;
    GPIO_InitStructure.Alternate      = GPIO0_2_AF_SOUT0;
    LHL_GPIO_Init(HART_RX_PORT, &GPIO_InitStructure);

    /* P2.0 LED: 先 ResetPins 拉低关灯，再切推挽输出 (拉高点亮约 31uA) */
    LHL_GPIO_ResetPins(HART_RX_LED_PORT, HART_RX_LED_PIN);
    GPIO_InitStructure.Pin            = HART_RX_LED_PIN;
    GPIO_InitStructure.Mode           = GPIO_MODE_OUTPUT_PP;
    GPIO_InitStructure.Current        = GPIO_CURRENT_4mA;
    GPIO_InitStructure.Pull           = GPIO_NOPULL;
    GPIO_InitStructure.SchmittTrigger = DISABLE;
    GPIO_InitStructure.Alternate      = GPIOx_AF_GPIO;
    LHL_GPIO_Init(HART_RX_LED_PORT, &GPIO_InitStructure);
    LHL_GPIO_ResetPins(HART_RX_LED_PORT, HART_RX_LED_PIN);

    /* 2. 复位软件接收缓冲与错误计数 */
    s_rx_head      = 0U;
    s_rx_tail      = 0U;
    s_last_rx_tick = 0UL;
    s_err_fe       = 0UL;
    s_err_pe       = 0UL;
    s_err_oe       = 0UL;
    s_err_bi       = 0UL;

    /* 3. 配置 UART0: 1200bps, 8 数据位, 1 停止位, 奇校验, 无流控 */
    UART_InitStructure.UART_BaudRate             = HART_RX_BAUDRATE;
    UART_InitStructure.UART_WordLength           = UART_WordLength_8b;
    UART_InitStructure.UART_StopBits             = UART_StopBits_1;
    UART_InitStructure.UART_Parity               = UART_Parity_Odd;
    UART_InitStructure.USART_HardwareFlowControl = 0U;
    status = LHL_UART_Init(HART_RX_UART, &UART_InitStructure);
    if (status != LHL_OK)
    {
        return status;
    }

    /* 先关全部 UART0 中断，用 LSR.DR + ReadData 清空 RBR，再读 LSR 消残留状态 */
    LHL_UART_ITConfig(HART_RX_UART,
                      UART_IT_ERBFI | UART_IT_ETBEI | UART_IT_ELSI | UART_IT_EDSSI,
                      DISABLE);
    while ((HART_RX_UART->LSR & UART_FLAG_DR) != 0U)
    {
        (void)LHL_UART_ReadData(HART_RX_UART);
    }
    (void)HART_RX_UART->LSR;

    /* 仅使能 ERBFI + ELSI，ETBEI / EDSSI 保持 DISABLE */
    LHL_UART_ITConfig(HART_RX_UART, UART_IT_ERBFI | UART_IT_ELSI, ENABLE);

    /* 4. 使能 UART0 NVIC 中断 */
    NVIC_SetPriority(UART0_IRQn, 1U);
    NVIC_EnableIRQ(UART0_IRQn);

    return LHL_OK;
}

/**
  * @brief  UART0 中断服务处理函数 (由 lh32m0xx_it.c::UART0_IRQHandler 调用)
  */
void hart_rx_uart0_irq_handler(void)
{
    uint32_t iid = HART_RX_UART->IIR & UART_IIR_IID_Msk;
    uint32_t lsr;
    uint32_t err;
    uint8_t byte;

    if (iid == 0x07U)
    {
        /* Busy Detect: 读 USR 清除 */
        (void)HART_RX_UART->USR;
        return;
    }

    /* 严格先读 LSR 快照再读 RBR，避免读 RBR 清除 LSR 错误标志 */
    lsr = HART_RX_UART->LSR;
    err = lsr & HART_RX_LSR_ERR_MASK;

    if ((lsr & UART_LSR_DR_Msk) != 0U)
    {
        byte = LHL_UART_ReadData(HART_RX_UART);
        if (err != 0U)
        {
            if ((err & UART_LSR_FE_Msk) != 0U) { s_err_fe++; }
            if ((err & UART_LSR_PE_Msk) != 0U) { s_err_pe++; }
            if ((err & UART_LSR_OE_Msk) != 0U) { s_err_oe++; }
            if ((err & UART_LSR_BI_Msk) != 0U) { s_err_bi++; }
        }
        else
        {
            if ((uint8_t)(s_rx_head - s_rx_tail) < HART_RX_BUF_SIZE)
            {
                s_rx_buf[s_rx_head & HART_RX_BUF_MASK] = byte;
                s_rx_head++;
            }
            else
            {
                s_err_oe++;
            }
            s_last_rx_tick = LHL_GetTick();
        }
    }
    else if (err != 0U)
    {
        if ((err & UART_LSR_FE_Msk) != 0U) { s_err_fe++; }
        if ((err & UART_LSR_PE_Msk) != 0U) { s_err_pe++; }
        if ((err & UART_LSR_OE_Msk) != 0U) { s_err_oe++; }
        if ((err & UART_LSR_BI_Msk) != 0U) { s_err_bi++; }
    }
    else if (iid == 0x00U)
    {
        /* Modem 状态中断兜底读 MSR */
        (void)HART_RX_UART->MSR;
    }
    else
    {
        /* 无其他待处理源 */
    }
}

/**
  * @brief  主循环轮询收包：缓冲非空且 CD 回低且距末字节 >= 3ms 时打印整包并翻转 P2.0
  */
void hart_rx_poll(void)
{
    uint8_t pkt_buf[HART_RX_BUF_SIZE];
    uint8_t pkt_len = 0U;
    uint32_t fe = 0UL;
    uint32_t pe = 0UL;
    uint32_t oe = 0UL;
    uint32_t bi = 0UL;
    uint8_t tail;
    uint8_t i;
    int pos;
    int ret;

    if (s_rx_head == s_rx_tail)
    {
        return;
    }

    if (LHL_GPIO_ReadPin(HART_RX_PORT, HART_RX_CD_PIN) != GPIO_PIN_RESET)
    {
        return;
    }

    if ((uint32_t)(LHL_GetTick() - s_last_rx_tick) < HART_RX_END_GAP_MS)
    {
        return;
    }

    /* 临界区二次确认并原子取出整包，防止与 UART0_IRQHandler 并发竞态 */
    NVIC_DisableIRQ(UART0_IRQn);
    __LHL_DSB;
    __LHL_ISB;

    if ((s_rx_head == s_rx_tail) ||
        (LHL_GPIO_ReadPin(HART_RX_PORT, HART_RX_CD_PIN) != GPIO_PIN_RESET) ||
        ((uint32_t)(LHL_GetTick() - s_last_rx_tick) < HART_RX_END_GAP_MS))
    {
        NVIC_EnableIRQ(UART0_IRQn);
        return;
    }

    tail = s_rx_tail;
    pkt_len = (uint8_t)(s_rx_head - tail);
    if (pkt_len > HART_RX_BUF_SIZE)
    {
        pkt_len = HART_RX_BUF_SIZE;
    }
    for (i = 0U; i < pkt_len; i++)
    {
        pkt_buf[i] = s_rx_buf[(uint8_t)(tail + i) & HART_RX_BUF_MASK];
    }
    s_rx_tail = s_rx_head;

    fe = s_err_fe;
    pe = s_err_pe;
    oe = s_err_oe;
    bi = s_err_bi;
    s_err_fe = 0UL;
    s_err_pe = 0UL;
    s_err_oe = 0UL;
    s_err_bi = 0UL;

    NVIC_EnableIRQ(UART0_IRQn);

    /* 单行拼接：RX[N]: HH HH... [FE=x PE=x OE=x [BI=x]]\n，一次 printf 输出防与 ADC 插行 */
    pos = snprintf(s_rx_line, sizeof(s_rx_line), "RX[%u]:", (unsigned int)pkt_len);
    if (pos < 0)
    {
        pos = 0;
    }
    for (i = 0U; (i < pkt_len) && ((size_t)pos < (sizeof(s_rx_line) - 1U)); i++)
    {
        ret = snprintf(&s_rx_line[pos], sizeof(s_rx_line) - (size_t)pos,
                       " %02X", (unsigned int)pkt_buf[i]);
        if (ret > 0)
        {
            pos += ret;
            if ((size_t)pos >= sizeof(s_rx_line))
            {
                pos = (int)(sizeof(s_rx_line) - 1U);
            }
        }
    }

    if (((fe | pe | oe | bi) != 0UL) && ((size_t)pos < (sizeof(s_rx_line) - 1U)))
    {
        ret = snprintf(&s_rx_line[pos], sizeof(s_rx_line) - (size_t)pos,
                       " FE=%lu PE=%lu OE=%lu",
                       (unsigned long)fe, (unsigned long)pe, (unsigned long)oe);
        if (ret > 0)
        {
            pos += ret;
            if ((size_t)pos >= sizeof(s_rx_line))
            {
                pos = (int)(sizeof(s_rx_line) - 1U);
            }
        }
        if ((bi != 0UL) && ((size_t)pos < (sizeof(s_rx_line) - 1U)))
        {
            ret = snprintf(&s_rx_line[pos], sizeof(s_rx_line) - (size_t)pos,
                           " BI=%lu", (unsigned long)bi);
            if (ret > 0)
            {
                pos += ret;
                if ((size_t)pos >= sizeof(s_rx_line))
                {
                    pos = (int)(sizeof(s_rx_line) - 1U);
                }
            }
        }
    }

    if ((size_t)pos < (sizeof(s_rx_line) - 1U))
    {
        s_rx_line[pos++] = '\n';
        s_rx_line[pos] = '\0';
    }
    else
    {
        s_rx_line[sizeof(s_rx_line) - 2U] = '\n';
        s_rx_line[sizeof(s_rx_line) - 1U] = '\0';
    }

    printf("%s", s_rx_line);
    LHL_GPIO_TogglePin(HART_RX_LED_PORT, HART_RX_LED_PIN);
}

/*********************************End of File**********************************/
