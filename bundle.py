"""Generate an offline educational simulator from GNU binutils output."""
from pathlib import Path
from subprocess import check_output
import json
import re

disk = Path("neuro.img").read_bytes()
assert len(disk)==1474560 and disk[510:512]==bytes.fromhex("55aa")
symbols = {line.split()[2]:int(line.split()[0],16)+0x7c00
           for line in check_output(["nm","-n","boot.o"],text=True).splitlines()}
code = {}
for start,end in [("_start","drive"),("kernel","old09")]:
    listing = check_output(["objdump","-D","-b","binary","-mi386","-Maddr16,data16,intel",
        "--adjust-vma=0x7c00",f"--start-address={symbols[start]}",f"--stop-address={symbols[end]}",
        "neuro.img"],text=True)
    for line in listing.splitlines():
        parts = line.split("\t")
        if len(parts)!=3:
            continue
        address = int(parts[0].strip()[:-1],16)
        op,*args = parts[2].split(maxsplit=1)
        operands = args[0] if args else ""
        code[address] = [address+len(parts[1].split()),op,*operands.split(",")]
payload = dict(code=code,labels=symbols,image=list(disk[:4608]))
script = "const firmware="+json.dumps(payload,separators=(",",":"))+";\n"+Path("machine.js").read_text(encoding="utf8")+"\n"+Path("experiments.js").read_text(encoding="utf8")
Path("NeuroOS.html").write_text(Path("monitor.html").read_text(encoding="utf8").replace("/*MACHINE*/",script),encoding="utf8")
