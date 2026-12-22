# Can an interrupted save preserve a whole file set?

## Implementation

The x86 kernel alternates between floppy sectors 10 and 11. Each header contains a 16-bit magic value, a generation and two 16-bit running sums. Start the first sum at the generation and the second at zero. For each payload byte add it to the first sum, then add the first sum to the second, wrapping both at 16 bits. Before loading, check both sums and every slot terminator. Copy only the newest valid generation into RAM. Generation 65,535 stops further writes to avoid wraparound. No valid copy means load returns ERR without modifying files.

## Reproduction

Run `node study.js` from this directory. It executes the bundled guest with a simplified BIOS. It saves eight full-length files three times, each with a different repeated letter. For every prefix length from 0 through 512 it overlays that many bytes of the third write on the prior disk and reboots. The test compares all 512 RAM bytes with the second and third snapshots.

| Outcome | Count |
|---|---:|
| Previous snapshot | 509 |
| New snapshot | 4 |
| Mixed or unreadable file set | 0 |

The final three payload bytes are identical padding or terminators, so the last four prefixes all contain a complete new snapshot. A second sweep inverts the low bit of each byte individually in the newest sector. All 512 cases recover the prior generation. A final check damages both copies and verifies that a failed load preserves current RAM.

Run `python qemu_test.py` for a separate BIOS test with real emulated disk I/O. A temporary image receives two saves, restarts and loads the second version. The test then changes one byte offline and boots again to verify fallback. See [recorded output](qemu-run.txt).

## Limits

This experiment covers specific prefix failures and low-bit errors on one workload. The sums can collide. This is neither a power-loss guarantee nor a security mechanism. The emulator test does not interrupt a running physical disk. Future work includes randomized sector damage, BIOS read failures and generation rollover.
