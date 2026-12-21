
;	LSX-Dodgers CCP
;	PC-8801mkIISR

;	ウォームブート時のスタック復元、高速RAMモード設定、VRTC割り込みベクタ・マスクの再設定、キー状態初期化

WBOOT1:
	LD	SP,(SYSTEM+1)
#IF EXISTS NO_FASTRAM	;高速RAMがない
#ELSE			;高速RAMがある
	IN	A,(032H)
	OR	10H		;高速RAMアクセスモードOFF
	OUT	(032H),A
#ENDIF
	LD	A,IVRTC/256
	LD	HL,_KEYD
	LD	(HL),0		;必ずBDOS0+13Hが「0」になるようにする
	LD	I,A
	LD	A,(WKE6)
	OR	2		;VRTC割り込みマスク
	OUT	(0E6H),A	;割り込みマスク
	LD	(WKE6),A
	LD	A,(WKE4)
	OUT	(0E4H),A	;割り込みレベル設定

	EI
	CALL	CHKEY
	CALL	KEYBC_IFBREAK
	LD	A,4
	CALL	MSG_A
