<# LH32M0G3x project static check: strip comments, match banned symbols / SDK errata / spelling traps / BOM / IWDG / uvprojx linkage.
   Usage: Check-Lh32Project.ps1 -ProjectDir <dir> [-Strict]
   Exit: 0 clean (Strict: warnings also fail); 1 errors (or Strict warnings); 2 bad args/dir #>
[CmdletBinding()] param([Parameter(Mandatory=$true,Position=0)][string]$ProjectDir,[switch]$Strict)
$ErrorActionPreference='Stop'
if(-not (Test-Path $ProjectDir -PathType Container)){ Write-Error "Project directory not found: $ProjectDir"; exit 2 }
$root=(Resolve-Path $ProjectDir).Path
$script:Findings=[System.Collections.Generic.List[object]]::new()
function Add-Finding($Sev,$Id,$File,$Line,$Msg,$Fix){
  $script:Findings.Add([PSCustomObject]@{Severity=$Sev;RuleId=$Id;File=$File;Line=$Line;Message=$Msg;Fix=$Fix}) }
# Strip comments preserving line numbers: char state machine, string/char literals untouched
function Remove-CComments([string]$Text){
  $sb=[Text.StringBuilder]::new($Text.Length); $st='code'
  for($i=0;$i -lt $Text.Length;$i++){
    $ch=$Text[$i]; $nx=if($i+1 -lt $Text.Length){$Text[$i+1]}else{[char]0}
    switch($st){
      'block'{ if($ch -eq '*' -and $nx -eq '/'){[void]$sb.Append('  ');$i++;$st='code'}
               elseif($ch -in "`r","`n"){[void]$sb.Append($ch)}else{[void]$sb.Append(' ')} }
      'line' { if($ch -in "`r","`n"){[void]$sb.Append($ch);$st='code'}else{[void]$sb.Append(' ')} }
      'str'  { [void]$sb.Append($ch)
               if($ch -eq '\' -and $i+1 -lt $Text.Length){[void]$sb.Append($nx);$i++}
               elseif($ch -eq '"'){$st='code'} }
      'char' { [void]$sb.Append($ch)
               if($ch -eq '\' -and $i+1 -lt $Text.Length){[void]$sb.Append($nx);$i++}
               elseif($ch -eq "'"){$st='code'} }
      default{ if($ch -eq '/' -and $nx -eq '*'){[void]$sb.Append('  ');$i++;$st='block'}
               elseif($ch -eq '/' -and $nx -eq '/'){[void]$sb.Append('  ');$i++;$st='line'}
               else{ [void]$sb.Append($ch)
                     if($ch -eq '"'){$st='str'}elseif($ch -eq "'"){$st='char'} } }
    }
  }
  $sb.ToString()
}
function Get-Line([string]$Text,[int]$Idx){ if($Idx -le 0){1}else{[regex]::Matches($Text.Substring(0,$Idx),"`n").Count+1} }
$patternRules = @(
    # Unimplemented / commented-out symbols in LHL V4.0.0
    @{ Sev = 'ERROR'; Id = 'UNIMPL-UART-FLUSH'; Pat = '\bLHL_UART_FlushData\s*\('; Msg = 'LHL_UART_FlushData() is declared in .h but commented out in .c (linker error).'; Fix = 'Drain RX with: while (pUARTx->LSR & UART_FLAG_DR) { (void)LHL_UART_ReadData(pUARTx); }' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-ADC-MV'; Pat = '\bLHL_ADC_GetmVoltage\s*\('; Msg = 'LHL_ADC_GetmVoltage() is not implemented in .c.'; Fix = 'Use LHL_ADC_GetVoltage() (Reference in V returns V, in mV returns mV; do not share Reference with LHL_ADC_GetTemperature() which requires mV).' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-ADC-SEQ0'; Pat = '\bLHL_ADC_ChannelSequencer0Init\s*\('; Msg = 'LHL_ADC_ChannelSequencer0Init() is deprecated/unimplemented.'; Fix = 'Use LHL_ADC_SingleChannelSequencerInit() or DualChannelSequencerInit().' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-DMA-SGA'; Pat = '\bLHL_DMA_SGAInit\s*\('; Msg = 'LHL_DMA_SGAInit() is commented out in .c (linker error).'; Fix = 'Use LHL_DMA_Init() with Mode = DMA_SCATTER_GATHER_MODE.' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-SPI-TXRX'; Pat = '\bLHL_SPI_(Transmit|Receive)\s*\('; Msg = 'LHL_SPI_Transmit()/Receive() are unimplemented in .c (linker error).'; Fix = 'Use LHL_SPI_TransmitReceive() or SPI_FLAG_TXE/RXNE polling.' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-I2C-CFG'; Pat = '\bLHL_I2C_Config\s*\('; Msg = 'LHL_I2C_Config() is unimplemented in .c (linker error).'; Fix = 'Use LHL_I2C_Init(I2C_HandleTypeDef*).' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-LPTIM-PWM'; Pat = '\bLHL_LPTIM_PWM_Init\s*\('; Msg = 'LHL_LPTIM_PWM_Init() is unimplemented in .c (linker error).'; Fix = 'Use LHL_LPTIM_Init() + LHL_LPTIM_PWM_Start().' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-LPTIM-STM32'; Pat = '\bLPTIM_(OC_ConfigTypeDef|IC_ConfigTypeDef|FLAG_|IT_|DMA_|TRIGSOURCE_)\w*\b'; Msg = 'Leftover STM32 LPTIM symbols do not match LH32M0G3x CSR/PSR/CMR/ARR registers.'; Fix = 'Use pLPTIMx->CSR/CMR/ARR and LHL_LPTIM_* APIs (see docs/20_LH32M0G_LPTIM.md).' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-RCC-DEINIT'; Pat = '\b(LHL_RCC_DeInit|RCC_BackupResetCmd)\s*\('; Msg = 'LHL_RCC_DeInit()/RCC_BackupResetCmd() are unimplemented in .c.'; Fix = 'Remove call or use documented RCC reset registers.' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-IWDG-FLAG'; Pat = '\bIWDG_GetFlagStatus\s*\('; Msg = 'IWDG_GetFlagStatus() is commented out/unimplemented.'; Fix = 'Check pIWDG->SR & (IWDG_SR_PVU_Msk | IWDG_SR_RVU_Msk) directly.' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-BTIM-CNT'; Pat = '\bLHL_BTIM_GetCounter\s*\('; Msg = 'LHL_BTIM_GetCounter() is commented out/unimplemented.'; Fix = 'Read pBTIM->CVAL_0 or pBTIM->CVAL_1 directly.' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-TIM-LEGACY'; Pat = '\b(LHL_TIM_IC_Start|LHL_TIM_OC_Start|TIM_PWMIConfig|TIM_EncoderInterfaceConfig|TIM_ETRClockMode[12]Config)\s*\('; Msg = 'Deprecated/unimplemented TIM function.'; Fix = 'Use LHL_TIM_IC_Init/OC_Init/SMInit + LHL_TIM_Start().' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-TIM-EXT2'; Pat = '\bTIM_SLAVEMODE_EXTERNAL2\b'; Msg = 'TIM_SLAVEMODE_EXTERNAL2 is commented out in header.'; Fix = 'Use TIM_SLAVEMODE_EXTERNAL1 or supported slave modes.' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-PWR-SPEC'; Pat = '\bPWR_MODE_SPECIAL\b'; Msg = 'PWR_MODE_SPECIAL is deprecated and removed in V4.0.0.'; Fix = 'Use PWR_MODE_SLEEP / DEEP_SLEEP_1 / DEEP_SLEEP_2 / SNOOZE / SHUTDOWN.' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-MIO-FLEXIO'; Pat = '\b(MIO_SetShifterConfig|MIO_SetTimerConfig|MIO_GetShifterBufferAddress|MIO_RegisterHandleIRQ|MIO_UnregisterHandleIRQ|MIO_SetPinConfig)\s*\('; Msg = 'Old FlexIO-style MIO_* API is unimplemented in .c (linker error).'; Fix = 'Use LHL_MIO_* APIs or MIO->... registers.' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-SDK-COMMON'; Pat = '\b(SDK_Malloc|SDK_Free|SDK_DelayAtLeastUs)\s*\('; Msg = 'sdk_mio_common.h helper has no .c implementation.'; Fix = 'Use LHL_Delay_uS() instead of SDK_DelayAtLeastUs().' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-OWI-FUNC'; Pat = '\bLHL_OWI_\w+\s*\('; Msg = 'No LHL_OWI_* functions exist (lh32m0g3x_owi.c is absent).'; Fix = 'Use GPIO open-drain bit-banging for 1-Wire sensors or pOWI registers.' },
    @{ Sev = 'ERROR'; Id = 'UNIMPL-GPIO-SPEED'; Pat = '\bGPIO_Speed_(2|25|50|100)MHz\b'; Msg = 'GPIO_Speed_* legacy macros (gpio.h:44-47) expand to undefined GPIO_*_Speed symbols and fail compilation.'; Fix = 'Use GPIO_InitTypeDef.Current = GPIO_CURRENT_2mA/4mA/8mA/16mA.' },
    @{ Sev = 'WARNING'; Id = 'UNIMPL-GPIO-PIN'; Pat = '\bGPIO_PIN_([89]|1[0-5]|All)\b'; Msg = 'GPIO_PIN_8~15/All are defined in gpio.h:108-116, but LH32M0G3x ports have no physical pins 8~15 and LHL_GPIO_Init() shifts pinpos*4 >= 32 (UB).'; Fix = 'Use GPIO_PIN_0 ~ GPIO_PIN_7.' },

    # Fatal / Severe SDK Bugs
    @{ Sev = 'ERROR'; Id = 'BUG-FLASH-PROG'; Pat = '\bLHL_FLASH_Program\s*\('; Msg = 'LHL_FLASH_Program() clears PROGRAM_EN and re-enables IRQs inside wait loop (fails for Size > 1).'; Fix = 'Use FLASH_ProgramWords_Safe() wrapping LHL_FLASH_ProgramWord() (see docs/27_LH32M0G_FLASH.md).' },
    @{ Sev = 'ERROR'; Id = 'BUG-ADC-GETPEND'; Pat = '\bLHL_ADC_GetPending\s*\('; Msg = 'LHL_ADC_GetPending() unconditionally returns SET for RDY and uses wrong mask for ERR.'; Fix = 'Check (pADC->ADC_STATUS_0 & ADC_FLAG_RDY) or ADC_STATUS_1 directly.' },
    @{ Sev = 'ERROR'; Id = 'BUG-DMA-ITDIS'; Pat = '\bLHL_DMA_ITConfig\s*\([^;\)]*,\s*DISABLE\s*\)'; Msg = 'LHL_DMA_ITConfig(..., DISABLE) misses ~ and clears other CSR control bits.'; Fix = 'Use NVIC_DisableIRQ() or reg->DMA_DESN_CSR &= ~DMA_IT.' },
    @{ Sev = 'ERROR'; Id = 'BUG-TIM-TRIG'; Pat = '\bLHL_TIM_SetInputTrigger\s*\('; Msg = 'LHL_TIM_SetInputTrigger() misses TS bit shift and corrupts SMS bits.'; Fix = 'Use LHL_TIM_SMInit().' },
    @{ Sev = 'ERROR'; Id = 'BUG-BTIM-STOP'; Pat = '\bLHL_BTIM_Stop\s*\(\s*BTIMER\s*\)'; Msg = 'LHL_BTIM_Stop(BTIMER) uses %= instead of &= and cannot stop BTIMER_1.'; Fix = 'Call LHL_BTIM_Stop(BTIMER_0); LHL_BTIM_Stop(BTIMER_1); separately.' },
    @{ Sev = 'ERROR'; Id = 'BUG-BTIM-PEND'; Pat = '\bLHL_BTIM_GetPending\s*\(\s*BTIMER\s*\)'; Msg = 'LHL_BTIM_GetPending(BTIMER) reads TFLG_0 instead of TFLG_1.'; Fix = 'Pass BTIMER_1 in chained-mode ISR.' },
    @{ Sev = 'ERROR'; Id = 'BUG-PMIO-PTR'; Pat = '\bpMIO\b'; Msg = 'pMIO in lh32m0g3x.h casts to deleted MIO_TypeDef and fails compilation.'; Fix = 'Use MIO (defined in lh32m0g3x_mio.h).' },
    @{ Sev = 'ERROR'; Id = 'BUG-SPI-ITOR'; Pat = '\bLHL_SPI_ITConfig\s*\([^;\)]*\|'; Msg = 'LHL_SPI_ITConfig() decodes a single encoded byte (itpos = SPI_IT >> 4); bitwise OR loses RXNE/other flags.'; Fix = 'Call LHL_SPI_ITConfig() separately for each SPI_IT_* source.' },
    @{ Sev = 'ERROR'; Id = 'BUG-RCC-CAL32M'; Pat = '\bLHL_RCC_CalibrateHSI\s*\([^;\)]*32000000'; Msg = 'LHL_RCC_CalibrateHSI(..., 32000000) overflows uint32 multiplication.'; Fix = 'Calibrate at 16 MHz (HSI/2) or scale both arguments to <= 16000000.' },
    @{ Sev = 'ERROR'; Id = 'BUG-MACL-ADDR'; Pat = '\bADDR_MACL_\w+\b'; Msg = 'ADDR_MACL_* (0x400234xx) at end of lh32m0g3x.h is wrong/obsolete.'; Fix = 'Use pMACL / MACL_BASE (0x40024000).' },
    @{ Sev = 'ERROR'; Id = 'BUG-GPIO-INTSEL'; Pat = '\bpGPIO[0-4]\s*->\s*INT_SEL\b'; Msg = 'GPIO_TypeDef.INT_SEL has wrong offset 0x3C (manual is 0x13C).'; Fix = 'Use pINT_SEL->INT_SEL (INT_SEL_ADDR = 0x4001093C) instead.' },
    @{ Sev = 'WARNING'; Id = 'BUG-GPIO-SMT-RESET'; Pat = '\bGPIO_SMT_RESET\b'; Msg = 'GPIO_SMT_RESET is 0 in lh32m0g3x.h (manual reset value is 0xFF); writing it disables all 8 Schmitt triggers.'; Fix = 'Use 0xFFU when resetting pGPIOx->SMT.' },
    @{ Sev = 'WARNING'; Id = 'BUG-DMA-COPYTCD'; Pat = '\bLHL_DMA_CopyTCD\s*\('; Msg = 'LHL_DMA_CopyTCD() writes CSR before BITER; unsafe with Auto_Start / Scatter-Gather.'; Fix = 'Write BITER before CSR (with START last), or avoid SG + Auto_Start.' },
    @{ Sev = 'WARNING'; Id = 'BUG-RCC-FREQ'; Pat = '\bLHL_RCC_Get(SystemClock|Clocks)Freq\s*\('; Msg = 'LHL_RCC_GetSystemClockFreq/GetClocksFreq miss >> RCC_CFGR_SWS_Pos for HSE/LSI/LSE.'; Fix = 'Use SystemCoreClockUpdate() + LHL_RCC_GetHCLKFreq()/GetPCLK1Freq()/GetPCLK2Freq().' },
    @{ Sev = 'WARNING'; Id = 'BUG-MCAL-DEMO'; Pat = '\bMACL_[su][if]mula0a1\s*\('; Msg = 'SDK MACL_*mul* functions do not enable MCALEN clock, lack volatile, and only printf.'; Fix = 'Use register wrapper in docs/30_LH32M0G_MCAL.md.' },

    # Spelling traps & cross-SDK pollution
    @{ Sev = 'ERROR'; Id = 'SPELL-QSPI-IRQ'; Pat = '\bvoid\s+QSPI_IRQHandler\s*\('; Msg = 'Keil startup_lh32m0g3x.s defines QSPI_IRQHandlern (with trailing n).'; Fix = 'Rename ISR to QSPI_IRQHandlern (for Keil toolchain).' },
    @{ Sev = 'ERROR'; Id = 'SPELL-DMA23-IRQ'; Pat = '\bvoid\s+DMA1_CH2_CH3_IRQHandler\s*\('; Msg = 'Startup vector name is DMA1_CH2_3_IRQHandler (not CH2_CH3).'; Fix = 'Rename ISR to DMA1_CH2_3_IRQHandler and check pDMA_CONTROL->DMA_INT.' },
    @{ Sev = 'ERROR'; Id = 'SPELL-XLINK-INV'; Pat = '\bLHL_XLINK_InvertSignal\b'; Msg = 'SDK symbol is misspelled LHL_XLINK_InvertSingal.'; Fix = 'Use LHL_XLINK_InvertSingal().' },
    @{ Sev = 'ERROR'; Id = 'SPELL-XLINK-LPT0'; Pat = '\bXLINK0_INPUT_LPTIM0_INT\b'; Msg = 'XLINK0_INPUT_LPTIM0_INT does not exist in V4.0.0.'; Fix = 'Use XLINK0_INPUT_LPTIM1_INT or XLINK0_INPUT_LPTIM2_INT.' },
    @{ Sev = 'ERROR'; Id = 'SPELL-CROSSBAR'; Pat = '\bRCC_APB2(ENR|RSTR)_CROSSBAR(EN|RST)_Msk\b'; Msg = 'SDK header spells it CORSSBAR (not CROSSBAR).'; Fix = 'Use RCC_APB2ENR_CORSSBAREN_Msk / CORSSBARRST_Msk.' },
    @{ Sev = 'ERROR'; Id = 'SPELL-DMA-FIFO'; Pat = '\bDMA_MEMORY_TO_FIFO\b'; Msg = 'SDK enum is misspelled DMA_MEMROY_TO_FIFO (and acts like M2M).'; Fix = 'Use DMA_MEMORY_TO_PERIPH for peripheral TX.' },
    @{ Sev = 'ERROR'; Id = 'SPELL-LPTIM-PULSE'; Pat = '\bLPTIM_MODE_PULSE_COUNTER\b'; Msg = 'SDK enum is misspelled LPTIM_MODE_PLUSE_COUNTER.'; Fix = 'Use LPTIM_MODE_PLUSE_COUNTER.' },
    @{ Sev = 'ERROR'; Id = 'SPELL-FLASH-VER'; Pat = '\bFLASH_FLAG_VERIFYERROR\b'; Msg = 'SDK enum is misspelled FALSH_FLAG_VERIFYERROR.'; Fix = 'Use FALSH_FLAG_VERIFYERROR.' },
    @{ Sev = 'ERROR'; Id = 'SPELL-IWDG-CASE'; Pat = '\bIWDG_Prescaler_\d+\b'; Msg = 'V4.0.0 uses uppercase IWDG_PRESCALER_*.'; Fix = 'Use IWDG_PRESCALER_*.' },
    @{ Sev = 'ERROR'; Id = 'POLLUTE-STM32'; Pat = '\bHAL_(GPIO|UART|ADC|DAC|TIM|SPI|I2C|DMA|RCC|PWR|RTC|FLASH)_\w+\b'; Msg = 'STM32 HAL symbol detected in LH32M0G3x project.'; Fix = 'Replace with LHL_* APIs.' },
    @{ Sev = 'WARNING'; Id = 'MACRO-PRINTF'; Pat = '#\s*define\s+USE_LHL_PRINTF\b'; Msg = 'lh32m0g3x_lhl.c checks LHL_UART_PRINTF (not USE_LHL_PRINTF).'; Fix = 'Use #define LHL_UART_PRINTF pUART0 (or pUART1) with MicroLIB enabled.' }
)

$files=@(Get-ChildItem $root -Recurse -File -Include '*.c','*.h' | Where-Object {
  $_.FullName -notmatch '[\\/](Objects|Listings|Debug|Release|Output|settings)[\\/]' -and
  $_.Name -notmatch '^(lh32m0g3x_|sdk_mio_common|qfplib-m0-full|core_cm0plus)' })
if($files.Count -eq 0){ Write-Error "No .c or .h files found under $root"; exit 2 }
$code=@{}; $all=[Text.StringBuilder]::new()
foreach($f in $files){
  $rel=$f.FullName.Substring($root.Length).TrimStart('\','/')
  $bytes=[IO.File]::ReadAllBytes($f.FullName)
  if($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF){
    Add-Finding 'WARNING' 'ENC-UTF8-BOM' $rel 1 'File has UTF-8 BOM; SDK convention is UTF-8 without BOM.' 'Save file as UTF-8 without BOM.' }
  $s=Remove-CComments ([IO.File]::ReadAllText($f.FullName,[Text.Encoding]::UTF8))
  $code[$rel]=$s; [void]$all.AppendLine($s)
  foreach($r in $patternRules){
    foreach($m in [regex]::Matches($s,$r.Pat)){
      Add-Finding $r.Sev $r.Id $rel (Get-Line $s $m.Index) $r.Msg $r.Fix } }
  # Context checks: TIM CH2 / XLINK LPTIM2 / ADC Reference unit
  if($s -match '\bLHL_TIM_OC_Init\s*\([^;\)]*TIM_CHANNEL_2' -and $s -notmatch '\bLHL_TIM_OC_SetCompare\s*\([^;\)]*TIM_CHANNEL_2'){
    Add-Finding 'WARNING' 'BUG-TIM-OC-CH2' $rel (Get-Line $s ([regex]::Match($s,'\bLHL_TIM_OC_Init\s*\([^;\)]*TIM_CHANNEL_2').Index)) 'LHL_TIM_OC_Init(TIM_CHANNEL_2) writes CCR1 instead of CCR2 in SDK.' 'Call LHL_TIM_OC_SetCompare(TIMx, TIM_CHANNEL_2, pulse) after LHL_TIM_OC_Init().' }
  if($s -match '\bLHL_XLINK_Init\b' -and $s -match '\bXLINK0_OUTPUT_LPTIM2_CL\b'){
    Add-Finding 'ERROR' 'BUG-XLINK-LPT2' $rel (Get-Line $s ([regex]::Match($s,'\bXLINK0_OUTPUT_LPTIM2_CL\b').Index)) 'LHL_XLINK_Init() truncates XLINK0_OUTPUT_LPTIM2_CL (0x0010 & 0x0F -> 0x00) and overwrites ED0.' 'Write pCROSSLINK->CROSS_LINK0_SEL4 directly with ((uint32_t)input & 0x1FU) (see docs/26_LH32M0G_XLINK.md).' }
  foreach($rm in [regex]::Matches($s,'\b\w+\.Reference\s*=\s*([0-9]+(?:\.[0-9]+)?)\s*f?\s*;')){
    $val=[double]$rm.Groups[1].Value
    if($val -gt 0 -and $val -lt 50){
      $line=Get-Line $s $rm.Index
      if($s -match '\bLHL_ADC_GetTemperature\b' -or $s -match '\bADC1_AINP_TEMPP\b'){
        Add-Finding 'ERROR' 'BUG-ADC-REF-UNIT' $rel $line "ADC Reference=$($rm.Groups[1].Value) looks like Volts; LHL_ADC_GetTemperature() requires Reference in mV (e.g. 2500.0f)." 'Use 2500.0f (mV) for LHL_ADC_GetTemperature(); do not share Reference with LHL_ADC_GetVoltage() if it expects V.'
      } else {
        Add-Finding 'WARNING' 'BUG-ADC-REF-UNIT' $rel $line "ADC Reference=$($rm.Groups[1].Value) is in Volts (LHL_ADC_GetVoltage() returns V; official ADC_Single_Polling passes mV to get mV; LHL_ADC_GetTemperature() requires mV - verify unit consistency and never share across GetVoltage/GetTemperature)." 'Confirm expected unit: V for LHL_ADC_GetVoltage() in Volts, mV for LHL_ADC_GetTemperature() or mV output, or Rref in Ohms for ratiometric RTD.' } } }
}
$allCode=$all.ToString()
# Project checks: EEPROM / IWDG / low-power delay / SysTick / DAC Start
if($allCode -match '\bLHL_EEPROM_Init\s*\(' -and $allCode -notmatch '\bEEPROM_PAGE_VALID\b'){
  foreach($kv in $code.GetEnumerator()){ $m=[regex]::Match($kv.Value,'\bLHL_EEPROM_Init\s*\(')
    if($m.Success){ Add-Finding 'ERROR' 'BUG-EEPROM-INIT' $kv.Key (Get-Line $kv.Value $m.Index) 'Bare LHL_EEPROM_Init() without pre-formatting check causes HardFault on blank Flash.' 'Wrap with EEPROM_SafeInit() checking EEPROM_PAGE_VALID (see docs/28_LH32M0G_EEPROM.md).' } } }
foreach($mf in @($code.Keys | Where-Object { $_ -match '(^|[\\/])main\.c$' })){
  $mc=$code[$mf]
  if($mc -notmatch '\bLHL_IWDG_(Stop|Start|Reload|SetReload)\s*\('){
    Add-Finding 'ERROR' 'RULE-IWDG' $mf 1 'IWDG is enabled at power-on (~20s reset), but main.c has no LHL_IWDG_Stop/Start/Reload call.' 'Call LHL_IWDG_Stop() (or configure IWDG + periodic Reload) as the first step in main().' }
  if(($allCode -match '\bPWR_MODE_(DEEP_SLEEP_1|DEEP_SLEEP_2|SNOOZE|SHUTDOWN)\b') -and ($mc -notmatch '\bLHL_Delay_uS\s*\(')){
    Add-Finding 'WARNING' 'RULE-PWR-DELAY' $mf 1 'Low-power mode detected without startup LHL_Delay_uS() guard in main.c.' 'Add LHL_Delay_uS(1000000) before sleep entry to avoid locking out SWD.' } }
if(($allCode -match '\bLHL_Delay\s*\(') -and ($allCode -notmatch '\bLHL_SysTick_Init\s*\(')){
  Add-Finding 'WARNING' 'RULE-SYSTICK' '(project)' 0 'LHL_Delay() is called without LHL_SysTick_Init() in project sources (risk of infinite loop).' 'Call LHL_SysTick_Init(LHL_TICK_PRIO_LOWEST) and ensure SysTick_Handler calls LHL_IncTick().' }
if(($allCode -match '\bLHL_DAC_Init\s*\(') -and ($allCode -notmatch '\bLHL_DAC_Start\s*\(') -and ($allCode -notmatch '\bDAC_CTRL_DAC_EN_Msk\b')){
  Add-Finding 'WARNING' 'BUG-DAC-NO-START' '(project)' 0 'LHL_DAC_Init() does not set DAC_EN; call LHL_DAC_Start() to output.' 'Call LHL_DAC_Start() after LHL_DAC_Init().' }
# uvprojx linkage: MIO/XLINK/QFPLIB/MicroLIB
$uvs=@(Get-ChildItem $root -Recurse -File -Filter '*.uvprojx')
foreach($uv in $uvs){
  $rel=$uv.FullName.Substring($root.Length).TrimStart('\','/')
  $t=[IO.File]::ReadAllText($uv.FullName,[Text.Encoding]::UTF8)
  if(($allCode -match '\bLHL_MIO_\w+\s*\(' -or $allCode -match '\bMIO->') -and ($t -notmatch 'lh32m0g3x_mio\.c')){
    Add-Finding 'ERROR' 'UVPROJX-MIO' $rel 0 'Code uses MIO, but .uvprojx does not include lh32m0g3x_mio.c.' 'Add ..\..\..\..\Drivers\LHL\LH32M0G3x\lib\lh32m0g3x_mio.c to lhl group.' }
  if(($allCode -match '\bLHL_XLINK_\w+\s*\(') -and ($t -notmatch 'lh32m0g3x_xlink\.c')){
    Add-Finding 'ERROR' 'UVPROJX-XLINK' $rel 0 'Code uses LHL_XLINK_*, but .uvprojx does not include lh32m0g3x_xlink.c.' 'Add ..\..\..\..\Drivers\LHL\LH32M0G3x\lib\lh32m0g3x_xlink.c to lhl group.' }
  if(($allCode -match 'qfplib-m0-full\.h') -and ($t -notmatch 'qfplib-m0-full\.a')){
    Add-Finding 'ERROR' 'UVPROJX-QFPLIB' $rel 0 'Code includes qfplib-m0-full.h, but .uvprojx does not link qfplib-m0-full.a.' 'Add ..\..\..\..\Drivers\LHL\LH32M0G3x\lib\qfplib-m0-full.a (FileType=4) to project.' }
  if(($allCode -match '#\s*define\s+LHL_UART_PRINTF\b') -and ($t -match '<useUlib>0</useUlib>')){
    Add-Finding 'WARNING' 'UVPROJX-MICROLIB' $rel 0 'LHL_UART_PRINTF is defined while Keil Use MicroLIB is disabled (<useUlib>0</useUlib>).' 'Enable Use MicroLIB in Keil Target options.' } }
$errs=@($script:Findings | Where-Object Severity -eq 'ERROR')
$warns=@($script:Findings | Where-Object Severity -eq 'WARNING')
Write-Host "=== LH32M0G3x Static Check: $root ==="
Write-Host ("Scanned {0} source file(s), {1} .uvprojx file(s). Errors: {2}, Warnings: {3}" -f $files.Count,$uvs.Count,$errs.Count,$warns.Count)
foreach($f in ($script:Findings | Sort-Object Severity,File,Line)){
  $loc=if($f.Line -gt 0){"$($f.File):$($f.Line)"}else{$f.File}
  Write-Host ("[{0}] {1} ({2}): {3}" -f $f.Severity,$f.RuleId,$loc,$f.Message)
  Write-Host ("         Fix: {0}" -f $f.Fix) }
if($errs.Count -gt 0 -or ($Strict -and $warns.Count -gt 0)){ exit 1 }
exit 0
