	.data

	.global dma_control
	.global DIN_data

	.bss dma_control, 1024, 1024
	.bss DIN_data, 2048, 4


sine_table:
	.half 0x0000, 0x061F, 0x0B50, 0x0EC8, 0x1000, 0x0EC8, 0x0B50, 0x061F
	.half 0x0000, 0xF9E1, 0xF4B0, 0xF138, 0xF000, 0xF138, 0xF4B0, 0xF9E1


	.text
MOSCCTL:			.equ 0x07C
SYSRIS:				.equ 0x050
RSCLKCFG:			.equ 0x0B0
PLLFREQ0:			.equ 0x160
PLLFREQ1:			.equ 0x164
PLLSTAT:			.equ 0x168
MEMTIM0:			.equ 0x0C0
RCGCDMA:			.equ 0x60C
PRDMA:				.equ 0xA0C
DMACTLBASE:			.equ 0x008
DMAUSEBURSTSET:		.equ 0x018
DMACHMAP1:			.equ 0x514
DMACHIS:			.equ 0x504
DMAALTCLR:			.equ 0x034
DMAREQMASKCLR:		.equ 0x024
DMACFG:				.equ 0x004
DMAENASET:			.equ 0x028
RCGCSSI:			.equ 0x61C
RCGCGPIO:			.equ 0x608
RCGCTIMER:			.equ 0x604
PRGPIO:				.equ 0xA08
PRTIMER:			.equ 0xA04
GPIOAFSEL:			.equ 0x420
GPIOPCTL:			.equ 0x52C
GPIODEN:			.equ 0x51C
GPIODIR:			.equ 0x400
GPIOPUR:			.equ 0x510
GPIODR:				.equ 0x3FC
GPTMCTL:			.equ 0x00C
GPTMTAMR:			.equ 0x004
GPTMTAILR:			.equ 0x028
GPTMTAMATCHR:		.equ 0x030
GPTMIMR:			.equ 0x018
GPTMICR:			.equ 0x024
SSICR1:				.equ 0x004
SSICC:				.equ 0xFC8
SSICPSR:			.equ 0x010
SSISR:				.equ 0x00C
SSIDR:				.equ 0x008
SSIIM:				.equ 0x014
SSIICR:				.equ 0x020
SSIDMACTL:			.equ 0x024
PRSSI:				.equ 0xA1C
EN1:				.equ 0x104


	.global GPIO_init
	.global timer_init
	.global DMA_init
	.global SSI2_init
	.global SSI2_Handler
	.global clock_config
	.global init

dma_ptr:			.word dma_control
DIN_ptr:			.word DIN_data
sine_ptr:			.word sine_table


init:
	PUSH {r4-r12,lr}
	BL clock_config
	LDR r4, DIN_ptr
	LDR r5, sine_ptr
	MOV r6, #0x0					; r7 := counter
storing_DIN_test:
	AND r7, r6, #0xF				; table index 0-15
	LDRH r8, [r5, r7, LSL #1]
	ORR r8, r8, r8, LSL #16		; same sample in left and right
	STR r8, [r4], #0x4
	ADD r6, r6, #1
	CMP r6, #512
	BNE storing_DIN_test
	BL DMA_init 					; DMA not enabled
	BL timer_init					; Timers not enabled
	BL GPIO_init
	BL SSI2_init
	MOV r4, #0x0
	MOVT r4, #0x4003
	MOV r5, #0x1
	STR r5, [r4, #GPTMCTL]
loop:
	NOP
	NOP
	NOP
	NOP
	NOP
	NOP
	B loop
	POP {r4-r12,lr}
	MOV pc, lr


; Following init steps from chapter 5 of datasheet
clock_config:
	PUSH {r4-r6,lr}
	MOV r4, #0xE000
	MOVT r4, #0x400F
	MOV r5, #0x91					; Configure Flash Memory for 25.6MHz CPU speed
	MOVT r5, #0x91
	STR r5, [r4, #MEMTIM0]
	MOV r5, #0x8					; MDIV = MINT = 8
	MOVT r5, #0x80
	STR r5, [r4, #PLLFREQ0]			; fout = fin * MDIV = 16MHz * 8 = 128MHz
	MOV r5, #0x0
	MOVT r5, #0x4000
	STR r5, [r4, #RSCLKCFG]
PLL_PWR_UP:							; Wait for PLL to power up
	LDR r5, [r4, #PLLSTAT]
	CMP r5, #0x1
	BNE PLL_PWR_UP
	MOV r5, #0x4					; SYSCLK = fout / 5 = 25.6MHz
	MOVT r5, #0x9000				; Enabling PLL
	STR r5, [r4, #RSCLKCFG]
	MOV r5, #0x8
	STR r5, [r4, #RCGCGPIO]
gpio_startup:						; Enabling GPIO Port D clock gate
	LDR r6, [r4, #PRGPIO]
	AND r6, r6, r5
	CMP r6, #0x8
	BNE gpio_startup
	MOV r5, #0x1
	STR r5, [r4, #RCGCTIMER]
timer_startup:						; Enabling Timer0 clock gate
	LDR r6, [r4, #PRTIMER]
	AND r6, r6, r5
	CMP r6, #0x1
	BNE timer_startup
	MOV r5, #0x4
	STRB r5, [r4, #RCGCSSI]
ssi_startup:						; Enabling SSI2 clock gate
	LDR r6, [r4, #PRSSI]
	AND r6, r6, r5
	CMP r6, #0x4
	BNE ssi_startup
	MOV r5, #0x1
	STRB r5, [r4, #RCGCDMA]
dma_startup:						; Enabling DMA clock gate
	LDR r6, [r4, #PRDMA]
	AND r6, r6, r5
	CMP r6, #0x1
	BNE dma_startup
	POP {r4-r6,lr}
	MOV pc, lr


GPIO_init:
	PUSH {r4-r5, lr}
	MOV r4, #0xB000
	MOVT r4, #0x4005
	MOV r5, #0xF
	STRB r5, [r4, #GPIOAFSEL]
	MOV r5, #0xFFF3
	STR r5, [r4, #GPIOPCTL]
	MOV r5, #0xF
	STRB r5, [r4, #GPIODEN]
	MOV r5, #0x8
	STRB r5, [r4, #GPIOPUR]			; Pullup resister required for SPO = 1
	POP {r4-r5, lr}
	MOV pc, lr


timer_init:
	PUSH {r4-r5,lr}
	MOV r4, #0x0
	MOVT r4, #0x4003
	MOV r5, #0x4
	STR r5, [r4]					; Single 16-bit timer
	MOV r5, #0xA
	STR r5, [r4, #GPTMTAMR]			; PWM enabled, periodic mode enabled
	MOV r5, #0x3E7F
	STR r5, [r4, #GPTMTAILR]
	LSR r5, r5, #0x1
	STR r5, [r4, #GPTMTAMATCHR]
	POP {r4-r5,lr}
	MOV pc, lr


SSI2_init:
	PUSH {r4-r5, lr}
	MOV r4, #0xA000
	MOVT r4, #0x4000
	MOV r5, #0x0
	STR r5, [r4, #SSICR1]			; Master mode
	MOV r5, #0x2
	STRB r5, [r4, #SSICPSR]			; CPSDVSR = 2
	MOV r5, #0x18CF					; SCR =  -> SSI3CLK = 64MHz / (2 * (24 + 1)) = 512kHz = BCLK
	STR r5, [r4]					; SPO = 1, SPH = 1, Freescale SPI, 16-bit data transfer
	MOV r5, #0x2
	STRB r5, [r4, #SSIDMACTL]
	LDR r5, [r4, #SSICR1]
	ORR r5, r5, #0x2
	STR r5, [r4, #SSICR1]			; SSI2 enabled
	MOV r5, #0x20
	STR r5, [r4, #SSIIM]
	; Interrupt init: EN1[23:22]
	MOV r4, #0xE000
	MOVT r4, #0xE000
	MOV r5, #0x0
	MOVT r5, #0x0040
	STR r5, [r4, #EN1]
	MOV r4, #0xF000
	MOVT r4, #0x400F
	MOV r5, #0x2000
	STR r5, [r4, #DMAENASET]		; SSI2 DMA enable
	POP {r4-r5, lr}
	MOV pc, lr


SSI2_Handler:
	MOV r0, #0xA000
	MOVT r0, #0x4000
	MOV r1, #0x20
	STR r1, [r0, #SSIICR]
	LDR r0, dma_ptr
	ADD r0, r0, #0xD8				; Checking CH13 control register to see if DMA is completed
	MOV r1, #0xBFF3
	MOVT r1, #0xD500
	LDRB r2, [r0]
	CMP r2, #0x0
	IT EQ
	STREQ r1, [r0]
	LDRB r2, [r0, #0x200]
	CMP r2, #0x0
	IT EQ
	STREQ r1, [r0, #0x200]
	MOV r0, #0xF000
    MOVT r0, #0x400F
    LDR r1, [r0, #DMAENASET]
    CMP r1, #0x0
    BNE handler_done           		; Branch if DMA is still transferring
    MOV r1, #0x2000
    STR r1, [r0, #DMAALTCLR]   		; Restart DMA in primary
    STR r1, [r0, #DMAENASET]
handler_done:
	BX lr


; Majority of changes comes from where the data is being sent from, so anything dealing with DMA is subject to change.
DMA_init:
	PUSH {r4-r7,lr}
	MOV r4, #0xF000
	MOVT r4, #0x400F
	MOV r5, #0x1
	STRB r5, [r4, #DMACFG]
	LDR r5, dma_ptr
	STR r5, [r4, #DMACTLBASE]
	MOV r5, #0x0
	MOVT r5, #0x20
	STR r5, [r4, #DMACHMAP1]
	MOV r5, #0x2000
	STR r5, [r4, #DMAUSEBURSTSET]
	STR r5, [r4, #DMAREQMASKCLR]
	; DIN config
	LDR r4, dma_ptr
	LDR r5, DIN_ptr
	MOV r6, #0xD0					; Channel 13 primary offset
	MOV r7, #0x2D0					; Channel 13 alternate offset
	ADD r5, r5, #0x7FE
	STR r5, [r4, r6]				; Source end ptr = end of DIN_data
	STR r5, [r4, r7]
	ADD r4, r4, #0x4
	MOV r5, #0xA008
	MOVT r5, #0x4000
	STR r5, [r4, r6]				; Storing SSI2DR as destination end pointer
	STR r5, [r4, r7]
	ADD r4, r4, #0x4
	MOV r5, #0xBFF3
	MOVT r5, #0xD500
	STR r5, [r4, r6]				; Ping-Pong Mode, 1024 16-bit transfers
	STR r5, [r4, r7]
	POP {r4-r7,lr}
	MOV pc, lr


	.end
