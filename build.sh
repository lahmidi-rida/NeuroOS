#!/bin/sh
set -eu
cd "$(dirname "$0")"
as --32 boot.S -o boot.o
ld -m elf_i386 -Ttext 0x7c00 --oformat binary -o neuro.img boot.o
test "$(wc -c < neuro.img)" -eq 4608
truncate -s 1474560 neuro.img
python3 bundle.py
