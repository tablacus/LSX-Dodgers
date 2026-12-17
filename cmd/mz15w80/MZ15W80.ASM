; ============================================================================
;  MZ15W80.ASM  -  installer for the 80x24 PCG console driver
;  LSX-Dodgers for MZ-700/1500 (Ver 1.65 or later) on MZ-1500
;  CP/M .COM (ORG 0100H).  Needs MZ15W80R.BIN (assembled from MZ15W80R.ASM).
; ============================================================================

INCLUDE		"MZ15W80R.EQU"

		ORG 0100H

		JP START
START:          LD DE,MSG_BANNER
		CALL PUTS
		; already installed ?
		LD A,(0007H)
		CP RESBASE/256
		LD DE,MSG_ALREADY
		JP Z,FAIL

		; System check
		LD C,06FH 		; MSX-DOS のバージョン番号の獲得
		CALL 00005H		; システムコール
		OR A
		JP NZ,BADOS		;CP/M等
		LD A,L
		CP 1			;MZ-700/1500
		JP NZ,BADMAC

		LD HL,0011DH
		SBC HL,BC
		JP NZ,BADOS		;MSX-DOS等
		LD HL,00165H		;Ver 1.65が必要
		SCF
		SBC HL,DE
		JP NC,BADBLD		;バージョン不足

		; BDOS top must still be CF06H
		LD HL,(0006H)
		LD DE,BDOS_ADR
		OR A
		SBC HL,DE
		LD DE,MSG_TOP
		JP NZ,FAIL

		LD HL,(00001H)		;  BIOS / ワークエリア の上位アドレスがHに入る
		LD L,OS_M7_FLG		;bit0: QD Support
		BIT 1,(HL)		;bit1: PCG Support
		JP Z,BADMAC
INSTALL:
		LD HL,RESIMG
		LD DE,RESBASE
		LD BC,RESEND-RESBASE
		LDIR

		LD HL,(00001H)		;  BIOS / ワークエリア の上位アドレスがHに入る

		; 常駐部内のOSワークエリア参照の上位アドレスを実機のBIOSページに合わせる
		LD A,H
		LD (P_TXADR_H),A
		LD (P_OS_INTFLG_H1),A
		LD (P_OS_INTFLG_H2),A
		LD (P_MZ_CURSOR_H),A

		PUSH HL
		CALL SCRINIT            ; initialise PCG screen + upload font (code stays in the installer)
		POP HL

		LD DE,RESBASE+3
		LD L,00DH		; BIOS CONOUT
		LD (HL),E
		INC L
		LD (HL),D

		LD DE,RESBASE+6
		LD L,0CEH		; _PRINT
		LD (HL),E
		INC L
		LD (HL),D

		LD DE,RESBASE+9
		LD L,0D1H		; _SCRN
		LD (HL),E
		INC L
		LD (HL),D

		LD DE,RESBASE+12
		LD L,0D4H		; _POS
		LD (HL),E
		INC L
		LD (HL),D

		LD DE,RESBASE+15
		LD L,0D7H		; _LOC
		LD (HL),E
		INC L
		LD (HL),D

		LD A,50H                ;  WIDTH 40 -> 80
		LD L,0B1H		; _WIDTH
		LD (HL),A

		INC H			; コントロールコードテーブルの上位アドレスはBIOS+1

		LD L,080H+7*2		; CTRL07 (BELL)
		LD E,(HL)
		INC L
		LD D,(HL)

		LD IX,CTBL
		LD (IX+7*2),E		;BELL
		LD (IX+7*2+1),D

		LD L,080H+012H*2	; CTRL12 (INS toggle) : コード$12 = 16進で指定
		LD E,(HL)
		INC L
		LD D,(HL)

		LD (IX+012H*2),E		;INST
		LD (IX+012H*2+1),D


		; G: drive (PCG RAM disk, 12KB = blue + lower half of red)
		LD E,6
		LD C,01FH		;ディスク装置のパラメータの読み出し
		CALL 00005H		;システムコール
		LD A,(IX+8)		;DPB_MAXCL
		CP 90
		JR NZ,GDRIVE_E
		LD (IX+8),42		;DPB_MAXCL
GDRIVE_E:
		LD HL,RESBASE
		LD (0006H),HL           ; lower TPA top
		LD DE,MSG_OK
		CALL PUTS
		JP 0
BADMAC:
		LD DE,MSG_MACHINE
		JR FAIL
BADOS:
		LD DE,MSG_OS
		JR FAIL
BADBLD:
		LD DE,MSG_BUILD
FAIL:
		CALL PUTS
		JP 0

PUTS:           LD C,9
		JP 5			; システムコール

; ============================================================================
;  SCRINIT : initialise the PCG screen.  Runs from the installer only (not resident).
;   - green plane (the displayed screen) cleared;  blue / red D000H-DFFFH (G: drive) untouched
;   - red plane E000H-EFFFH <- font + shadow (spaces)
;   - ROWADR / SHROW tables, PCG codes in VRAM, palette, text/PCG priority
; ============================================================================
SCRINIT:
		XOR A
		LD (CX),A
		LD (CY),A
		LD (ESCST),A
		; ROWADR[r] = D000H + r*320
		LD HL,0D000H
		LD DE,ROWADR
		LD B,ROWS
I_L1:           LD A,L
		LD (DE),A
		INC DE
		LD A,H
		LD (DE),A
		INC DE
		PUSH DE
		LD DE,320
		ADD HL,DE
		POP DE
		DJNZ I_L1
		; SHROW[r] = SH_W + r*80
		LD HL,SH_W
		LD DE,SHROW
		LD B,ROWS
I_L1B:          LD A,L
		LD (DE),A
		INC DE
		LD A,H
		LD (DE),A
		INC DE
		PUSH DE
		LD DE,COLS
		ADD HL,DE
		POP DE
		DJNZ I_L1B
		; clear the displayed plane only (blue + lower half of red = G: drive are left alone)
		LD HL,0D000H
		LD BC,2000H
		LD A,PL_SCR
		CALL FILLB
		; red plane upper half <- font (FONT_W + FONTR_W are contiguous)
		LD HL,I_FONT
		LD DE,FONT_W
		LD BC,I_FONT_END-I_FONT
		LD A,PL_FONT
		DI
		OUT (0E5H),A
		LDIR
		OUT (0E6H),A
		EI
		; red plane upper half <- shadow = spaces
		LD HL,SH_W
		LD DE,SH_W+1
		LD BC,ROWS*COLS-1
		LD A,PL_SH
		DI
		OUT (0E5H),A
		LD (HL),20H
		LDIR
		OUT (0E6H),A
		EI
		; VRAM: text=0, PCG code, PCG attr (bit3 = PCG on, b7-6 = code bit9-8)
		LD DE,0
		LD C,25
I_V1:           DI
		OUT (0E3H),A
		LD B,40
I_V2:           LD HL,0D000H
		ADD HL,DE
		LD (HL),0
		LD HL,0D400H
		ADD HL,DE
		LD (HL),E
		LD HL,0DC00H
		ADD HL,DE
		LD A,D
		RRCA
		RRCA
		AND 0C0H
		OR 08H
		LD (HL),A
		INC DE
		DJNZ I_V2
		OUT (0E1H),A
		EI
		DEC C
		JR NZ,I_V1
		; palette : colour index with bit2 (= green plane) set -> white, else black -> blue/red planes are invisible
		LD HL,I_PAL
		LD BC,08F1H
		OTIR
		LD A,1                          ; F0H: bit1 = priority (0: text colour > PCG > text background), bit0 = PCG display (1 = show)
		OUT (0F0H),A
		JP SETTX

I_PAL:          DB 000H,010H,020H,030H,047H,057H,067H,077H     ; (index<<4)|colour : green = colour bit 2

MSG_BANNER:     DB "MZ15W80 - 80x24 PCG console for LSX-Dodgers/MZ-1500",13,10,"$"
MSG_OK:         DB "80x24 console installed. G: drive (12KB).",13,10,"$"
MSG_ALREADY:    DB "Already installed.",13,10,"$"
MSG_TOP:        DB "BDOS top is not CF06H. Cannot install.",13,10,"$"
MSG_OS:		DB "Unsupported OS.",13,10,"$"
MSG_MACHINE:    DB "Unsupported Machine.",13,10,"$"
MSG_BUILD:      DB "Unsupported LSX-Dodgers build.",13,10,"$"

I_FONT:
		INCLUDE "FONT.INC"              ; 96 glyphs, pixels in the high nibble  (-> FONT_W)
		INCLUDE "FONTR.INC"             ; same glyphs shifted into the low nibble (-> FONTR_W)
I_FONT_END:

RESIMG:         INCLUDE "MZ15W80.BIN",B
