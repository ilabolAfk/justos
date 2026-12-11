start:
    mov ax, 0
    mov ds, ax
    mov es, ax
    mov ah, 2
    int 0x60
    mov si, title
    mov ah, 3
    int 0x60
    mov byte ptr [bx_pos], 40
    mov byte ptr [by_pos], 12
    mov byte ptr [dirx], 1
    mov byte ptr [diry], 1
    mov byte ptr [p1y], 9
    mov byte ptr [p2y], 9
    mov byte ptr [s1], 0
    mov byte ptr [s2], 0
    call draw_all
gloop:
    call delay
    call input
    call ai
    call move
    jmp gloop
over:
    mov ah, 2
    int 0x60
    mov si, overmsg
    mov ah, 3
    int 0x60
    mov ah, 1
    int 0x60
    mov ah, 5
    int 0x60

move:
    mov al, byte ptr [by_pos]
    add al, byte ptr [diry]
    mov byte ptr [by_pos], al
    cmp al, 1
    jae my_high
    mov byte ptr [by_pos], 1
    jmp flip_y
my_high:
    cmp al, 22
    jbe my_ok
    mov byte ptr [by_pos], 22
flip_y:
    mov al, byte ptr [diry]
    neg al
    mov byte ptr [diry], al
my_ok:
    mov al, byte ptr [bx_pos]
    add al, byte ptr [dirx]
    mov byte ptr [bx_pos], al
    cmp al, 3
    jne mx_right
    mov al, byte ptr [by_pos]
    sub al, byte ptr [p1y]
    cmp al, 4
    ja mx_miss1
    mov byte ptr [dirx], 1
    jmp mx_draw
mx_miss1:
    inc byte ptr [s2]
    call reset_ball
    jmp mx_draw
mx_right:
    cmp byte ptr [bx_pos], 76
    jne mx_draw
    mov al, byte ptr [by_pos]
    sub al, byte ptr [p2y]
    cmp al, 4
    ja mx_miss2
    mov byte ptr [dirx], 255
    jmp mx_draw
mx_miss2:
    inc byte ptr [s1]
    call reset_ball
mx_draw:
    call draw_all
    ret

reset_ball:
    mov byte ptr [bx_pos], 40
    mov byte ptr [by_pos], 12
    mov byte ptr [dirx], 1
    mov byte ptr [diry], 1
    ret

input:
    mov ah, 6
    int 0x60
    test al, al
    jz in_done
    cmp al, 0x1B
    je over
    cmp al, 87
    je in_up
    cmp al, 83
    je in_down
in_done:
    ret
in_up:
    cmp byte ptr [p2y], 1
    jbe in_done
    dec byte ptr [p2y]
    ret
in_down:
    mov al, byte ptr [p2y]
    add al, 5
    cmp al, 22
    jae in_done
    inc byte ptr [p2y]
    ret

ai:
    mov al, byte ptr [by_pos]
    sub al, byte ptr [p1y]
    cmp al, 2
    jb ai_up
    cmp al, 4
    ja ai_down
    ret
ai_up:
    cmp byte ptr [p1y], 1
    jbe ai_done
    dec byte ptr [p1y]
    ret
ai_down:
    mov al, byte ptr [p1y]
    add al, 5
    cmp al, 22
    jae ai_done
    inc byte ptr [p1y]
ai_done:
    ret

draw_all:
    mov byte ptr [pch], 32
    mov byte ptr [pcol], 2
    mov byte ptr [prow], 1
da_c1:
    call put_char
    inc byte ptr [prow]
    cmp byte ptr [prow], 22
    jbe da_c1
    mov byte ptr [pcol], 77
    mov byte ptr [prow], 1
da_c2:
    call put_char
    inc byte ptr [prow]
    cmp byte ptr [prow], 22
    jbe da_c2
    mov byte ptr [pcol], 40
    mov byte ptr [prow], 12
    mov byte ptr [pch], 79
    call put_char
    mov byte ptr [pch], 124
    mov byte ptr [pcol], 2
    mov al, byte ptr [p1y]
    mov byte ptr [prow], al
    mov cx, 5
da_p1:
    call put_char
    inc byte ptr [prow]
    loop da_p1
    mov byte ptr [pcol], 77
    mov al, byte ptr [p2y]
    mov byte ptr [prow], al
    mov cx, 5
da_p2:
    call put_char
    inc byte ptr [prow]
    loop da_p2
    mov byte ptr [pch], 79
    mov al, byte ptr [bx_pos]
    mov byte ptr [pcol], al
    mov al, byte ptr [by_pos]
    mov byte ptr [prow], al
    call put_char
    mov byte ptr [pcol], 35
    mov byte ptr [prow], 0
    mov al, byte ptr [s1]
    add al, 48
    mov byte ptr [pch], al
    call put_char
    mov byte ptr [pcol], 43
    mov al, byte ptr [s2]
    add al, 48
    mov byte ptr [pch], al
    call put_char
    ret

put_char:
    mov dh, byte ptr [prow]
    mov dl, byte ptr [pcol]
    mov ah, 4
    int 0x60
    mov al, byte ptr [pch]
    xor ah, ah
    int 0x60
    ret

delay:
    push cx
    push dx
    mov dx, 4
dl1:
    mov cx, 0xFFFF
dl2:
    dec cx
    jnz dl2
    dec dx
    jnz dl1
    pop dx
    pop cx
    ret

title: db {{PONG_TITLE}}
overmsg: db {{PONG_OVER}}
bx_pos: db 0
by_pos: db 0
dirx: db 0
diry: db 0
p1y: db 0
p2y: db 0
s1: db 0
s2: db 0
prow: db 0
pcol: db 0
pch: db 0
