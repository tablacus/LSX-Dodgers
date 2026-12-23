;
; 役割：セクタ10に置く共通ファイルローダー。X1とPC-8801でディスク読み込み部分を切り替える。
;	デュアルブート sector 10
;
STACK	EQU	08240H
READDISKEX	EQU	50A7H
; セクタ10に置く共通ファイルローダーのアドレス
LOADER	EQU	08000H
; ディスクサブシステムがブートセクタを読み込んでいるエリア
DSS_BOOT	EQU	05000H
; ディレクトリエントリを読み込む作業バッファ。(ディスクサブシステム)
DSS_BUF		EQU	05100H
; ディレクトリエントリを読み込む512バイト作業バッファ。
DTBUF		EQU	08640H
; FATを格納するバッファの先頭アドレス。
FATBF		EQU	08240H

_PUTDAT		EQU	0C026H
_GETDAT		EQU	0C019H

	ORG	LOADER
; 検索する8.3形式ファイル名。PC-8801起動時は2文字が"88"にパッチされる。
FNAME:
	DB	"LD      BIN"
PFNAME88	EQU	FNAME+2
PFNAME8X	EQU	FNAME+3
;	DB	"LD88    BIN"	;PC-8801高速RAMあり
;	DB	"LD8X    BIN"	;PC-8801高速RAMなし
	DB	0
CYLINDER:
	DB	0FFH		;0FF8AH

;	コマンド送信
PUTCOM:
	PUSH	AF
	LD	A,00FH
	OUT	(0FFH),A	;ディスクサブシステムI/F 8255 コントロール
	POP	AF
PUTDAT:
	JP	0
GETDAT:
	JP	0
PUTDAT_A_0:
	CALL	PUTDAT
	XOR	A
	JR	PUTDAT

; X1起動入口。IPL ROMを有効にしてから共通ローダーへ進む。
EXEC:				;Start X1
	LD	A,01DH
	OUT	(0),A		;IPL ROM ON(X1)
	JR	EXEC_COMMON
; PC-8801起動入口。
EXEC88:				;Start 88
	LD	HL,(_GETDAT+1)
	LD	(GETDAT+1),HL
	LD	HL,(_PUTDAT+1)
	LD	(PUTDAT+1),HL
				;ファイル名を LD88.BIN にする
	CALL	CHKFAST
	DB	021H,"88"	;高速ROMあり HL="88"
	JR	NZ,EXEC88_FASTROM
	LD	H,'X'		;高速ROMなし HL="8X"
EXEC88_FASTROM:
	LD	(PFNAME88),HL
				;セクタ読み込みを88に差し替える
	LD	A,1		;LD BC,?
	LD	(READ_DISK),A
EXEC_COMMON:
	LD	SP,STACK
	LD	DE,1		;FATを読み込む
	LD	HL,FATBF
	LD	A,2
	CALL	READ_DISK
FIND:
	LD	DE,5
; ディレクトリを1セクタずつ読み、目的のファイル名が見つかるまで検索する。
DIR1:				;ディレクトリを読み込む
	PUSH	DE
	LD	HL,DTBUF
	CALL	READ_DISK_1

	LD	H,HIGH DTBUF	;Lは変わらないはず
	LD	B,16		;1セクタのディレクトリの検索項目数(512/32)
; 1エントリ分のファイル名比較を開始する。
FILE1:
	LD	A,(HL)
	OR	A		;ファイルの最後
	JR	Z,DIREND
	LD	DE,FNAME
	PUSH	HL		;ディレクトリエントリから
; 検索名とディレクトリエントリのファイル名／拡張子を1文字ずつ比較する。
COMP:				;LD.BIN / LD88.BIN を検索
	LD	A,(DE)
	OR	A
	JR	Z,FILE2
	CP	(HL)
	INC	DE
	INC	HL
	JR	Z,COMP
; 不一致時。退避していたエントリ先頭へ戻り、次のエントリを調べる。
COMP1:
	POP	HL
	LD	DE,00020H	;次のディレクトリエントリに進む
	ADD	HL,DE
	DJNZ	FILE1
	POP	DE
	BIT	3,E		;E=8 で ZF=0
	INC	DE		;次のディレクトリに進む(ZFを壊さないためにINC DEを使っている)
	JR	Z,SAME_TRACK
	LD	E,0
	INC	D
SAME_TRACK:
	BIT	2,D
	JR	Z,DIR1
	PUSH	DE		;ファイルは見つからなかった
DIREND:
	POP	DE
	LD	A,(PFNAME8X)
	CP	'8'
	JR	NZ,ERROR
	LD	A,'X'		;LD88.BINが見つからなかったらLD8X.BINを探す
	LD	(PFNAME8X),A
	IN	A,(032H)
	AND	0EFH		;高速RAMアクセスモード/高速RAM
	OUT	(032H),A
	JR	FIND
ERROR:
	HALT
	JR	ERROR

; ファイル名一致。ディレクトリエントリから先頭クラスタ番号を取得する。
FILE2:
	POP	HL
	LD	DE,0001AH
	ADD	HL,DE
	LD	E,(HL)
	INC	HL
	LD	D,(HL)	;クラスタ番号
	LD	HL,DTBUF
; クラスタチェーンをたどりながら、ファイルの各クラスタを順番に読み込む。
RDD1:
	PUSH	DE
			;クラスタ番号→セクタ番号に変換
	EX	DE,HL	;セクタ番号 = クラスタ番号 * 2 + 8
	ADD	HL,HL
	LD	BC,8
	ADD	HL,BC
	EX	DE,HL
			;1クラスタ分読み込む
	CALL	DRDC

	POP	DE
	PUSH	HL
	CALL	GNCL	;次のクラスタ番号を得る
	POP	HL
	LD	A,D
	CP	0FH
	JR	C,RDD1

	LD	A,01EH		;IPL ROM OFF(X1)
	IN	A,(0)
				;BSAVE形式
	LD	HL,(DTBUF+3)	;終了アドレス
	LD	DE,(DTBUF+1)	;開始アドレス
	OR	A		;念のためCFクリア
	SBC	HL,DE		;HL = 終了 - 開始
	LD	B,H
	LD	C,L		;BC = 転送バイト数
	INC	BC
	LD	HL,DTBUF+7	;転送元（バイナリデータ先頭）
	LDIR			;バッファから開始アドレスに転送
	LD	HL,(DTBUF+5)	;実行アドレス
	JP	(HL)

; FAT12のエントリから、DEで指定されたクラスタの次クラスタ番号を取得する。
GNCL:
	LD	L,E		;GET NEXT CLUSTER
	LD	H,D
	SRL	H
	RR	L		; CF = 奇数なら1
	PUSH	AF		; CFを保存
	ADD	HL,DE
	LD	BC,FATBF
	ADD	HL,BC
	LD	E,(HL)
	INC	HL
	LD	D,(HL)
	POP	AF
	JR	C,GNC_ODD
	LD	A,D
	AND	00FH
	LD	D,A
	RET
GNC_ODD:
	LD	B,4
GNC_LP:
	SRL	D
	RR	E
	DJNZ	GNC_LP
	RET

; クラスタ番号からセクタ番号へ変換する。
DRDC_1:
	EX	DE,HL
	LD	BC,-9
	LD	A,B		;A=-1(0FFH)
; 9セクタ単位で減算し、トラック番号を数える。
DRDC_2:
	INC	A
	ADD	HL,BC
	JR	C,DRDC_2
	SBC	HL,BC		;HL=余り
	LD	H,A
	EX	DE,HL
	RET

; DEで指定したクラスタから1クラスタ（2セクタ）を読み込む。
DRDC:
	CALL	DRDC_1
	BIT	3,E
	JR	NZ,MULTI_TRACK
	LD	A,2
	JR	READ_DISK
MULTI_TRACK:		;トラックまたぎ
	PUSH	DE
	CALL	READ_DISK_1
	POP	DE
	LD	E,0
	INC	D
; ディレクトリ1セクタ読み込み用の入口。セクタ数を1にして共通READへ入る。
READ_DISK_1:
	LD	A,1
; 機種別ディスクREAD入口。X1ではDISK READルーチンへJPし、PC-8801では後続コードを実行するよう書き換える。
READ_DISK:
	JP	READ_DISK_X1
READ_DISK_88:
	PUSH	AF		;PC-8801
				; PC-8801側ではサブシステムのEXECUTEコマンドを使用する。
	LD	A,0DH		;エグゼキュート
	CALL	PUTCOM
	LD	A,HIGH READDISKEX
	CALL	PUTDAT
	LD	A,LOW READDISKEX
	CALL	PUTDAT
	LD	A,E		;セクタ番号-1
	CALL	PUTDAT
	LD	A,D		;トラック番号
	CALL	PUTDAT
	POP	AF		;読み込みセクタ数
	LD	B,A
	CALL	PUTDAT

	LD	A,0BH		;センドメモリ2
	CALL	PUTCOM
	LD	A,HIGH DSS_BUF	;開始アドレスH
	CALL	PUTDAT_A_0
	LD	A,B		;バイト数H
	ADD	A,A
	LD	B,A
	CALL	PUTDAT_A_0
	XOR	A		;バイト数L
	LD	C,A
; PC-8801：指定されたバイト数をサブシステムから受信し、HLの指す領域へ格納する。
TRANS10:
	CALL	GETDAT
	LD	(HL),A
	CPI			;HL=HL+1 BC=BC-1 BCが0の場合にP/V=0
	RET	PO
	JR	TRANS10
;
;	88 高速RAM搭載されているか調べる ZF=0で搭載されている ZF=1で搭載されていない
;
CHKFAST:
	IN	A,(30H)		;mkIIまではデコードされていないので (30H)=(32H)のはず
	LD	C,A
        IN	A,(32H)
        CP	C
    	RET	Z		; 同じ値 → ZF=1 高速RAM搭載されていない
        			; 違う値 → SR以降
	OR	010H		;高速RAMアクセスモード/メインRAM
	OUT	(032H),A	;メインRAM F3C8H の値を高速RAM側から書き換えて、
	LD	HL,0F3C7H	;メインRAMが変わればひとつのRAM（FASTTV=0）
	LD	B,(HL)
	AND	0EFH		;高速RAMアクセスモード/高速RAM
	OUT	(032H),A
	LD	A,B
	CPL
	LD	(HL),A
	LD	C,A
	IN	A,(032H)
	OR	010H		;高速RAMアクセスモード/メインRAM
	OUT	(032H),A
	LD	A,(HL)
	LD	(HL),B
	SUB	C		;ひとつのRAMなら0、ふたつなら2B+1（0にならない）
	RET
;
;	X1  ディスクアクセス
;
READ_DISK_X1:
	PUSH	AF
	PUSH	DE
	CALL	READ_DISK_X1_2D
	POP	DE
	INC	E
	POP	AF
	DEC	A
	JR	NZ,READ_DISK_X1
	RET
READ_DISK_X1_2D:		;ディスクリード
	PUSH	HL
	CALL	SEEK
	POP	HL
	RET	C
	LD	A,80H
	LD	C,0FAH		;MB8877A セレクタレジスタ
	OUT	(C),E
	LD	C,0F8H		;MB8877A ステータス／コマンドレジスタ
	OUT	(C),A
	LD	A,26
DELAY:
	DEC	A
	JR	NZ,DELAY

	LD	C,0FBH
DRD1:
	LD	A,B
	IN	A,(0F8H)	;MB8877A ステータス／コマンドレジスタ
	RRCA
	RET	NC
	RRCA
	JR	NC,DRD1
	INI
	INC	B
	JR	DRD1

SEEK:
	INC	E
	SRL	D
	SBC	A,A
	AND	10H		;SIDE
	LD	HL,0FF87H	;DRIVE
	OR	(HL)
	LD	BC,0FFCH	;モーター制御、サイド選択、 ドライブ選択
	OR	80H		;モーターオン
	OUT	(C),A
	LD	A,B
	IN	A,(0FFH)
	CALL	BUSY
	RET	C
	LD	HL,CYLINDER
	LD	A,D
	XOR	(HL)
	LD	(HL),D
	CPL
	RET	Z		;シークの必要なし
	LD	A,D
	ADD	A,0FFH
	SBC	A,A
	AND	18H		;シーク(0)/リストア($18)
	JR	Z,SET_CYL
	LD	C,0FDH
	IN	C,(C)
SET_CYL:
	LD	C,0FBH		;MB8877A データレジスタ
	OUT	(C),D
	LD	C,0F8H		;MB8877A ステータス／コマンドレジスタ
	OUT	(C),A
BUSY:
	LD	A,26
BUSY1:
	DEC	A
	JR	NZ,BUSY1

	LD	C,0F8H		;MB8877A ステータス／コマンドレジスタ
READY:
	LD	H,C
READY2:
	IN	A,(C)
	AND	081H
	RET	Z
	LD	A,1AH
	IN	A,(01H)		;8255 ポートB
	RLCA
	XOR	H
	RRCA
	JR	NC,READY2
	DEC	H
	JR	NZ,READY2
	RET

	DS	081FFH-$
	DB	0
