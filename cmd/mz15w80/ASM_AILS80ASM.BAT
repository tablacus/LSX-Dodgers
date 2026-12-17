rem
rem Assemble batch for AILZ80ASM
rem <https://github.com/AILight/AILZ80ASM>
rem

set ASM=\tool\AILSZ80\AILZ80ASM.exe

python mkfont.py
%ASM% -lst -bin MZ15W80.BIN -i MZ15W80R.ASM -f -sym -equ
%ASM% -lst -bin MZ15W80.COM -i MZ15W80.ASM -f -sym
