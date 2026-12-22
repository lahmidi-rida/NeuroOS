"""Build the BIOS image using the WinLibs MinGW binutils distribution."""
from pathlib import Path
from subprocess import check_call
import sys
import os

os.chdir(Path(__file__).resolve().parent)
check_call(['as','--32','boot.S','-o','boot.o'])
check_call(['ld','-m','i386pe','--image-base','0','--section-alignment','4',
            '--file-alignment','4','-Ttext','0x7c00','-e','_start','-o','kernel.exe','boot.o'])
check_call(['objcopy','-O','binary','-j','.text','kernel.exe','kernel.bin'])
data=Path('kernel.bin').read_bytes()
assert len(data)==4608 and data[510:512]==b'\x55\xaa'
Path('neuro.img').write_bytes(data.ljust(1474560,b'\0'))
check_call([sys.executable,'bundle.py'])
