"""Real BIOS, keyboard and floppy test. Only a temporary image is changed."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import os

def session(directory,commands):
    binary=shutil.which("qemu-system-i386") or shutil.which("qemu-system-x86_64")
    if not binary:
        binary=str(Path(os.getenv("ProgramFiles",r"C:\Program Files"))/"qemu/qemu-system-i386.exe")
    log=directory/"console.log"
    log.unlink(missing_ok=True)
    with subprocess.Popen([binary,"-accel","tcg","-display","none","-monitor","stdio",
                           "-debugcon","file:console.log","-serial","none","-boot","a",
                           "-drive","file=lab.img,format=raw,if=floppy"],cwd=directory,
                           stdin=subprocess.PIPE,stdout=subprocess.DEVNULL,text=True) as proc:
        def wait_prompt(count):
            until=time.monotonic()+15
            while time.monotonic()<until:
                text=log.read_bytes().decode("ascii","replace").replace("\r","") if log.exists() else ""
                if text.count("os> ")>=count:return text
                if proc.poll() is not None:break
                time.sleep(.04)
            raise AssertionError(text)
        try:
            wait_prompt(1)
            for i,(command,expected) in enumerate(commands,2):
                for ch in command+"\n":
                    key={" ":"spc","\n":"ret"}.get(ch,ch)
                    proc.stdin.write("sendkey "+key+" 30\n")
                    proc.stdin.flush()
                    time.sleep(.08)
                text=wait_prompt(i)
                assert text.endswith("os> "+command+"\n"+expected+"\nos> "),text
            print(text)
        finally:
            if proc.poll() is None:
                proc.stdin.write("quit\n")
                proc.stdin.flush()
                try:proc.wait(timeout=5)
                except subprocess.TimeoutExpired:proc.kill()

if __name__=="__main__":
    with tempfile.TemporaryDirectory() as tmp:
        directory=Path(tmp)
        image=directory/"lab.img"
        shutil.copyfile("neuro.img",image)
        session(directory,[("t","A"),("b","B"),("z2","OK"),("p","A=2 B=0 C=-"),
            ("g","IRQ0: 18 slices / 3 workers"),("w0 alpha","OK"),("s","OK"),
            ("w0 bravo","OK"),("s","OK")])
        session(directory,[("l","OK"),("r0","bravo")])
        disk=bytearray(image.read_bytes())
        disk[5120+8]^=1
        image.write_bytes(disk)
        session(directory,[("l","OK"),("r0","alpha")])
        print("QEMU passed: scheduling, IRQ0, two saves, cold boot and damaged-sector fallback.")
