;
; 役割：セクタ10に置く共通ファイルローダー。X1とPC-8801でディスク読み込み部分を切り替える。
;	デュアルブート sector 10
;
	ORG	LOADER
; 検索する8.3形式ファイル名。PC-8801起動時は2文字が"88"にパッチされる。
FNAME:
	DB	"LD      BIN"
PFNAME88	EQU	FNAME+2
;	DB	"LD88    BIN"	;PC-8801高速RAMあり
;	DB	"LD8X    BIN"	;PC-8801高速RAMなし
	DB	0

STACK	EQU	08240H
READDISKEX	EQU	509EH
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

; PC-8801のディスクサブシステムとのコマンド／データ送受信に使用するBIOSエントリ。
;	BIOS ROM(PC-8801)

; ディスクサブシステムへコマンドを送るBIOSルーチン。
BIOS_PUTCOM		EQU	037CCH
; ディスクサブシステムへパラメータ／データを送るBIOSルーチン。
BIOS_PUTDAT		EQU	037D2H
; ディスクサブシステムからデータを1バイト受信するBIOSルーチン。
BIOS_GETDAT		EQU	03847H

; X1起動入口。IPL ROMを有効にしてから共通ローダーへ進む。
EXEC:				;Start X1
	LD	A,01DH
	OUT	(0),A		;IPL ROM ON(X1)
	JR	EXEC_COMMON
; PC-8801起動入口。
EXEC88:				;Start 88
				;ファイル名を LD88.BIN にする
	CALL	CHKFAST
	LD	H,L		;高速ROMあり HL="88"
	JR	NZ,EXEC88_FASTROM
	LD	H,'X'		;高速ROMなし HL="8X"
EXEC88_FASTROM:
	LD	(PFNAME88),HL
				;セクタ読み込みを88に差し替える
	DB	03EH		;LD A,?
	PUSH	AF
	LD	(READ_DISK),A
	DB	021H		;LD HL,??
	LD	A,0DH		;エグゼキュート
	LD	(PREAD_DISK1),HL
EXEC_COMMON:
	LD	DE,1		;FATを読み込む
	LD	HL,FATBF
	LD	A,2
	CALL	READ_DISK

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
	INC	DE		;次のディレクトリに進む
	JR	DIR1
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
				;IPLのREADルーチン(320KB用で読み込みできるように調整)
	LD	C,L		;0-8 (セクタ番号 - 1)
	LD	B,H		;B=0
	LD	L,A		;A=トラック
	ADD	HL,HL		;*2
	ADD	HL,HL		;*4
	ADD	HL,HL		;*8
	ADD	HL,HL		;*16
	ADD	HL,BC
	EX	DE,HL		;DE=トラック * 16 + セクタ番号 - 1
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
	EX	DE,HL
	LD	BC,8
	ADD	HL,BC
	EX	DE,HL
; ディレクトリ1セクタ読み込み用の入口。セクタ数を1にして共通READへ入る。
READ_DISK_1:
	LD	A,1
; 機種別ディスクREAD入口。X1ではIPLのREADルーチンへJPし、PC-8801では後続コードを実行するよう書き換える。
READ_DISK:
	JP	0021AH		;IPL用ディスクREAD(X1)
; PC-8801側READ処理でセクタ数を使うための退避命令（起動時のパッチ用コードとしてコメントアウト）。
;	PUSH	AF		;PC-8801
; PC-8801側ではサブシステムのEXECUTEコマンドを使用する。
;	LD	A,0DH		;エグゼキュート
PREAD_DISK1	EQU $-2
	CALL	PUTCOM
	LD	A,HIGH READDISKEX
	CALL	PUTDAT
	LD	A,LOW READDISKEX
	CALL	PUTDAT
	LD	A,E		;クラスタ番号
	CALL	PUTDAT
	LD	A,D		;クラスタ番号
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

PUTDAT_A_0:
	CALL	PUTDAT
	XOR	A
	JP	PUTDAT

CHKFAST:			;メインRAM F3C8H の値を高速RAM側から書き換えて、
	IN	A,(032H)	;メインRAMが変わればひとつのRAM（FASTTV=0）
	OR	010H
	OUT	(032H),A
	LD	HL,0F3C8H
	LD	B,(HL)
	AND	0EFH
	OUT	(032H),A
	LD	A,B
	CPL
	LD	(HL),A
	LD	C,A
	IN	A,(032H)
	OR	010H
	OUT	(032H),A
	LD	A,(HL)
	LD	(HL),B
	LD	L,'8'
	SUB	C		;ひとつのRAMなら0、ふたつなら2B+1（0にならない）
	RET	Z
	IN	A,(032H)
	OR	010H		;高速RAMアクセスモードOFF
	OUT	(032H),A
	RET

;	コマンド送信
PUTCOM:
	PUSH	AF
	LD	A,00FH
	OUT	(0FFH),A	;ディスクサブシステムI/F 8255 コントロール
	POP	AF
;	通常ハンドシェイク（ホストが送信）
PUTDAT:
	PUSH	AF
PUTDAT1:
	IN	A,(0FEH)	;ディスクサブシステムI/F 8255 ポートC
	AND	2		;RFD
	JR	Z,PUTDAT1
	LD	A,00EH		;ATN=0
	OUT	(0FFH),A	;ディスクサブシステムI/F 8255 コントロール
	POP	AF
	OUT	(0FDH),A	;標準状態ではサブシステムへのデータ送信ポート
	PUSH	AF
	LD	A,9		;DAV=1
	OUT	(0FFH),A
PUTDAT2:
	IN	A,(0FEH)	;ディスクサブシステムI/F 8255 ポートC
	AND	4		;DAC
	JR	Z,PUTDAT2

	LD	A,8		;DAV=0
	OUT	(0FFH),A
PUTDAT3:
	IN	A,(0FEH)	;ディスクサブシステムI/F 8255 ポートC
	AND	4		;DAC
	JR	NZ,PUTDAT3
	POP	AF
	RET

;	通常ハンドシェイク（ホストが受信）
GETDAT:
	LD	A,00BH		;RFD=1
	OUT	(0FFH),A	;ディスクサブシステムI/F 8255 コントロール
GETDAT1:
	IN	A,(0FEH)	;ディスクサブシステムI/F 8255 ポートC
	RRCA			;DAV
	JR	NC,GETDAT1

	LD	A,00AH		;RFD=0
	OUT	(0FFH),A	;ディスクサブシステムI/F 8255 コントロール

	IN	A,(0FCH)	;標準状態ではサブシステムからのデータ受信ポート
	PUSH	AF
	LD	A,00DH		;DAC=1
	OUT	(0FFH),A	;ディスクサブシステムI/F 8255 コントロール

GETDAT2:
	IN	A,(0FEH)	;ディスクサブシステムI/F 8255 ポートC
	RRCA			;DAV
	JR	C,GETDAT2

	LD	A,00CH		;DAC=0
	OUT	(0FFH),A
	POP	AF
	RET

	DS	081FFH-$
	DB	0
