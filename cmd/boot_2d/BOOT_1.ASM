;
; 役割：X1／PC-8801共用のブートセクタ（セクタ1）。機種ごとの起動経路をここで分岐する。
;	デュアルブート sector 1
;

INCLUDE		"BOOT_10.EQU"

; PC-8801側でセクタ1が配置されるアドレス。X1用ブートヘッダもこの位置に置く。
MAINADDR	EQU	0C000H

; PC-8801のディスクサブシステムとのコマンド／データ送受信に使用するBIOSエントリ。
;	BIOS ROM(PC-8801)
; ディスクサブシステムへコマンドを送るBIOSルーチン。
N88_PUTCOM		EQU	037CCH
; ディスクサブシステムへパラメータ／データを送るBIOSルーチン。
N88_PUTDAT		EQU	037D2H
; ディスクサブシステムからデータを1バイト受信するBIOSルーチン。
N88_GETDAT		EQU	03847H

;	BIOS ROM(PC-8801)
; ディスクサブシステムへコマンドを送るBIOSルーチン。
N_PUTCOM		EQU	0017CH
; ディスクサブシステムへパラメータ／データを送るBIOSルーチン。
N_PUTDAT		EQU	00183H
; ディスクサブシステムからデータを1バイト受信するBIOSルーチン。
N_GETDAT		EQU	001E9H

; PC-8801のディスクサブシステム（サブCPU側）を操作するBIOSルーチン／ワークのアドレス。
;	ディスクサブシステム
MAIN		EQU	0002AH
CHECKRESULT	EQU	00045H
MAPDRV		EQU	0040EH
GETPARAM	EQU	006A6H
SEEK_AND_WAIT	EQU	007D6H

; ディスクサブシステムの実行結果を確認するステータス格納位置。
DSS_DATA	EQU	04000H

; ディスクコマンドの終了状態を通知するワーク。
CMD_STATUS	EQU	07F14H

;
; X1：ブートヘッダのフラグと拡張子を判定し、開始セクタ以降を指定アドレスへ読み込んで実行する。
;	X1は ブートセクタ 0FE00H に読み込まれブートフラグや拡張子(Sys)をチェックして
;	以下の開始セクタから読込アドレスにデータサイズ読み込まれ、実行アドレスから実行する
;
; PC-8801：メインCPUの0C000Hから256バイトを実行する。サブシステム側には同じセクタが05000Hに先読みされている。
;	88は 0C000H から256バイト読み込まれ 0C000H から実行する
;	サブシステム側の 05000H にも読み込まれている
;
	ORG	MAINADDR
	LD	BC,0444CH	;01 4C 44	※X1は先頭バイトが1である必要がある（ブートフラグ）
	SCF		;37			※X1で2～14バイト目はIPLで表示されるラベルになるので文字になるようにしておく
	JR	C,START	;38 28			※88でブートプログラムにジャンプさせる
	DB	"IPL     "
	DB	"Sys"	;拡張子			※X1で起動するために"Sys"である必要がある
	DB	020H	;パスワード(通常は20h)
	DW	256	;データサイズ（下位,上位の順）1セクタという意味
	DW	LOADER	;読込アドレス（下位,上位の順）
	DW	EXEC	;実行アドレス（下位,上位の順）
	DB	0	;年...西暦の下位2桁をBCD形式
;	DB	0	;月,曜日...上位4bitが月、下位が曜日
;	DB	0	;日...BCD形式
;	DB	0	;時...BCD形式
_GETDAT:
	JP	N88_GETDAT
	RET		;分...BCD形式
	DB	0,9,0	;開始セクタ

_PUTCOM:
	PUSH	AF
	LD	A,00FH
	OUT	(0FFH),A	;ディスクサブシステムI/F 8255 コントロール
	POP	AF
_PUTDAT:
	JP	N88_PUTDAT
_PUTDAT_A_0:
	CALL	_PUTDAT
	XOR	A
	JR	_PUTDAT

;88ブートプログラム
; PC-8801起動経路。ディスクサブシステムを初期化し、セクタ10のローダーを読み込む。
START:
	DI
	LD	HL,(00002H)
	LD	A,L
	AND	H
	INC	A
	JR	NZ,N88
	LD	HL,N_PUTDAT
	LD	(_PUTDAT+1),HL
	JR	SKIP
BPB:						;0C040H
	DB	0EBH,0FEH,090H	;BS_JmpBoot
	DB	"LD      "	;BS_OEMName
	DW	512		;BPB_BytsPerSec
	DB	2		;BPB_SecPerClus
	DW	1		;BPB_RsvdSecCnt
	DB	2		;BPB_NumFATs
	DW	112		;BPB_RootEntCnt
	DW	720		;BPB_TotSec16
	DB	0FDH		;BPB_Media
	DW	2		;BPB_FATSz16
	DW	9		;BPB_SecPerTrk
	DW	2		;BPB_NumHeads
SKIP:
	LD	L,LOW N_GETDAT
	LD	(_GETDAT+1),HL
N88:
				;初期化
	XOR	A		;イニシャライズ
	CALL	_PUTCOM
	LD	A,017H		;セットサーフィスモード
	CALL	_PUTCOM
	LD	A,7		;Bit3～Bit0 0:片面 1:両面
	CALL	_PUTDAT
LOAD_LOADER:			;LD88.BINを読み込むローダー(セクタ10)を読み込む
	LD	A,0DH		;エグゼキュート
	CALL	_PUTCOM
	LD	A,HIGH READDISKEX
	CALL	_PUTDAT
	LD	A,LOW READDISKEX
	CALL	_PUTDAT
	LD	A,9		;セクタ番号-1 (TRACK 0: SECTOR 10)
	CALL	_PUTDAT_A_0
	LD	A,1		;読み込みセクタ数
	CALL	_PUTDAT

	LD	A,0BH		;センドメモリ2
	CALL	_PUTCOM
	LD	A,HIGH DSS_BUF	;開始アドレスH
	CALL	_PUTDAT_A_0
	LD	A,2		;バイト数H
	CALL	_PUTDAT_A_0
	LD	HL,LOADER
; PC-8801：指定されたバイト数をサブシステムから受信し、HLの指す領域へ格納する。
TRANS1:
	CALL	_GETDAT
	LD	(HL),A
        INC     HL
        BIT     1,H
	JR	Z,TRANS1
	JP	EXEC88

MAINEND:
	DS	256-89-(MAINEND-MAINADDR)
DSS_MAIN:
;ディスクサブシステムで1セクタ512バイトのデータを読めるようにするルーチン
	ORG	DSS_BOOT+DSS_MAIN-MAINADDR,DSS_MAIN-MAINADDR
; PC-8801ディスクサブシステムから呼び出される拡張読み込みルーチン。要求値を受け取りFDCを操作する。
READDISKEX:
	RST	10H
	INC	A
	LD	E,A
	RST	10H
	LD	D,A
	RST	10H
	PUSH	AF
; μPD765AへREAD DATAコマンドとCHRN等のパラメータを送る。
FDCOMMAND:
	LD	C,0		;DRIVE A:
	CALL	SEEK_AND_WAIT
	LD	A,46H		;READ DATA
	RST	20H
	CALL	MAPDRV		;HD US1 US0
	RST	20H
	LD	A,D		;C
	SRL	A
	RST	20H
	LD	A,D		;H
	AND	1
	RST	20H
	LD	A,E		;R
	RST	20H
	LD	A,2		;N
	RST	20H
	LD	A,9		;EOT
	RST	20H
	LD	A,54H		;GSL
	RST	20H
	XOR	A		;DTL
	RST	20H
	POP	AF
	ADD	A,A
	LD	B,A		;バイト数H
	LD	HL,DSS_BUF
	LD	C,L
; FDCの割り込み／サービス要求を待ちながらデータを受信するループ。
RDDISK1:
	EI
	HALT
	IN	A,(0FAH)	;FDC μPD765A ステータスレジスタリード
	AND	20H		;NO SERVICE
	JR	Z,RDDISK2
	IN	A,(0FBH)	;FDC μPD765A データレジスタ
	LD	(HL),A
	CPI
	JP	PE,RDDISK1
; データ転送終了処理。ターミナルカウントを通知する。
RDDISK2:
	IN	A,(0F8H)	;FDC μPD765A TC入力
	EI
	HALT
	CALL	CHECKRESULT
	LD	A,(DSS_DATA)
	CP	0FEH
	JR	Z,RDDISK3
	LD	A,1
	JR	RDDISK4
; 正常終了時に設定するステータス値。
RDDISK3:
	LD	A,0C0H
; 読み込み結果をコマンドステータス領域へ反映する。
RDDISK4:
	LD	(CMD_STATUS),A
	JP	MAIN

DSS_LAST:
