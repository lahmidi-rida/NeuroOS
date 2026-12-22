.code16
.intel_syntax noprefix
.global _start
_start:
    ljmp 0, entry
entry:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7c00
    sti
    cld
    mov [drive],dl
    mov bx, 0x7e00
    mov ax, 0x0208
    mov cx, 2
    xor dh, dh
    int 0x13
    jc error
    jmp kernel
drive: .byte 0
error:
    mov ax, 0xe21
    int 0x10
    jmp error
.org 510
.word 0xaa55
kernel:
    mov ax, 3
    int 0x10
    # Observe IRQ1 then chain the BIOS handler for decoding and acknowledgement.
    cli
    mov ax,[0x24]
    mov [old09],ax
    mov ax,[0x26]
    mov [old09+2],ax
    mov word ptr [0x24],offset keyboard
    mov word ptr [0x26],0
    sti
    call reset_tasks
    mov si, offset banner
    call puts
prompt:
    mov si, offset cursor
    call puts
    mov di, offset line
read:
    xor ah, ah
    int 0x16
    cmp al, 13
    je execute
    cmp al, 8
    je back
    cmp al, 32
    jb read
    cmp di, offset line+63
    jae read
    stosb
    call emit
    jmp read
back:
    cmp di, offset line
    je read
    dec di
    mov si, offset erase
    call puts
    jmp read
execute:
    xor al, al
    stosb
    call newline
    mov al, [line]
    cmp al,'h'
    je help
    cmp al,'w'
    je write
    cmp al,'r'
    je show
    cmp al,'a'
    je alloc
    cmp al,'f'
    je free
    cmp al,'t'
    je tick
    cmp al,'m'
    je memory
    cmp al,'k'
    je keys
    cmp al,'s'
    je save
    cmp al,'l'
    je load
    cmp al,'d'
    je delete
    cmp al,'x'
    je restart
    cmp al,'p'
    je tasks
    cmp al,'v'
    je desktop
    cmp al,'g'
    je timer_demo
    cmp al,'b'
    je shortest
    cmp al,'z'
    je pause_task
    cmp al,'q'
    je halt
    jmp fail
help:
    mov si, offset banner
    jmp print
# Each RAM file occupies 64 bytes. File names are digits 0 to 7.
file:
    mov al,[line+1]
    sub al,'0'
    cmp al,7
    ja invalid
    xor ah,ah
    shl ax,6
    add ax,offset files
    mov di,ax
    ret
invalid:
    pop ax
    jmp fail
write:
    call file
    cmp byte ptr [line+2],' '
    jne fail
    push di
    xor ax,ax
    mov cx,64
    rep stosb
    pop di
    mov si,offset line+3
copy:
    lodsb
    stosb
    test al,al
    jnz copy
    jmp ok
show:
    call file
    mov si,di
    jmp print
# Fixed block bitmap, one bit per 64-byte allocation.
alloc:
    xor cx,cx
    mov bl,1
scan:
    test [bitmap],bl
    jz found
    shl bl,1
    inc cl
    cmp cl,8
    jb scan
    jmp fail
found:
    or [bitmap],bl
    mov al,cl
    add al,'0'
    call emit
    jmp done
free:
    mov cl,[line+1]
    sub cl,'0'
    cmp cl,7
    ja fail
    mov bl,1
    shl bl,cl
    test [bitmap],bl
    jz fail
    not bl
    and [bitmap],bl
    jmp ok
# Each TCB stores SP. The stack contains PUSHA's frame and a return IP.
# BX = task index, CX = remaining steps, DL = task letter.
reset_tasks:
    mov word ptr [paused],0
    mov byte ptr [paused+2],0
    mov byte ptr [current],0
    xor bx,bx
seed:
    mov al,[initial+bx]
    mov [jobs+bx],al
    xor ah,ah
    mov di,bx
    shl di,1
    mov di,[tops+di]
    sub di,18
    mov [di+8],bx
    mov [di+12],ax
    mov ax,bx
    add al,'A'
    mov [di+10],ax
    mov word ptr [di+16],offset worker
    mov si,bx
    shl si,1
    mov [saved+si],di
    inc bx
    cmp bx,3
    jb seed
    ret
restart:
    call reset_tasks
    jmp ok
# z0..z2 toggle suspension without changing the saved context.
pause_task:
    xor bx,bx
    mov bl,[line+1]
    sub bl,'0'
    cmp bl,2
    ja fail
    xor byte ptr [paused+bx],1
    jmp ok
# One shortest-remaining-time quantum. Ties prefer the lower task id.
shortest:
    xor bx,bx
    mov di,3
    mov al,255
short_scan:
    cmp byte ptr [paused+bx],0
    jne short_next
    cmp byte ptr [jobs+bx],0
    je short_next
    cmp [jobs+bx],al
    jae short_next
    mov al,[jobs+bx]
    mov di,bx
short_next:
    inc bx
    cmp bx,3
    jb short_scan
    cmp di,3
    je no_work
    mov bx,di
    jmp dispatch
tick:
    mov cx,3
next:
    xor bx,bx
    mov bl,[current]
    inc byte ptr [current]
    cmp byte ptr [current],3
    jb check
    mov byte ptr [current],0
check:
    cmp byte ptr [paused+bx],0
    jne skip_task
    cmp byte ptr [jobs+bx],0
    jne dispatch
skip_task:
    loop next
no_work:
    mov si,offset idle
    jmp print
dispatch:
    mov si,bx
    shl si,1
    call switch_in
    mov al,[last]
    call emit
    jmp done
switch_in:
    cli
    pusha
    mov [shell_sp],sp
    mov sp,[saved+si]
    popa
    ret
worker:
    mov [last],dl
    dec cx
    mov [jobs+bx],cl
    call yield_task
    jmp worker
yield_task:
    pusha
    mov si,bx
    shl si,1
    mov [saved+si],sp
    mov sp,[shell_sp]
    popa
    sti
    ret
tasks:
    xor si,si
task_loop:
    mov ax,si
    add al,'A'
    call emit
    mov al,'='
    call emit
    cmp byte ptr [paused+si],0
    je active_count
    mov al,'-'
    jmp print_count
active_count:
    mov al,[jobs+si]
    add al,'0'
print_count:
    call emit
    inc si
    cmp si,3
    je done
    mov al,' '
    call emit
    jmp task_loop
memory:
    mov cx,8
    mov dl,1
bit_loop:
    mov al,'.'
    test [bitmap],dl
    jz bit_show
    mov al,'#'
bit_show:
    call emit
    shl dl,1
    loop bit_loop
    jmp done
keyboard:
    pushf
    inc word ptr cs:[irq_count]
    popf
    ljmp cs:[old09]
keys:
    mov dx,[irq_count]
    mov cx,4
hexloop:
    rol dx,4
    mov al,dl
    and al,15
    cmp al,10
    jb digit
    add al,7
digit:
    add al,'0'
    call emit
    loop hexloop
    jmp done
delete:
    call file
    mov cx,64
    xor ax,ax
    rep stosb
    jmp ok
# Each sector stores magic, generation, two additive sums, eight 63-byte slots.
# A save always targets the other sector. A failed read aborts before writing.
scan_disk:
    mov word ptr [generation],0
    mov word ptr [target],10
    mov cx,10
    call probe
    mov cx,11
    call probe
    ret
probe:
    mov ax,0x0201
    mov bx,offset scratch
    call disk
    jc read_error
    cmp word ptr [scratch],0x4e53
    jne ignore
    mov ax,[scratch+2]
    cmp ax,[generation]
    jb ignore
    je ignore
    push cx
    call checksum
    pop cx
    cmp ax,[scratch+4]
    jne ignore
    cmp dx,[scratch+6]
    jne ignore
    mov si,offset scratch+8
    mov di,8
check_slots:
    cmp byte ptr [si+60],0
    jne ignore
    add si,63
    dec di
    jne check_slots
    mov ax,[scratch+2]
    mov [generation],ax
    xor cx,1
    mov [target],cx
    mov si,offset scratch+8
    mov di,offset latest
    mov cx,504
    rep movsb
ignore:
    ret
read_error:
    pop ax
    pop ax
    jmp fail
checksum:
    mov ax,[scratch+2]
    xor dx,dx
    xor bx,bx
    mov si,offset scratch+8
    mov cx,504
sum_loop:
    mov bl,[si]
    add ax,bx
    add dx,ax
    inc si
    loop sum_loop
    ret
save:
    call scan_disk
    mov ax,[generation]
    cmp ax,65535
    je fail
    inc ax
    mov [scratch+2],ax
    mov word ptr [scratch],0x4e53
    mov si,offset files
    mov di,offset scratch+8
    mov dx,8
pack:
    mov cx,63
    rep movsb
    inc si
    dec dx
    jne pack
    call checksum
    mov [scratch+4],ax
    mov [scratch+6],dx
    mov cx,[target]
    mov ax,0x0301
    mov bx,offset scratch
    call disk
    jc fail
    jmp ok
load:
    call scan_disk
    cmp word ptr [generation],0
    je fail
    mov si,offset latest
    mov di,offset files
    mov dx,8
unpack:
    mov cx,63
    rep movsb
    mov byte ptr [di],0
    inc di
    dec dx
    jne unpack
    jmp ok
disk:
    mov dl,[drive]
    xor dh,dh
    push cx
    int 0x13
    pop cx
    ret
halt:
    cli
    hlt
    jmp halt
fail:
    mov si,offset bad
    jmp print
ok:
    mov si,offset good
print:
    call puts
done:
    call newline
    jmp prompt
newline:
    mov si,offset nl
puts:
    lodsb
    test al,al
    jz end
    call emit
    jmp puts
emit:
    out 0xe9,al
    mov ah,0x0e
    mov bx,15
    int 0x10
end:
    ret
# Temporary IRQ0 scheduler. Three infinite workers have no yield instruction.
# BIOS IRQ0 still processes the clock and acknowledges the PIC.
timer_demo:
    cli
    mov ax,[0x20]
    mov [old08],ax
    mov ax,[0x22]
    mov [old08+2],ax
    mov word ptr [0x20],offset clock_irq
    mov word ptr [0x22],0
    mov [return_sp],sp
    mov word ptr [rounds],0
    mov word ptr [running],0
    xor bx,bx
seed_irq:
    mov di,[irq_tops+bx]
    sub di,22
    mov [irq_sp+bx],di
    mov [di+8],bx
    mov word ptr [di+16],offset busy_task
    mov word ptr [di+18],0
    mov word ptr [di+20],0x0202
    mov word ptr [work+bx],0
    add bx,2
    cmp bx,6
    jb seed_irq
    mov sp,[irq_sp]
    popa
    iret
busy_task:
    inc word ptr [work+bx]
    jmp busy_task
clock_irq:
    pusha
    pushf
    lcall cs:[old08]
    cli
    mov si,[running]
    mov [irq_sp+si],sp
    inc word ptr [rounds]
    cmp word ptr [rounds],18
    jae restore_clock
    add si,2
    cmp si,6
    jb resume_irq
    xor si,si
resume_irq:
    mov [running],si
    mov sp,[irq_sp+si]
    popa
    iret
restore_clock:
    mov sp,[return_sp]
    mov ax,[old08]
    mov [0x20],ax
    mov ax,[old08+2]
    mov [0x22],ax
    sti
    mov si,offset timer_result
    jmp print
# Mode 13h launcher. Two rows of four tiles. Select a slot with 0..7.
desktop:
    mov ax,0x13
    int 0x10
    mov ax,0xa000
    mov es,ax
    xor di,di
    mov cx,64000
    mov al,1
    rep stosb
    xor bx,bx
tile:
    mov di,[tiles+bx]
    mov si,bx
    shl si,5
    mov al,8
    cmp byte ptr [files+si],0
    je tile_fill
    mov al,3
tile_fill:
    mov dx,48
tile_row:
    mov cx,60
    rep stosb
    add di,260
    dec dx
    jnz tile_row
    add bx,2
    cmp bx,16
    jb tile
    xor ax,ax
    mov es,ax
    mov si,offset hint
    call puts
    xor ah,ah
    int 0x16
    push ax
    mov ax,3
    int 0x10
    pop ax
    cmp al,'0'
    jb prompt
    cmp al,'7'
    ja prompt
    mov [line+1],al
    call file
    mov si,di
    call puts
    call newline
    mov si,offset edit_hint
    call puts
    mov byte ptr [line],'w'
    mov byte ptr [line+2],' '
    mov di,offset line+3
edit:
    xor ah,ah
    int 0x16
    cmp al,27
    je done
    cmp al,13
    je finish_edit
    cmp al,8
    jne printable
    cmp di,offset line+3
    je edit
    dec di
    mov si,offset erase
    call puts
    jmp edit
printable:
    cmp al,32
    jb edit
    cmp di,offset line+63
    jae edit
    stosb
    call emit
    jmp edit
finish_edit:
    mov byte ptr [di],0
    call newline
    jmp write
old09: .long 0
tiles: .word 12810,12890,12970,13050,35210,35290,35370,35450
hint: .asciz "FILES  0 1 2 3 / 4 5 6 7   ESC: shell"
edit_hint: .asciz "Replace text (Esc cancels): "
old08: .long 0
irq_tops: .word 0xa000,0xa400,0xa800
irq_sp: .space 6
running: .word 0
return_sp: .word 0
rounds: .word 0
work: .space 6
timer_result: .asciz "IRQ0: 18 slices / 3 workers"
irq_count: .word 0
shell_sp: .word 0
saved: .space 6
last: .byte 0
initial: .byte 3,1,2
tops: .word 0x9400,0x9800,0x9c00
banner: .asciz "NeuroOS / x86 real mode   [ h for commands ]\r\nw0 text  r0 read  d0 delete  s save  l load  |  a alloc  f0 free  m map\r\nv files g IRQ0 t RR b SRTF z0 pause/resume p tasks x reset k IRQ1 q halt\r\n"
cursor: .asciz "os> "
erase: .asciz "\b \b"
nl: .asciz "\r\n"
good: .asciz "OK"
bad: .asciz "ERR"
idle: .asciz "idle"
generation: .word 0
target: .word 10
paused: .space 3
bitmap: .byte 0
current: .byte 0
jobs: .byte 3,1,2
line: .space 64
files: .space 512
heap: .space 512
scratch: .space 512
latest: .space 504
.org 4608
