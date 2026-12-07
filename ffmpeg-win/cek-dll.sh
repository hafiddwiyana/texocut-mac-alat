#!/bin/bash
# Cek: exe/dll hasil rakit hanya bergantung pada DLL bawaan Windows + DLL ffmpeg sendiri
# (bukan libstdc++ / libgomp / libwinpthread / zlib1 dst. yang tidak ikut dibawa). Pakai: cek-dll.sh <folder hasil>
H="$1"; OD="${OBJDUMP:-x86_64-w64-mingw32-objdump}"; G=0
for f in "$H"/*.exe "$H"/*.dll; do
  D=$("$OD" -p "$f" | awk '/DLL Name:/{print $3}')
  X=$(echo "$D" | grep -viE '^(kernel32|user32|advapi32|ole32|oleaut32|shell32|gdi32|bcrypt|msvcrt|ucrtbase|ws2_32|secur32|psapi|shlwapi|mfplat|mf|mfuuid|strmiids|dwrite|usp10|ntdll|cfgmgr32|setupapi|avicap32|api-ms-win-.*|av(codec|device|filter|format|util)-[0-9]+|sw(resample|scale)-[0-9]+)\.dll$' || true)
  if [ -z "$X" ]; then echo "OK    $(basename "$f") hanya DLL Windows/ffmpeg ($(echo $D | wc -w) buah)"; else echo "GAGAL $(basename "$f") bergantung: $(echo $X)"; G=1; fi
done
exit $G
