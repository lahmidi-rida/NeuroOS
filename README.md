# NeuroOS

**Recovery experiment** · [Can a previous save survive an interrupted write?](STUDY.md) · [Recorded results](study.json)

A bootable 16-bit x86 teaching kernel and an offline browser monitor. Step through a context switch, inspect a bitmap allocator and move eight small files between RAM and a virtual floppy.

## Verified behavior

| Experiment | Observation |
|---|---|
| QEMU with a disposable floppy | Three cold boots, IRQ0 rotation, saved file reload and fallback after sector corruption |
| Interrupted writes | 513 prefix lengths, no mixed file sets observed |
| Single-bit faults | 512 of 512 flipped low bits in the newest sector triggered fallback |
| Scheduling | Mean wait of 2.33 quanta for round robin and 1.33 for shortest remaining time on bursts 3, 1, 2 |

[QEMU console transcript](qemu-run.txt) and [recovery protocol](STUDY.md)

Try **Shortest first** and **Round robin** on a reset task set. Toggle suspension with z0 through z2. The scheduler comparison runs a fresh copy of the machine for each policy. The separate FIFO, LRU and optimal page-replacement visualizer operates on a reference string. This real-mode kernel does not implement hardware paging or memory isolation.

## Run the demo

Open **NeuroOS.html** directly in a desktop browser or double-click **Start-NeuroOS.cmd** on Windows. The bundled page needs no installation. It interprets the instructions in the linked program using a build-time disassembly, with simplified BIOS services. The screen and side panels share one memory model.

1. Click **Round robin** six times. The trace is A → B → C → A → C → A. The seventh step returns idle. Compare the remaining work and saved stack pointers.
2. Allocate two blocks and click block 0 to release it. Type **m** to see .#...... on the console.
3. Enter **w0 hello**, then **s**. Click **Soft reboot**. Enter **l** then **r0** to restore and read the file. The browser disk survives soft reboot only. Closing or reloading the page loses it.
4. Type **k** to read the interrupt counter in hexadecimal. Use **q** to halt.

## Boot the binary in QEMU

Use an emulator and a disposable image copy only. The save operation writes a raw sector on the boot floppy. Never attach a physical disk. On Windows install QEMU on PATH and run **Run-QEMU.cmd**. It reuses data/neuro-v2.img on subsequent runs. On Linux or WSL with QEMU installed, run

```sh
mkdir -p data
test -f data/neuro-v2.img || cp neuro.img data/neuro-v2.img
qemu-system-i386 -drive file=data/neuro-v2.img,format=raw,if=floppy -boot a
```

Run **s** before closing QEMU and **l** after starting it again. Rebuilding replaces the clean neuro.img. An existing neuro-v2.img retains its old kernel and data. Use a fresh copy under another filename to test new builds.

## Shell reference

| Input | Effect |
|---|---|
| h | Print help |
| b / z0 / z1 / z2 | Step the shortest remaining task or toggle suspension for A, B or C |
| t / p / x | Run one quantum, print remaining steps, reset tasks |
| a / f3 / m | Allocate the first free 64-byte block, release block 3, show bitmap |
| w0 text / r0 / d0 | Write, read or clear RAM slot 0. Slots range from 0 to 7 |
| s / l | Save or replace all eight RAM slots using alternating sectors 10 and 11 |
| k / q | Show IRQ1 count or halt |

Commands use the first lowercase character. Input is limited to 63 printable ASCII characters, so a file holds up to 60 typed characters. An empty slot reads as a blank line. ERR indicates invalid input, a full bitmap, a double free, a rejected slot layout or a BIOS disk error.

## What runs inside the kernel

The original boot sector loads eight sectors starting at 0000:7E00. The kernel preserves the original shell, RAM slots and bitmap allocator. The new scheduler transfers execution onto one of three independent stacks. Its shared worker uses BX for the task ID, CX for remaining work and DL for the letter. Each worker yields back to the shell after one unit.

```mermaid
flowchart TD
  A[Shell receives t] --> B{Runnable task?}
  B -->|No| C[Print idle]
  B -->|Yes| D[Save shell frame and SP]
  D --> E[Restore task SP and registers]
  E --> F[Return into worker]
  F --> G[Update remaining steps]
  G --> H[Save task frame and SP]
  H --> I[Restore shell and print letter]
```

PUSHA and POPA save and restore general registers. CALL and RET preserve the instruction pointer. The initial frame is 18 bytes including the return address. Stack tops are 0x9400, 0x9800 and 0x9C00. The kernel disables interrupts during the short worker step and restores them on return. All tasks share one segment and address space. This is cooperative switching with no timer preemption, process isolation or independent flags and segment state.

IRQ1 hooks interrupt vector 09h and chains to the prior BIOS handler. The BIOS still translates keys and acknowledges the controller. Real make and break codes can both count. The browser simulates one interrupt per character. The count wraps at 65,536.

Each save probes both slots before overwriting the older copy. Each 512-byte sector holds an eight-byte header followed by eight 63-byte records. In RAM each record has an extra padding byte. Old single-sector files have a different layout. Keep an untouched copy of earlier images. A failed read aborts the operation. The allocator tracks ownership without enforcing isolation.

## Build and verify

On Windows use python build_windows.py with WinLibs MinGW binutils. For Linux use GNU binutils, Python 3.11+, Node.js and a Linux shell. The independent CPU test additionally needs Unicorn.

```sh
sh build.sh
node study.js
python3 qemu_test.py
node test_machine.js
python3 -m pip install -r requirements.txt
python3 test_boot.py
```

The build checks the 4,608-byte payload and boot signature, pads to a 1,474,560-byte floppy and generates the standalone page. The Node test compares the embedded bytes with the image and exercises the scheduler, memory, keyboard hook and disk behavior. The simulator supports just this instruction subset, flat addressing and selected flags. It reads GNU objdump output and does not decode arbitrary binaries or model hardware timing.

The Unicorn suite executes the binary with stubbed BIOS calls and checks vector installation. It does not inject physical keyboard interrupts. GitHub Actions runs both suites after a rebuild. The QEMU integration test requires qemu-system-i386 or qemu-system-x86_64. It drives the keyboard through the monitor and captures guest output on port 0xe9.

## Timer and editor extension

Use g for a separate preemption demonstration. The kernel installs a temporary IRQ0 handler, chains the BIOS handler, rotates three non-yielding workers for 18 slices and restores the original vector. Worker stacks end at A000, A400 and A800 hex in segment zero. Each interrupt frame includes FLAGS, CS and IP. The browser substitutes a deterministic timer every 16 worker iterations and stubs the BIOS timer call. It displays the counters separately from the original cooperative scheduler.

In QEMU press v and Enter for a BIOS VGA mode 13h file launcher. Eight tiles represent slots 0–7 in row order. Select a digit, type replacement text, and press Enter or Esc. Use s to persist. The browser has a separate HTML editor and uses v to focus it. The VGA editor was not included in the automated QEMU sequence.
