
;	LSX-Dodgers TABLE 割り込みベクタとI/Oルーチン

;	割り込みベクタテーブル（IRXRDY、IVRTC など）
;	先行キー入力バッファ（KEYBF）
;	バンク切り替え用スタック（EXTSP）

	ALIGN	256
CHECK_INTVEC:
;
;	割り込みベクタ:アドレス下位1バイトが0になるように
;	高速RAM(0F000H-0FFFFH)と被らないようにする
;
IRXRDY:
	DW	INTE88
IVRTC:
	DW	INTE88
ICLOCK:
	DW	INTE88
IINT4:
	DW	INTE88
IINT3:
	DW	INTE88
IINT2:
	DW	INTE88
IFDINT1:
	DW	INTE88
IFDINT2:
	DW	INTE88

;	先行キー入力バッファ
KEYBF:
	DS	020H

KEYDT:	DB	0		;バッファに入れた最後のキー
KEYAR:	DB	0		;リピート開始までのフレーム数
KEYLCK:	DB	0		;1:全部離すまで入力しない
VRSTS:	DB	0		;前回のVRTCの状態

;	バンク切り替え時のスタック
	DS	030H-1
EXTSP:

