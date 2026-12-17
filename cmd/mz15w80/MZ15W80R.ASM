; ============================================================================
;  MZ15W80R.ASM  -  80x24 console driver (resident part)
;
;  Target : LSX-Dodgers for MZ-700/1500 (Ver 1.65, MZ_CURSOR = $F0B8 / TVRAMTOP layout)  on MZ-1500
;  Method : MZ-1500 PCG (1024 patterns, RGB planes of 8KB each, 8x8 dots)
;           Only the GREEN plane (bank 3) is DISPLAYED = monochrome, no colour handling.
;           The palette looks at colour bit 2 (green) only: indexes 4,5,6,7 are white, the
;           others black, so whatever is stored in the blue / red plane is invisible.
;           PCG RAM map (the G: RAM disk of LSX-Dodgers is kept, 12KB):
;             blue  (bank 1) 8KB          : G: drive, first 8KB         - never touched
;             red   (bank 2) D000H-DFFFH  : G: drive, last 4KB          - never touched
;             red   (bank 2) E000H-EFFFH  : FONT_W / FONTR_W  4x8 font  - written by the installer
;                                           SH_W              ASCII shadow of the screen
;             green (bank 3) 8KB          : the displayed screen
;           Text layer is drawn IN FRONT of the PCG (OUT (0F0H),1) so the OS cursor
;           (blinked in the text VRAM) is never hidden by the PCG.
;           40x25 cells are tiled with 1000 fixed PCG patterns = 320x200 dots.
;           One cell holds TWO 4x8 characters (left nibble / right nibble).
;           -> 80 columns x 24 rows (the 25th cell row is left blank).
;  Scroll : done by re-pointing PCG codes (rotate the code rows) - no pixel copy.
;  Assemble at RESBASE (raw binary), included by MZ15W80.ASM
; ============================================================================

RESBASE         EQU 0C806H              ; low byte 6 : like CP/M, BDOS entry = page + 6 (0006H holds this address).
                                        ; the page's first 6 bytes (CP/M: serial number) stay unused.

; --- LSX-Dodgers (M7I) addresses ------------------------------------------
BDOS_ADR        EQU 0CF06H
OS_TXADR        EQU 08EH              ; _TXADR  (used by FLGET cursor blink: text VRAM index)
OS_MZ_CURSOR    EQU 0B8H              ; MZ_CURSOR : char code the OS blinks at the cursor cell (text VRAM)
OS_INSFLG       EQU 087H              ; $FF = insert mode (GETL), $00 = overwrite
OS_M7_FLG       EQU 0BEH              ; $FF = insert mode (GETL), $00 = overwrite

; --- user settings ---
CURSOR_L        EQU 07BH                ; display code of the cursor on an even column (left half)
CURSOR_R        EQU 03BH                ; display code of the cursor on an odd column  (right half)

ROWS            EQU 24
COLS            EQU 80

; --- PCG window addresses (bank is selected with OUT (0E5H),n ; closed with OUT (0E6H),A) ---
; While a bank is open D000H-FFFFH (OS work area, stack...) is HIDDEN:
;   DI, no PUSH/POP/CALL/RET and no stack-relative access inside an open window.
PL_SCR          EQU 3                   ; bank of the DISPLAYED plane (green)
PL_FONT         EQU 2                   ; bank holding the font   (red, upper half = E000H-EFFFH)
PL_SH           EQU 2                   ; bank holding the shadow (red, upper half) - must not overlap the font
                                        ; D000H-DFFFH of the red plane belongs to the G: drive !
FONT_W          EQU 0E000H              ; 96 glyphs * 8 (pixels in high nibble)
FONTR_W         EQU FONT_W+96*8         ; 96 glyphs * 8 (pixels in low nibble)
SH_W            EQU FONTR_W+96*8        ; shadow rows (initial layout SH_W + row*80) ; SH_W+1920 <= 0F000H

; ---------------------------------------------------------------------------
	ORG RESBASE
R_BDOS:         JP BDOS_ADR             ; +0   new BDOS entry (address put into 0006H)
R_CONOUT:       JP CONOUT               ; +3   BIOS CONOUT  (C = char)
R_PRINT:        JP PRINT                ; +6   _PRINT       (E = char)
R_SCRN:         JP SCRN                 ; +9   _SCRN        (BC = D000H + row*80 + col)
R_POS:          JP POS                  ; +12  _POS         (H = row, L = col)
R_LOC:          JP LOC                  ; +15  _LOC         (H = row, L = col)

; ---------------------------------------------------------------------------
;  variables
; ---------------------------------------------------------------------------
CX:             DB 0                    ; cursor column 0-79   (CX,CY must be adjacent: LD HL,(CX))
CY:             DB 0                    ; cursor row    0-23
ESCST:          DB 0                    ; ESC state 0=none 1=cmd 2=row 3=col
ESCROW:         DB 0
CHR:            DB 0
SCR_R:          DB 0
SCR_T:          DW 0
SAVSP2:         DW 0
ROWP:           DW 0
LASTI:          DB 0
LIMI:           DB 0
RDRW:           DB 0
RDCL:           DB 0
RDCN:           DB 0
ROWADR:         DS ROWS*2               ; per text row: PCG address (D000H+group*320) of its 40 tiles
SHROW:          DS ROWS*2               ; per text row: shadow-plane window address of its 80 shadow bytes
GLYBUF:         DS 8                    ; glyph copied out of the font plane by DRAW
TMPCODE:        DS 80                   ; scroll work / line work buffer (never used at the same time)
LINEBUF         EQU TMPCODE             ; one shadow row copied out of the shadow plane (INSCH/DELCH/REDRAW)

; ---------------------------------------------------------------------------
;  public entry points
; ---------------------------------------------------------------------------
;  _PRINT : E = char.  Preserves BC,DE,HL.  Returns A=0.
PRINT:
		PUSH BC
		PUSH DE
		PUSH HL
		LD A,E
		CALL PRCH
		CALL SETTX
		POP HL
		POP DE
		POP BC
		XOR A
		RET

;  BIOS CONOUT : C = char.   LF additionally does CR + erase-to-EOL (same as LSX)
CONOUT:         PUSH AF
		PUSH DE
		LD E,C
		CALL PRINT
		LD A,C
		CP 0AH
		JR NZ,CO9
		LD E,0DH
		CALL PRINT
		LD E,05H
		CALL PRINT
CO9:            POP DE
		POP AF
		RET

;  _POS : returns H = row, L = col
POS:            LD HL,(CX)
		LD A,H
		AND A
		RET

;  _LOC : H = row, L = col  (clamped)
LOC:            PUSH AF
		PUSH HL
		CALL SETRC
		CALL SETTX
		POP HL
		POP AF
		RET

;  _SCRN : BC = D000H + row*80 + col  ->  A = character (ASCII)
SCRN:           PUSH HL
		PUSH DE
		PUSH BC
		LD H,B
		LD L,C
		LD DE,0D000H
		OR A
		SBC HL,DE
		JR C,SCRN9
		PUSH HL
		LD DE,ROWS*COLS
		OR A
		SBC HL,DE
		POP HL
		JR NC,SCRN9
		LD B,0                          ; HL / 80 : B = row, HL = col
		LD DE,COLS
SCRN1:          OR A
		SBC HL,DE
		JR C,SCRN2
		INC B
		JR SCRN1
SCRN2:          ADD HL,DE
		LD A,B
		ADD A,A
		LD C,A
		LD B,0
		PUSH HL
		LD HL,SHROW
		ADD HL,BC
		LD E,(HL)
		INC HL
		LD D,(HL)
		POP HL
		ADD HL,DE                       ; HL = window address of the cell
		LD A,PL_SH
		DI
		OUT (0E5H),A
		LD C,(HL)                       ; (window open: no stack access here)
		OUT (0E6H),A
		EI
		LD A,C
		POP BC
		POP DE
		POP HL
		RET
SCRN9:          LD A,20H
		POP BC
		POP DE
		POP HL
		RET

; ---------------------------------------------------------------------------
;  character / control code processor      A = char
; ---------------------------------------------------------------------------
PRCH:           LD C,A
		LD A,(ESCST)
		OR A
		JP NZ,ESCSEQ
		LD A,C
		CP 20H
		JR C,CTRLC

PRINTABLE:      LD (CHR),A
		LD A,(OS_INSFLG)
P_OS_INTFLG_H1	EQU $-1
		RLCA
		CALL C,INSCH
		LD A,(CY)
		CALL ROWPTR
		LD A,(CX)
		LD E,A
		LD D,0
		ADD HL,DE
		LD A,(CHR)
		CALL SHPUT1
		LD A,(CY)
		LD D,A
		LD A,(CX)
		LD E,A
		LD A,(CHR)
		CALL DRAW
		JP ADVANCE

; --- control codes 00H-1FH (same assignment as LSX CTRLTB) ---
CTRLC:          ADD A,A
		LD E,A
		LD D,0
		LD HL,CTBL
		ADD HL,DE
		LD E,(HL)
		INC HL
		LD D,(HL)
		EX DE,HL
		JP (HL)

CTBL:           DW C_NOP,C_NOP,C_DEL,C_CRLF         ; 00-03
		DW C_NL4,ERASE_EOL,ERASE_EOS,C_NOP  ; 04-07
		DW C_BS,C_TAB,LFEED,C_HOME          ; 08-0B
		DW C_CLS,C_CR,C_SCRN,C_NOP          ; 0C-0F
		DW C_NOP,C_NOP,C_NOP,C_NOP          ; 10-13
		DW C_NOP,C_NOP,C_NOP,C_NOP          ; 14-17
		DW C_NOP,C_NOP,C_CLS,C_ESC          ; 18-1B
		DW ADVANCE,CURLEFT,C_UP,LFEED       ; 1C-1F

C_DEL:          LD A,(CX)                       ; ^B : delete char before cursor
		LD B,A
		LD A,(CY)
		OR B
		RET Z
		CALL CURLEFT
		JP DELCH

C_CRLF:         XOR A                           ; ^C : CR+LF
		LD (CX),A
		JP LFEED

C_NL4:          LD A,(CX)                       ; ^D : CR+LF unless at column 0
		OR A
		RET Z
		JR C_CRLF

C_BS:           LD A,(OS_INSFLG)
P_OS_INTFLG_H2	EQU $-1
		RLCA
		JR C,C_DEL
		JP CURLEFT

C_TAB:          LD A,(CX)
		AND 0F8H
		ADD A,8
		CP COLS
		JR C,TB1
		XOR A
		LD (CX),A
		JP LFEED
TB1:            LD (CX),A
C_NOP:
		RET

C_HOME:         XOR A
		LD (CX),A
		LD (CY),A
		RET
C_CLS:          CALL C_HOME
		JP ERASE_EOS
C_CR:           XOR A
		LD (CX),A
		RET
C_SCRN:         LD A,(CY)                       ; ^N : scroll rows 0..cursor row up
		JP SCROLL
C_ESC:          LD A,1
		LD (ESCST),A
		RET
C_UP:           LD A,(CY)
		OR A
		RET Z
		DEC A
		LD (CY),A
		RET

; --- ESC sequences:  ESC A/B/C/D  E/j  H  J  K  L  T  =/Y row col   x/y (+1 char ignored)
ESCSEQ:         CP 2
		JR Z,ESC_ROW
		CP 3
		JR Z,ESC_COL
		XOR A
		LD (ESCST),A
		LD A,C
		CP 'A'
		JR Z,C_UP
		CP 'B'
		JP Z,LFEED
		CP 'C'
		JP Z,ADVANCE
		CP 'D'
		JP Z,CURLEFT
		CP 'E'
		JR Z,C_CLS
		CP 'j'
		JR Z,C_CLS
		CP 'H'
		JR Z,C_HOME
		CP 'J'
		JP Z,ERASE_EOS
		CP 'K'
		JP Z,ERASE_EOL
		CP 'L'
		JR Z,C_SCRN
		CP 'T'
		JP Z,ERASE_EOL
		CP 'x'
		JR Z,ESC_X
		CP 'y'
		JR Z,ESC_X
		CP '='
		JR Z,ESC_Y
		CP 'Y'
		JR Z,ESC_Y
		CP 20H
		JR C,ESC_PR
		ADD A,A
		RET NC
ESC_PR:         LD A,C
		JP PRINTABLE
ESC_X:          LD A,1
		LD (ESCST),A
		RET
ESC_Y:          LD A,2
		LD (ESCST),A
		RET
ESC_ROW:        LD A,3
		LD (ESCST),A
		LD A,C
		SUB 20H
		LD (ESCROW),A
		RET
ESC_COL:        XOR A
		LD (ESCST),A
		LD A,C
		SUB 20H
		LD L,A
		LD A,(ESCROW)
		LD H,A
		; fall into SETRC

;  SETRC : H = row, L = col -> clamp and store
SETRC:          LD A,H
		CP ROWS
		JR C,SR1
		LD A,ROWS-1
SR1:            LD (CY),A
		LD A,L
		CP COLS
		JR C,SR2
		LD A,COLS-1
SR2:            LD (CX),A
		RET

; ---------------------------------------------------------------------------
;  cursor movement
; ---------------------------------------------------------------------------
ADVANCE:        LD A,(CX)                       ; cursor right (wrap, scroll at end of screen)
		INC A
		CP COLS
		JR C,ADV1
		XOR A
		LD (CX),A
		JR LFEED
ADV1:           LD (CX),A
		RET

LFEED:          LD A,(CY)                       ; cursor down (scroll at bottom)
		CP ROWS-1
		JR NC,LF1
		INC A
		LD (CY),A
		RET
LF1:            LD A,ROWS-1
		JP SCROLL

CURLEFT:        LD A,(CX)
		OR A
		JR Z,CL1
		DEC A
		LD (CX),A
		RET
CL1:            LD A,(CY)
		OR A
		RET Z
		DEC A
		LD (CY),A
		LD A,COLS-1
		LD (CX),A
		RET

;  SETTX : update OS _TXADR = row*40 + col/2   (text VRAM index used by the OS cursor blink)
SETTX:          PUSH HL
		PUSH DE
		LD A,(CY)
		LD L,A
		LD H,0
		ADD HL,HL
		ADD HL,HL
		ADD HL,HL
		LD D,H
		LD E,L
		ADD HL,HL
		ADD HL,HL
		ADD HL,DE
		LD A,(CX)
		SRL A
		LD E,A
		LD D,0
		ADD HL,DE
		LD (OS_TXADR),HL
P_TXADR_H	EQU $-1
		LD A,(CX)                       ; left / right half block cursor
		AND 1
		LD A,CURSOR_L
		JR Z,ST1
		LD A,CURSOR_R
ST1:            LD (OS_MZ_CURSOR),A
P_MZ_CURSOR_H	EQU $-1
		POP DE
		POP HL
		RET

; ---------------------------------------------------------------------------
;  shadow text buffer (PL_SH) helpers.  All window accesses are DI + stack-free.
;  ROWPTR : A = row -> HL = shadow-plane WINDOW address of the row (not readable until opened!)
;           destroys A,DE
;  SHPUT1 : HL = window address, A = char   -> store one shadow byte
;  SHFILL : HL = window address, B = count (1..80) -> fill with spaces
;  SHLOAD : A = row -> row copied to LINEBUF, HL = LINEBUF
;  SHSAVE : A = row <- LINEBUF written back to the row
; ---------------------------------------------------------------------------
ROWPTR:         ADD A,A
		LD E,A
		LD D,0
		LD HL,SHROW
		ADD HL,DE
		LD E,(HL)
		INC HL
		LD D,(HL)
		EX DE,HL
		RET

SHPUT1:         LD C,A
		LD A,PL_SH
		DI
		OUT (0E5H),A
		LD (HL),C
		OUT (0E6H),A
		EI
		RET

SHFILL:         LD C,B
		LD B,0
		LD A,PL_SH
		DI
		OUT (0E5H),A
		LD (HL),20H
		DEC C
		JR Z,SF9
		LD D,H
		LD E,L
		INC DE
		LDIR
SF9:            OUT (0E6H),A
		EI
		RET

SHLOAD:         CALL ROWPTR
		LD DE,LINEBUF
		LD BC,COLS
		LD A,PL_SH
		DI
		OUT (0E5H),A
		LDIR
		OUT (0E6H),A
		EI
		LD HL,LINEBUF
		RET

SHSAVE:         CALL ROWPTR
		EX DE,HL
		LD HL,LINEBUF
		LD BC,COLS
		LD A,PL_SH
		DI
		OUT (0E5H),A
		LDIR
		OUT (0E6H),A
		EI
		RET

; ---------------------------------------------------------------------------
;  TILEADDR : D = row, E = col -> HL = ROWADR[row] + (col/2)*8   (keeps D,E)
; ---------------------------------------------------------------------------
TILEADDR:       LD A,D
		ADD A,A
		LD C,A
		LD B,0
		LD HL,ROWADR
		ADD HL,BC
		LD A,(HL)
		INC HL
		LD H,(HL)
		LD L,A
		LD A,E
		AND 0FEH
		LD C,A
		LD B,0
		SLA C
		RL B
		SLA C
		RL B                            ; BC = (col AND FEH)*4 = cell*8
		ADD HL,BC
		RET

; ---------------------------------------------------------------------------
;  DRAW : A = char, D = row, E = col.  Draw one 4x8 glyph (monochrome, displayed plane only).
;         The left char uses FONT (high nibble), the right char uses FONTR (low nibble,
;         pre-shifted), so no per-row shifting is needed.   Destroys all registers.
; ---------------------------------------------------------------------------
DRAW:           SUB 20H
		CP 5FH
		JR C,DR1
		LD A,5FH                        ; fallback glyph
DR1:            LD L,A
		LD H,0
		ADD HL,HL
		ADD HL,HL
		ADD HL,HL
		PUSH HL                         ; glyph offset
		CALL TILEADDR                   ; HL = tile address
		POP BC                          ; BC = glyph offset
		LD A,E
		AND 1
		JR NZ,DR_R
		LD DE,FONT_W
		LD A,00FH                       ; keep the right char
		JR DR_G
DR_R:           LD DE,FONTR_W
		LD A,0F0H                       ; keep the left char
DR_G:           EX DE,HL
		ADD HL,BC
		EX DE,HL                        ; DE = glyph (font-plane window address), HL = tile
		LD (PW_KP+1),A
		PUSH HL                         ; tile
		EX DE,HL
		LD DE,GLYBUF
		LD BC,8
		LD A,PL_FONT                    ; fetch the glyph into GLYBUF
		DI
		OUT (0E5H),A
		LDIR
		OUT (0E6H),A
		POP HL                          ; (window closed here, stack is below D000H anyway)
		LD DE,GLYBUF
		LD A,PL_SCR                     ; displayed plane : merge into the tile
		OUT (0E5H),A
		LD B,8
PW1:            LD A,(DE)
		LD C,A
		LD A,(HL)
PW_KP:          AND 0
		OR C
		LD (HL),A
		INC HL
		INC DE
		DJNZ PW1
		OUT (0E6H),A
		EI
		RET

; ---------------------------------------------------------------------------
;  FILLT : fill the displayed PCG plane with 0 (= background) :  HL = address (D000H..), BC = bytes (>0)
;  FILLB : same for plane A (1..3)
; ---------------------------------------------------------------------------
FILLT:          LD A,PL_SCR
FILLB:          DI
		OUT (0E5H),A
		LD (HL),0
		DEC BC
		LD A,B
		OR C
		JR Z,FL9
		LD D,H
		LD E,L
		INC DE
		LDIR
FL9:            OUT (0E6H),A
		EI
		RET

; ---------------------------------------------------------------------------
;  erase
; ---------------------------------------------------------------------------
ERASE_EOL:      LD A,(CY)
		LD D,A
		LD A,(CX)
		LD E,A
		; fall into ERASE_ROW

;  ERASE_ROW : D = row, E = first column  -> erase to end of row (shadow + PCG)
ERASE_ROW:      PUSH DE
		LD A,D
		CALL ROWPTR
		POP DE
		PUSH DE
		LD D,0
		ADD HL,DE
		LD A,COLS
		SUB E
		LD B,A
ER1:            CALL SHFILL
		POP DE
		BIT 0,E
		JR Z,ER2
		PUSH DE
		LD A,20H
		CALL DRAW
		POP DE
		INC E
ER2:            LD A,E
		CP COLS
		RET NC
		CALL TILEADDR
		LD A,COLS
		SUB E
		LD C,A
		LD B,0
		SLA C
		RL B
		SLA C
		RL B                            ; BC = (80-col)*4 bytes
		JP FILLT

ERASE_EOS:      CALL ERASE_EOL
		LD A,(CY)
EOS1:           INC A
		CP ROWS
		RET NC
		PUSH AF
		LD D,A
		LD E,0
		CALL ERASE_ROW
		POP AF
		JR EOS1

; ---------------------------------------------------------------------------
;  scroll : rows 1..A move up, row A is cleared (A = 23 for a normal scroll)
;           Done by rotating the PCG code rows in VRAM + ROWADR + shadow.
;           - the two code arrays (D400H low byte / DC00H attr+high bits) are updated
;             together row by row, so no row ever shows a mismatched tile;
;           - the recycled tile group is cleared while it is not displayed;
;           - the work starts at the beginning of V-blank, so the update front stays
;             ahead of the CRT beam (no tearing, no stray characters).
; ---------------------------------------------------------------------------
SCROLL:         LD (SCR_R),A
		LD HL,(ROWADR)
		LD (SCR_T),HL
		OR A
		JR Z,SC1
		ADD A,A
		LD C,A
		LD B,0
		LD HL,ROWADR+2
		LD DE,ROWADR
		LDIR
SC1:            LD A,(SCR_R)
		ADD A,A
		LD E,A
		LD D,0
		LD HL,ROWADR
		ADD HL,DE
		LD DE,(SCR_T)
		LD (HL),E
		INC HL
		LD (HL),D
		; --- shadow rows : rotate SHROW exactly like ROWADR (no data is copied), clear the recycled row
		LD HL,(SHROW)
		PUSH HL                         ; window address of the recycled row
		LD A,(SCR_R)
		OR A
		JR Z,SC2
		ADD A,A
		LD C,A
		LD B,0
		LD HL,SHROW+2
		LD DE,SHROW
		LDIR
SC2:            LD A,(SCR_R)
		ADD A,A
		LD E,A
		LD D,0
		LD HL,SHROW
		ADD HL,DE
		POP DE
		LD (HL),E
		INC HL
		LD (HL),D
		EX DE,HL                        ; HL = recycled row
		LD B,COLS
		CALL SHFILL
		; --- save row 0 codes (D400H area, DC00H area) to TMPCODE
		DI
		OUT (0E3H),A
		LD HL,0D400H
		LD DE,TMPCODE
		LD BC,40
		LDIR
		LD HL,0DC00H
		LD BC,40
		LDIR
		OUT (0E1H),A
		EI
		; --- clear the recycled tile group (row 0's old tiles; not shown from now on)
		LD HL,(SCR_T)
		CALL ZERO320
		; --- shift rows 1..R up by one : both arrays of a row in one window
		LD A,(SCR_R)
		OR A
		JR Z,SC4
		LD C,A
		LD HL,0D400H+40
		LD DE,0D400H
		DI
		OUT (0E3H),A
SC3:
		LD B,40
SC3_1:
		LD A,(HL)
		LD (DE),A
		SET 3,H
		SET 3,D
		LD A,(HL)
		LD (DE),A
		RES 3,H
		RES 3,D
		INC HL
		INC DE
		DJNZ SC3_1
		DEC C
		JR NZ,SC3

		OUT (0E1H),A
		EI
		; --- row R gets the (cleared) recycled group
SC4:            LD A,(SCR_R)
		LD L,A
		LD H,0
		ADD HL,HL
		ADD HL,HL
		ADD HL,HL
		LD D,H
		LD E,L
		ADD HL,HL
		ADD HL,HL
		ADD HL,DE                       ; R*40
		PUSH HL
		LD DE,0D400H
		ADD HL,DE
		EX DE,HL
		POP HL
		PUSH HL
		LD HL,TMPCODE
		LD BC,40
		DI
		OUT (0E3H),A
		LDIR
		POP HL
		LD DE,0DC00H
		ADD HL,DE
		EX DE,HL
		LD HL,TMPCODE+40
		LD BC,40
		LDIR
		OUT (0E1H),A
		EI
		RET

;  ZERO320 : clear one 40-tile group (320 bytes) of the displayed plane fast :  HL = address (D000H..)
;            (PUSH fill; interrupts are off and SP is inside the PCG window meanwhile)
ZERO320:        LD (SAVSP2),SP
		LD DE,320
		ADD HL,DE
		LD A,PL_SCR
		DI
		OUT (0E5H),A
		LD SP,HL
		LD HL,0
		LD B,20
Z3:             PUSH HL
		PUSH HL
		PUSH HL
		PUSH HL
		PUSH HL
		PUSH HL
		PUSH HL
		PUSH HL
		DJNZ Z3
		LD SP,(SAVSP2)
		OUT (0E6H),A
		EI
		RET

; ---------------------------------------------------------------------------
;  insert / delete a character in the current row (GETL line editing)
; ---------------------------------------------------------------------------
INSCH:          LD A,(CY)
		CALL SHLOAD                     ; HL = LINEBUF (row copy)
		LD (ROWP),HL
		LD DE,COLS-1
		ADD HL,DE
		LD B,COLS
IN1:            LD A,(HL)
		CP 20H
		JR NZ,IN2
		DEC HL
		DJNZ IN1
		RET
IN2:            LD A,B
		DEC A
		LD (LASTI),A
		LD C,A
		LD A,(CX)
		CP C
		JR C,IN3
		RET NZ
IN3:            LD A,(LASTI)
		CP COLS-1
		JR C,IN4
		LD A,COLS-2
IN4:            LD (LIMI),A
		LD B,A
		LD A,(CX)
		LD C,A
		LD A,B
		SUB C
		RET C                           ; LIMI < CX : nothing to shift (was: BC=0 -> LDDR 64KB!)
		INC A
		LD C,A
		LD B,0
		LD HL,(ROWP)
		LD A,(LIMI)
		LD E,A
		LD D,0
		ADD HL,DE
		LD D,H
		LD E,L
		INC DE
		LDDR
		LD HL,(ROWP)
		LD A,(CX)
		LD E,A
		LD D,0
		ADD HL,DE
		LD (HL),20H
		LD A,(CY)
		CALL SHSAVE                     ; LINEBUF -> shadow plane (LINEBUF stays valid for REDRAW)
		LD A,(LIMI)
		LD C,A
		LD A,(CX)
		LD B,A
		LD A,C
		SUB B
		INC A
		LD B,A
		LD A,(CX)
		INC A
		LD E,A
		LD A,(CY)
		LD D,A
		JP REDRAW

DELCH:          LD A,(CY)
		CALL SHLOAD                     ; HL = LINEBUF (row copy)
		LD A,(CX)
		LD E,A
		LD D,0
		ADD HL,DE
		LD A,COLS-1
		SUB E
		LD C,A
		LD B,0
		LD D,H
		LD E,L
		INC HL
		LD A,B
		OR C
		JR Z,DL1
		LDIR
DL1:            LD A,20H
		LD (DE),A
		LD A,(CY)
		CALL SHSAVE                     ; LINEBUF -> shadow plane (LINEBUF stays valid for REDRAW)
		LD A,(CX)
		LD E,A
		LD A,COLS
		SUB E
		LD B,A
		LD A,(CY)
		LD D,A
		; fall into REDRAW

;  REDRAW : D = row, E = first col, B = count (>0) : redraw cells from LINEBUF
;           (caller = INSCH/DELCH, LINEBUF already holds the current row)
REDRAW:         LD A,D
		LD (RDRW),A
		LD A,E
		LD (RDCL),A
		LD A,B
		LD (RDCN),A
RD1:            LD HL,LINEBUF
		LD A,(RDCL)
		LD E,A
		LD D,0
		ADD HL,DE
		LD A,(HL)
		PUSH AF
		LD A,(RDRW)
		LD D,A
		LD A,(RDCL)
		LD E,A
		POP AF
		CALL DRAW
		LD A,(RDCL)
		INC A
		LD (RDCL),A
		LD A,(RDCN)
		DEC A
		LD (RDCN),A
		JR NZ,RD1
		RET

; ---------------------------------------------------------------------------
;  (screen initialisation, palette, priority and the font upload are done by the
;   installer - MZ15W80.ASM - so none of that code stays resident)
; ---------------------------------------------------------------------------
RESEND:
