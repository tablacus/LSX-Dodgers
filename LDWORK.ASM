
;	LSX-Dodgers WORK0

;	CP/M互換BIOS
;	システムワーク
;	割り込みベクタ
;	LSX-Dodgers独自BIOSエントリ

;	BOOT:アドレス下位1バイトが0になるように
;	ALIGN	256
CHECK_FREESIZE	EQU	WORKAD-AT_WORK
AT_WORK:
	DS	CHECK_FREESIZE

CPM_BOOT:
	JP	0
_SYS00:		;(BDOS)プログラム終了
CPM_WBOOT:
	JP	WBOOT1
CPM_CONST:
	JP	CONSTX
_SYS07:		;(BDOS)コンソール直接入力
CPM_CONIN:
	JP	FLGET
CPM_CONOUT:
	JP	CONOUT1

DECBF:				;10進数表示時のバッファ(5バイト)
	DS	5
RR_BUF_HL	EQU	DECBF	;CP/M互換ファイルアクセスの際のランダムレコードの一時的な保管場所
RR_BUF_A	EQU	DECBF+2	;計3バイト

FDRV:
	DB	0
FNAME:
	DS	36
SFILE:				;ディレクトリ検索キャッシュ
	DS	33		;DRV FILENAME
_DISKE:
	JP	SHOW_ERROR

LEFTX:	DW	0
DTAX:	DW	0

;	PSGのビープ音のデータ(X1)
BEEPD:
	DB	0,08EH,1,0,00BH,0,00CH,010H
	DB	007H,03EH,008H,010H,00DH,0,0FFH
;
RTC_YY	EQU	BEEPD+1	;RTCのバッファ年(88)
RTC_MW	EQU	BEEPD+2	;RTCのバッファ月(88)
RTC_DD	EQU	BEEPD+3	;RTCのバッファ日(88)
RTC_TT	EQU	BEEPD+4	;RTCのバッファ時(88)
RTC_MM	EQU	BEEPD+5	;RTCのバッファ分(88)
RTC_SS	EQU	BEEPD+6	;RTCのバッファ秒(88)
ROM_SLT	EQU	BEEPD+1	;ROMのスロット(MSX)
ZERO	EQU	BEEPD

CHECK:
	DB	0

OK:
	DB	"OK$"
	DS	5
COMERM:
	DB	"Error!$"
;	システムワークエリア
;	_CYL0:アドレス下位1バイトが080Hになるように
_CYL0:
	DB	0FFH	;Cylinder
_CYL1:
	DB	0FFH	;Cylinder
_CYL2:
	DB	0FFH	;Cylinder
_CYL3:
	DB	0FFH	;Cylinder
_DRIVE:
	DB	0	;unit number
_SEEKSP:
	DB	0	;Seek speed
_ISEEK:
	DB	50	;
_INSFLG:
	DB	0	;Insert mode
_DRV:
	DB	0
_DSK:
	DB	0FFH
_DTA:
	DW	00080H
_CTC:
	DW	0
_TXADR:
	DW	0
_KEYPS:
	DW	0
_KEYD:
	DB	000H	;キーデータ
_KEYST:
	DB	0FFH	;キーステータス(SHIFT,CTRLの状態)
_KEYSP_L:
	DB	KEYSP_L	;オートリピートの速度
_KEYSP_H:
	DB	KEYSP_H	;オートリピートの速度
_COLORF:
	DB	COLORF	;色
_LINE:
	DB	LINE

			;次のファイルの検索(C=12)で使用するFCB
_FCB:
	DW	0	;SEARCH FILES
_FBPS:
	DW	0	;    //
_FBAD:
	DW	0	;    //
_FBCNT:
	DB	0	;    //
_FILEN:
	DB	0	;    //
_DIRF:
	DB	0	;bit7:ディレクトリ bit0-6:セクタインデックス
	DS	1
_WTFATF:
	DB	0	;FATバッファの更新フラグ
	DS	1
_WTDBF:
	DB	0	;データバッファの更新フラグ
_DBDRV:
	DB	0FFH	;データバッファにあるデータを読み込んだドライブ
_DBSEC:
	DW	0	;データバッファにあるデータを読み込んだセクタ番号
_DPB:
	DW	0
_FATDRV:
	DB	0FFH	;FATバッファに読み込んでいるドライブ
_FATIX:
	DB	0	;FATバッファに読み込んでいるインデックス
_FAKEFREE:
	DW	0	;偽の残量（FATサイズが大きくなると重くなるのでその対策）

	DS	2
;	画面周りのデータ
CRTCD:
	DB	06FH
_WIDTH:
	DB	WIDTH
	DB	059H
M88_FLG:			;bit0: 高速RAM
	DB	038H
TVRAMTOP:
	DB	01FH,002H
_LINE2:
	DB	019H
WKE4:
	DB	01CH
WKE6:
MZ_CURSOR:
	DB	000H
WK40:
	DB	007H
_PAGE_MINUS:
	DW	0-WIDTH*LINE
_WIDTH_MINUS:
	DW	0-WIDTH
WK30:
M7_FLG:				;bit0: QD Support
	DB	00CH		;bit1: PCG Support
WK1FD0:
WK31:
	DB	020H

;	割り込みベクタ(X1)
CTC0:	DW	INTCTCE
CTC1:	DW	INTCTCE
CTC2:	DW	INTCTCE
CTC3:	DW	INTCTCE
INTVEC:	DW	INT

;	LSX-Dodgers 独自BIOS

_INKEY:	JP	INKEY
_PRINT:	JP	PRINT
_SCRN:	JP	SCRN
_POS:	JP	POS
_LOC:	JP	LOC
_CHGDRV:
	JP	CHGDRV
_GETDPB:
	JP	GETDPB
_FFLUSH:
	JP	FFLUSH
_RDFATX:
	JP	RDFATX
_RDFAT:	JP	RDFAT
_WTTRK:	JP	WTTRK
_FDRD:	JP	FDRD
_FDWT:	JP	FDWT
_BPB2DPB:
	JP	BPB2DPB
_BREAK:
	JP	END_BATCH
_GNCL:
	JP	GNCL		; self-modifying code
GNCPAT	EQU	$-2
_SNCL:
	JP	SNCL		; self-modifying code
SNCPAT	EQU	$-2
_COMANL:
	JP	COMANL

_WE:
