"""Independent CPU checks with Unicorn and stubbed BIOS calls."""
from pathlib import Path
from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INTR
from unicorn.x86_const import *


def boot(commands,disk=None):
    if disk is None:
        disk=bytearray(Path("neuro.img").read_bytes())
    assert disk[510:512]==b"\x55\xaa"
    cpu=Uc(UC_ARCH_X86,UC_MODE_16)
    cpu.mem_map(0,1024*1024)
    cpu.mem_write(0x7c00,bytes(disk[:512]))
    keys=iter("\r".join(commands+["q"])+"\r")
    out=[]

    def bios(u,n,_):
        ax=u.reg_read(UC_X86_REG_AX)
        if n==0x13:
            bx=u.reg_read(UC_X86_REG_BX)
            cx=u.reg_read(UC_X86_REG_CX)
            if (ax,cx)==(0x208,2):
                u.mem_write(bx,bytes(disk[512:4608]))
            elif ax==0x201 and cx in (10,11):
                u.mem_write(bx,bytes(disk[(cx-1)*512:cx*512]))
            elif ax==0x301 and cx in (10,11):
                disk[(cx-1)*512:cx*512]=u.mem_read(bx,512)
            else:
                raise AssertionError((ax,cx))
            u.reg_write(UC_X86_REG_EFLAGS,u.reg_read(UC_X86_REG_EFLAGS)&~1)
        elif n==0x10:
            if ax>>8==14:
                out.append(chr(ax&255))
        elif n==0x16:
            u.reg_write(UC_X86_REG_AX,ord(next(keys)))
        else:
            raise AssertionError(n)

    cpu.hook_add(UC_HOOK_INTR,bios)
    cpu.emu_start(0x7c00,0xffff,count=500000)
    result="".join(out)
    assert result.endswith("os> q\r\n"),result
    assert cpu.reg_read(UC_X86_REG_SP)==0x7c00
    assert int.from_bytes(cpu.mem_read(0x24,2),"little")>=0x7e00
    return result.split("\r\n")[4:-2:2]


if __name__=="__main__":
    assert boot(["w0 hello","w1 world","r0","r1","r9"])==["OK","OK","hello","world","ERR"]
    assert boot(["a"]*9+["f3","m","f3","a"])==list("01234567")+["ERR","OK","###.####","ERR","3"]
    assert boot(["t"]*7+["x","t","p"])==list("ABCACA")+["idle","OK","A","A=2 B=1 C=2"]
    disk=bytearray(Path("neuro.img").read_bytes())
    assert boot(["w7 hello","s","d7","r7"],disk)==["OK","OK","OK",""]
    assert boot(["l","r7"],disk)==["OK","hello"]
    disk[4608:5120]=b"!"*512
    assert boot(["w0 keep","l","r0"],disk)==["OK","ERR","keep"]
    print("Unicorn CPU checks passed")
