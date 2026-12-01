
;	LSX-Dodgers TABLE 割り込みベクタとI/Oルーチン

;	割り込みベクタテーブル（IRXRDY、IVRTC など）
;	先行キー入力バッファ（KEYBF）
;	バンク切り替え用スタック（EXTSP）

	ALIGN	256

;
;	割り込みベクタ:アドレス下位1バイトが0になるように
;	高速RAM(0F000H-0FFFFH)と被らないようにする
;
IRXRDY:
	DW	INTE88
IVRTC:
	DW	INTVRTC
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

;	バンク切り替え時のスタック
	DS	030H-18
EXTSP:

