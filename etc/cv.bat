python file2mzt.py ..\cmd\mz15w80\mz15w80.com mz15w80.mzt --name MZ15W80.COM --load 0x0100 --exec 0x0100
python file2mzt.py ..\cmd\format\format.com format.mzt --name FORMAT.COM --load 0x0100 --exec 0x0100
python file2mzt.py autoexec.bat autoexec.mzt --name AUTOEXEC.BAT --load 0x0100 --exec 0x0100
copy /b ..\ldi.mzt+autoexec.mzt+format.mzt+mz15w80.mzt qd.mzt
