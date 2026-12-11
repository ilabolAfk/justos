start:
    mov ax, 0
    mov ds, ax
    mov es, ax
    mov ah, 2
    int 0x60
    mov si, title
    mov ah, 3
    int 0x60
    mov byte ptr [len], 3
    mov byte ptr [hx], 20
    mov byte ptr [hy], 10
    mov byte ptr [dirx], 1
    mov byte ptr [diry], 0
    mov si, body
    mov byte ptr [si], 18
    mov byte ptr [si+1], 10
    mov byte ptr [si+2], 19
    mov byte ptr [si+3], 10
    mov byte ptr [si+4], 20
    mov byte ptr [si+5], 10
    mov byte ptr [foodx], 30
    mov byte ptr [foody], 5
    call draw_score
    mov cl, 3
    mov si, body
draw_init:
    push cx
    push si
    mov al, byte ptr [si]
    add al, 20
    mov byte ptr [pcol], al
    mov al, byte ptr [si+1]
    add al, 2
    mov byte ptr [prow], al
    mov byte ptr [pch], 35
    call put_char
    pop si
    pop cx
    add si, 2
    dec cl
    jnz draw_init
    call draw_food
gloop:
    call delay
    call input
    call step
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

step:
    mov al, byte ptr [hx]
    add al, byte ptr [dirx]
    mov byte ptr [nx], al
    mov al, byte ptr [hy]
    add al, byte ptr [diry]
    mov byte ptr [ny], al
    cmp byte ptr [nx], 39
    ja over
    cmp byte ptr [ny], 19
    ja over
    mov cl, byte ptr [len]
    mov si, body
coll_loop:
    test cl, cl
    jz coll_ok
    mov al, byte ptr [si]
    cmp al, byte ptr [nx]
    jne coll_next
    mov al, byte ptr [si+1]
    cmp al, byte ptr [ny]
    je over
coll_next:
    add si, 2
    dec cl
    jmp coll_loop
coll_ok:
    mov al, byte ptr [nx]
    cmp al, byte ptr [foodx]
    jne no_food
    mov al, byte ptr [ny]
    cmp al, byte ptr [foody]
    jne no_food
    cmp byte ptr [len], 99
    jae no_food
    inc byte ptr [len]
    call new_food
    jmp shift
no_food:
    mov cl, byte ptr [len]
    dec cl
    mov si, body
    mov al, cl
    xor ah, ah
    shl ax, 1
    add si, ax
    mov al, byte ptr [si]
    add al, 20
    mov byte ptr [pcol], al
    mov al, byte ptr [si+1]
    add al, 2
    mov byte ptr [prow], al
    mov byte ptr [pch], 32
    call put_char
shift:
    mov cl, byte ptr [len]
    dec cl
    test cl, cl
    jz shift_done
    mov si, body
    mov al, cl
    xor ah, ah
    shl ax, 1
    add si, ax
    mov di, si
    sub di, 2
    std
    rep movsb
    cld
shift_done:
    mov si, body
    mov al, byte ptr [nx]
    mov byte ptr [si], al
    mov al, byte ptr [ny]
    mov byte ptr [si+1], al
    mov al, byte ptr [nx]
    mov byte ptr [hx], al
    mov al, byte ptr [ny]
    mov byte ptr [hy], al
    mov al, byte ptr [nx]
    add al, 20
    mov byte ptr [pcol], al
    mov al, byte ptr [ny]
    add al, 2
    mov byte ptr [prow], al
    mov byte ptr [pch], 79
    call put_char
    ret

input:
    mov ah, 6
    int 0x60
    test al, al
    jz in_done
    cmp al, 0x1B
    je over
    cmp al, 87
    je dir_up
    cmp al, 83
    je dir_down
    cmp al, 65
    je dir_left
    cmp al, 68
    je dir_right
in_done:
    ret
dir_up:
    cmp byte ptr [diry], 1
    je in_done
    mov byte ptr [dirx], 0
    mov byte ptr [diry], 255
    ret
dir_down:
    cmp byte ptr [diry], 255
    je in_done
    mov byte ptr [dirx], 0
    mov byte ptr [diry], 1
    ret
dir_left:
    cmp byte ptr [dirx], 1
    je in_done
    mov byte ptr [dirx], 255
    mov byte ptr [diry], 0
    ret
dir_right:
    cmp byte ptr [dirx], 255
    je in_done
    mov byte ptr [dirx], 1
    mov byte ptr [diry], 0
    ret

new_food:
    mov al, byte ptr [tick]
    inc al
    mov byte ptr [tick], al
    mov bl, 37
    xor ah, ah
    div bl
    mov byte ptr [foodx], ah
    mov al, byte ptr [tick]
    mov bl, 17
    xor ah, ah
    div bl
    mov byte ptr [foody], ah
    call draw_food
    ret

draw_food:
    mov al, byte ptr [foodx]
    add al, 20
    mov byte ptr [pcol], al
    mov al, byte ptr [foody]
    add al, 2
    mov byte ptr [prow], al
    mov byte ptr [pch], 42
    call put_char
    ret

draw_score:
    mov al, byte ptr [len]
    mov byte ptr [pcol], 72
    mov byte ptr [prow], 0
    mov byte ptr [pch], 48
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
    mov dx, 8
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

title: db {{SNAKE_TITLE}}
overmsg: db {{SNAKE_OVER}}
hx: db 0
hy: db 0
nx: db 0
ny: db 0
dirx: db 0
diry: db 0
len: db 0
tick: db 0
foodx: db 0
foody: db 0
prow: db 0
pcol: db 0
pch: db 0
body: db {{BODY200}}
