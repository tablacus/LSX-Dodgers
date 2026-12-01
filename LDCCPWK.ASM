
;	LSX-Dodgers CCP WORK

;	CCPワーク
;	PATHおよびバッチファイル用FCB
;	CCP用の文字列

PATHX	EQU	64
PATHD:	DS	PATHX
PATHE:	DB	0

DTA_CCP:
	DS	37

FCB_BAT:
	DS	37

DIRMES:	DB	"   <DIR>  $"
FREE:	DB	" free $"
