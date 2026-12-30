;
;	LSX-Dodgers用 バンクRAMディスクドライバ (X1turbo / 0B00Hポート)
;
SYSTEM	EQU	00005H		;BDOS / システムコールエントリ
FCB1	EQU	0005CH		;第1 FCB (ドライブ指定に使用)
DTA	EQU	00080H		;デフォルトDTA

EXTSP	EQU 	0FFCAH		;ドライバ処理中の退避用スタックポインタ

;DPB (Disk Parameter Block) オフセット定義
DPB_FATLN	EQU	000H	;FAT領域サイズ(セクタ数)
DPB_FATID	EQU	006H	;メディアバイト
DPB_DIRSCNT 	EQU	00BH	;ルートディレクトリセクタ数
DPB_FATPS	EQU	00EH	;FAT開始論理セクタ
DPB_BPS		EQU	00FH	;セクタサイズ係数
DPB_DIRPS	EQU	010H	;ルートディレクトリ開始論理セクタ
DPB_DEVICE	EQU	012H	;デバイス種別
DPB_MAXCYL  	EQU 	00CH	;開始バンクオフセット


	ORG	00100H
	JP	START
START:
	LD	DE,TITLE
	LD	C,9		;文字列出力(_STROUT)
	CALL	SYSTEM
MAIN:
	LD	C,06FH		;MSX-DOS のバージョン番号の獲得(_DOSVER)
	CALL	SYSTEM
	JP	C,NOT_SUPPORTED
	LD	A,L		;機種フラグ
	CP	0		;0 = X1系
	JP	NZ,NOT_SUPPORTED
	LD	A,C		;OS識別子
	CP	01DH		;LSX-Dodgers
	JP	NZ,NOT_SUPPORTED
	LD	HL,00168H	;要求バージョン閾値
	SCF
	SBC	HL,DE		;バージョンチェック
	JP	NC,NOT_SUPPORTED
;				既存ドライバ(デバイス種別 0BH)の二重常駐チェック
	LD	DE,00800H
CHK_DPB:
	PUSH	DE
	LD	C,01FH		;ディスク装置のパラメータの読み出し
	CALL	SYSTEM
	POP	DE
	LD	A,(IX+DPB_DEVICE)
	AND	00FH
	CP	00BH		;既にインストール済みか
	JP	Z,EXISTS
CHK_DPB1:
	INC	E
	DEC	D
	JR	NZ,CHK_DPB
				;バンク検出ルーチンを 08000H へ転送して実行
	LD	HL,BANK
	LD	DE,08000H
	LD	BC,CHK_BANK_E-BANK
	LDIR

	CALL	08000H		;CHK_BANK 実行
	EI
	LD	(BANKDV),A
	LD	A,H
	OR	L
	JP	Z,NOT_SUPPORTED
			;クラスタ数算出
	ADD	HL,HL	;*2
	ADD	HL,HL	;*4
	ADD	HL,HL	;*8
	ADD	HL,HL	;*16
	ADD	HL,HL	;*32
	PUSH	HL
	ADD	HL,HL	;*64
	LD	(BPB_TotSec16),HL	;総セクタ数
	POP	HL
	DEC	HL	;-1
	DEC	HL	;-2
	DEC	HL	;-3
	LD	(BANKCL),HL		;クラスタ数

	LD	HL,(BPB_TotSec16)
	LD	BC,4086
	AND	A
	SBC	HL,BC
	JR	C,EFAT12
	LD	A,02BH		;BPBを使う
	LD	(BANKDV),A
	LD	HL,CALC_FATLN16
	LD	(CALC_FATLN),HL
	LD	HL,512
	LD	(BPB_RootEntCnt),HL
EFAT12:
	LD	HL,(BPB_TotSec16)
	CALL	CALC_FATLN12	;必要FATセクタ数計算
CALC_FATLN	EQU	$-2
	LD	HL,(BPB_SecPerClus)
	SCF			;念のために無限ループ回避
SPC1:
	RR	L
	JR	C,SPC2
	INC	A
	SRL	A
	JR	SPC1
SPC2:
	LD	(BANKFL),A
	LD	(BPB_FATSz16),A		;FATのサイズ
				;インストール先ドライブ指定(FCB1)の検証 (1..8)
	LD	A,(FCB1)
	OR	A
	JP	Z,SHOW_USAGE
	CP	9
	JP	NC,SHOW_USAGE

	DEC	A
	LD	E,A
	LD	(DRIVE),A
	LD	C,01FH		;ディスク装置のパラメータの読み出し
	CALL	SYSTEM

	LD	HL,(SYSTEM+1)
	LD	BC,TSR_END-TSR
	AND	A
	SBC	HL,BC
	LD	SP,HL
	PUSH	HL
				;常駐領域(TSR)の確保とポインタパッチ
	LD	HL,(SYSTEM+1)
	LD	(TSR+3),HL	;チェイン先(NEXT)保存

	INC	HL
	LD	A,(HL)
	INC	HL
	LD	H,(HL)
	LD	L,A
	LD	(TSR+1),HL	;元のSYSTEM CALL先保存

	POP	DE

				;常駐先アドレスに合わせてアドレスを補正
	LD	HL,BANKSP-TSR
	ADD	HL,DE
	LD	(P_BANKSP),HL
	INC	HL
	LD	(P_BANKSP_H),HL

	LD	HL,BRWPAT-TSR
	ADD	HL,DE
	LD	(P_BRWPAT),HL

	LD	HL,BTFR-TSR
	ADD	HL,DE
	LD	(P_BTFR),HL
	LD	(P_BTFR_2),HL

	LD	HL,BDRW-TSR
	ADD	HL,DE
	LD	(BDRD),HL
	LD	(BDWT),HL

	PUSH	DE
	LD	HL,TSR
	LDIR			;TSR本体を常駐領域へコピー

	LD	HL,DPB_BRAM
	PUSH	IX
	POP	DE
	LD	BC,32
	LDIR			;RAMディスク用DPB
	POP	HL
	LD	(SYSTEM+1),HL	;BDOSフック更新

	LD	HL,(BPB_TotSec16)	;認識サイズ表示
	SRL	H
	RR	L
	CALL	PRDEC
	LD	DE,MSG_KB
SHOW_MESSAGE_AND_CHECK:
	LD	C,9		;文字列出力
	CALL	SYSTEM
	CALL	CHECK_RAMDISK	;未フォーマットなら初期化
	JP	0		;ウォームブート
SHOW_USAGE:
	LD	DE,MSG_USAGE
SHOW_MESSAGE:
	LD	C,9		;文字列出力
	CALL	SYSTEM
	JP	0		;ウォームブート
NOT_SUPPORTED:
	LD	DE,MSG_ERR
	JR	SHOW_MESSAGE
EXISTS:					;メッセージを表示したのちフォーマットチェックに
	LD	A,E
	LD	(DRIVE),A
	INC	A
	LD	(FCB1),A
	LD	DE,MSG_EXISTS
	JR	SHOW_MESSAGE_AND_CHECK

CHECK_RAMDISK:
	LD	A,(FCB1)
	LD	E,A
	LD	C,1BH			;ディスク情報の獲得(_ALLOC)
	CALL	SYSTEM
	INC	A
	RET	NZ
FORMAT:
	LD	A,(IX+DPB_FATLN)	;FAT領域のセクタ単位でのサイズ
	OR	(IX+DPB_FATLN+1)
	RET	Z			;FATサイズ0なら中止

	LD	A,(IX+DPB_DEVICE)
	AND	00FH
	CP	00BH			;別系列のデバイスははじく
	RET	NZ

	LD	DE,MSG_FORMAT
	LD	C,9			;文字列出力(_STROUT)
	CALL	SYSTEM

	LD	HL,FDATA			;1セクタ分と少しゼロクリア
	LD	DE,FDATA+1
	LD	C,BUF-FDATA
	LD	(HL),0
	LD	A,(IX+DPB_BPS)
	AND	7
	LD	B,A
	LDIR
					;BPB作成
	LD	DE,BS_JmpBoot
	LD	C,1AH			;DTAの設定(_SETDTA)
	CALL	SYSTEM
	LD	DE,0
	LD	HL,(DRIVE)
	LD	C,30H			;論理セクタを用いた書き込み(_WRABS)
	CALL	SYSTEM

	LD	E,L
	LD	C,01FH			;ディスク装置のパラメータの読み出し
	CALL	SYSTEM
	LD	(IX+DPB_DEVICE),02BH

	LD	A,(DRIVE)
	LD	E,A
	INC	E
	LD	C,1BH			;ディスク情報の獲得(_ALLOC)
	CALL	SYSTEM

	LD	A,(IX+DPB_FATID)	;FAT先頭セクタのメディアバイト等を作成
	LD	HL,FDATA
	LD	(HL),A
	INC	HL
	LD	(HL),$FF
	INC	HL
	LD	(HL),$FF
	INC	HL
	LD	A,(IX+DPB_BPS)	;FAT情報と論理セクタのサイズ
	ADD	A,A
	ADD	A,A
	ADD	A,A
	SBC	A,A
	LD	(HL),A		;FAT12=00 FAT16=FF

	LD	DE,FDATA
	LD	C,1AH			;DTAの設定(_SETDTA)
	CALL	SYSTEM

	LD	E,(IX+DPB_FATPS)	;FAT領域の先頭論理セクタ番号
	LD	D,0
	LD	C,(IX+DPB_FATLN)	;FAT領域のセクタ単位でのサイズ
	LD	B,(IX+DPB_FATLN+1)
FAT1:
	PUSH	BC
	PUSH	DE
	LD	HL,(DRIVE)
	LD	C,30H			;論理セクタを用いた書き込み(_WRABS)
	CALL	SYSTEM

	LD	DE,BUF			;2セクタ目以降はゼロバッファへ切替
	LD	C,1AH			;DTAの設定(_SETDTA)
	CALL	SYSTEM
	POP	DE
	POP	BC
	INC	DE
	DEC	BC
	LD	A,B
	OR	C
	JR	NZ,FAT1

	LD	E,(IX+DPB_DIRPS)	;ルートディレクトリ領域の先頭論理セクタ番号
	LD	D,(IX+DPB_DIRPS+1)
	LD	B,(IX+DPB_DIRSCNT)	;ルートディレクトリ領域の論理セクタ数
DIRENT1:
	PUSH	BC
	PUSH	DE
	LD	HL,(DRIVE)
	LD	C,30H			;論理セクタを用いた書き込み(_WRABS)
	CALL	SYSTEM
	POP	DE
	POP	BC
	INC	DE
	DJNZ	DIRENT1

CALC_FATLN12:	;FAT12 - クラスタ数から必要なFATサイズを求める(セクタサイズ512)
	LD	E,L
	LD	D,H
	ADD	HL,HL	;*2
	ADD	HL,DE	;*3
	SRL	H	;/2
	RR	L	;1クラスタ辺り1.5バイト必要
	LD	DE,511	;切り上げる
	ADD	HL,DE
	LD	A,H
	SRL	A
	RET

CALC_FATLN16:	;FAT16 - クラスタ数から必要なFATサイズを求める(セクタサイズ512)
	LD	A,L
	ADD	A,$FF
	SBC	A,A
	AND	1
	ADD	A,H
	RET

PRDEC:
	LD	B,0		;0以外が出たかどうかのフラグ（0=まだゼロ抑制中）
	LD	DE,10000
	CALL	PRDIG
	LD	DE,1000
	CALL	PRDIG
	LD	DE,100
	CALL	PRDIG
	LD	DE,10
	CALL	PRDIG
	;1の位は必ず表示
	LD	A,L
	ADD	A,'0'
	LD	E,A
	LD	C,2		;コンソール出力(_CONOUT)
	CALL	SYSTEM
	RET

PRDIG:
	XOR	A		;桁カウンタ A = 0
PRDIG1:
	OR	A		;キャリークリア
	SBC	HL,DE
	JR	C,PRDIG2
	INC	A
	JR	PRDIG1

PRDIG2:
	ADD	HL,DE		;引きすぎた分を戻す

	OR	A
	JR	NZ,PRDIG3	;1以上なら表示
	LD	A,B
	OR	A
	RET	Z		;まだ上位桁がすべて0ならスキップ
	XOR	A

PRDIG3:
	LD	B,1		;以降の下位桁は0も表示する
	ADD	A,'0'
	LD	E,A
	PUSH	HL
	PUSH	BC
	LD	C,2		;コンソール出力(_CONOUT)
	CALL	SYSTEM
	POP	BC
	POP	HL
	RET
BANK:
CHK_BANK:
	DI
	LD	BC,00B00H	;バンクメモリ切り替え
	LD	HL,07F00H	;バンク切り替えがサポートされているか
	OUT	(C),L		;バンク0
	LD	A,(HL)
	PUSH	AF
	LD	E,L		;L=0
BANK1:				;バンクメモリの確認
	OUT	(C),E		;バンクE
	LD	D,(HL)
	LD	A,D
	ADD	A,0A5H		;バンクEの値に元の値+0A5Hの値を入れる
	LD	(HL),A
	CP	(HL)		;反映されているか調べる
	LD	(HL),D
	JR	NZ,BANKE	;バンクEがサポートされていない
				;未デコードチェック(メインメモリとミラー？)
	LD	A,010H
	OUT	(C),A		;メインメモリ
	LD	A,D
	XOR	0DBH		;メインメモリにバンク0の値 xor 0DBHの値を入れる
	LD	(HL),A		;メインメモリに書き込み
	OUT	(C),E		;バンクE
	LD	A,(HL)		;バンクメモリから読み込み
	CP	D
	JR	NZ,BANKE	;バンクEが元の値を保っているかチェック
	LD	A,E
	OR	A		;バンク0の場合はバンク0 とミラーチェックはしない
	JR	Z,BANK2
				;未デコードチェック(バンク0 とミラー？)
	OUT	(C),L		;バンク0
	LD	A,D
	ADD	A,05AH		;バンク0にバンクEの値+05AHの値を入れる
	LD	(HL),A
	OUT	(C),E		;バンクE
	LD	A,(HL)
	CP	D		;バンクEが元の値を保っているかチェック
	JR	NZ,BANKE	;バンクEが未デコード
BANK2:
	INC	E
	BIT	4,E
	JR	Z,BANK1
BANKE:
	OUT	(C),L		;バンク0
	POP	AF
	LD	(HL),A
	LD	A,(0)		;BPBチェック用
	PUSH	AF
	LD	A,010H
	OUT	(C),A		;メインメモリ
	LD	H,C		;C=0
	LD	L,E
	POP	AF
	CP	0EBH		;BPBチェック
	LD	A,00BH		;BPBを使わない
	RET	NZ
	LD	A,02BH		;BPBを使う
	RET
CHK_BANK_E:

DPB_BRAM:
BANKFL:	DW	0	;DPB_FATLN
BDRD:	DW	0	;DPB_DRD
BDWT:	DW	0	;DPB_DWT
	DB	0F9H	;DPB_FATID
	DB	2	;DPB_SECPCL
BANKCL:	DW	0	;DPB_MAXCL
	DB	0	;DPB_FDMODE
	DB	8	;DPB_DIRSCNT
	DB	0	;DPB_MAXCYL
	DB	1	;DPB_MAXSEC
	DB	0	;DPB_FATPS
	DB	2	;DPB_BPS
	DW	2	;DPB_DIRPS
BANKDV:	DB	00BH	;DPB_DEVICE
	DB	0	;DPB_UNITNO
	DW	6	;DPB_ADDCL
	DW	0	;DPB_16
	DW	0	;DPB_18
	DW	0	;DPB_SDIR
	DB	"BRAM"	;DPB_NAME
BANK_E:

TSR:
	JP	0		;+1	SYSTEM CALL
	DW	0		;+3	NEXT
	DB	"[RAMDX1",0	;+5	NAME
;
;	X1turboのバンクメモリ（0B00H切り替え）
;	BANK RAM DISK DRIVER
;	CF=0 読み込み CF=1 書き込み
BDRW:
	SBC	A,A	;CF=0 → A=0 / CF=1 → A=0FFH
	AND	01EH	;LD E,??
	OR	018H	;JR ??
BRW:
	DI
	LD	(BRWPAT),A
P_BRWPAT	EQU	$-2
	LD	(BANKSP),SP
P_BANKSP	EQU	$-2
	LD	A,(BANKSP_H)
P_BANKSP_H	EQU	$-2
	ADD	A,A
	JR	C,BRW0
	LD	SP,EXTSP
BRW0:
	EXX		;裏レジスタ
	 PUSH	 BC
	 PUSH	 DE
	 LD	 BC,00B00H	 ;バンクメモリ
	 LD	 DE,01010H
	 EXX		;表レジスタ
BRW1:
	PUSH	BC
	PUSH	DE
	EX	DE,HL
	ADD	HL,HL
	ADD	HL,HL
	LD	A,H
	ADD	A,(IX+DPB_MAXCYL)
	AND	00FH	;バンク
	LD	H,L
	SRL	H	;/2
	LD	L,0
	EXX		;裏レジスタ
BRWPAT:	 JR	 BRW_RD	;自己書き換え(JR ??:読み出し/:LD E,??書き込み)
	 LD	E,A	 ;E=バンク
	 EXX		;表レジスタ
	CALL	BTFR
P_BTFR	EQU	$-2
	EX	DE,HL
	JR	BRW2
BRW_RD:
	 LD	 D,A	 ;D=バンク
	 EXX		;表レジスタ
	EX	DE,HL
	CALL	BTFR
P_BTFR_2	EQU	$-2
BRW2:
	POP	DE
	POP	BC
	INC	DE
	DJNZ	BRW1

	EXX		;裏レジスタ
	 LD	 A,10H
	 OUT	 (C),A		;メインメモリに切り替える
	 POP	 DE
	 POP	 BC
	 EXX		;表レジスタ
	XOR	A
	LD	SP,0
BANKSP_H	EQU	$-1
BANKSP		EQU	$-2
	EI
	RET

;メインメモリ←→バンクメモリ 512バイトの転送を行う
;DE:転送元アドレス
;HL:転送先アドレス
;裏BC:バンク切り替えポート(0B00H)
;裏D:転送元バンク(0-0FH:10Hはメインメモリ)
;裏E:転送先バンク(0-0FH:10Hはメインメモリ)

BTFR:
	LD	B,0	;256回ループ(256*2)
BTFR1:
	EXX		;裏レジスタ
	 OUT	 (C),D	 ;BANK(MAIN)
	 EXX		;表レジスタ
	LD	A,(DE)
	LD	C,A
	INC	DE
	LD	A,(DE)
	INC	DE
	EXX		;裏レジスタ
	 OUT	 (C),E	 ;MAIN(BANK)
	 EXX		;表レジスタ
	LD	(HL),C
	INC	HL
	LD	(HL),A
	INC	HL
	DJNZ	BTFR1
	RET
TSR_END:

TITLE:
	DB	"Bank memory disk driver for X1turbo v1.00"
CRLF:
	DB	00DH,00AH
	DB	'$'
MSG_USAGE:
	DB	"Usage:",00DH,00AH
	DB 	"  RAMDX1 drive:",00DH,00AH
	DB	'$'
MSG_FORMAT:
	DB	"Format.",00DH,00AH,'$'
MSG_KB:
	DB	" KB",00DH,00AH,'$'
MSG_ERR:
	DB	"Not supported.",00DH,00AH,'$'
MSG_EXISTS:
	DB	"Already installed.",00DH,00AH,'$'

DRIVE:	DB	0,1

BS_JmpBoot:
	DB	0EBH,0FEH,090H
BPB_OEMName:
	DB	"RAMDISK "
BPB_BytsPerSec:
	DW	512
BPB_SecPerClus:
	DB	1
BPB_RsvdSecCnt:
	DW	1
BPB_NumFATs:
	DB	1
BPB_RootEntCnt:
	DW	192
BPB_TotSec16:
	DW	0
BPB_Media:
	DB	0FAH
BPB_FATSz16:
	DW	0
BPB_E:

FDATA:
BUF	EQU	FDATA+4
