start:
    mov ax, 0
    mov ds, ax
    mov es, ax
    mov al, 32
    mov di, buf
    mov cx, 1920
    rep stosb
    mov si, sample
    mov di, buf
    call copy_lines
    mov byte ptr [kx], 0
    mov byte ptr [ky], 0
    mov byte ptr [mode], 0
    call render
main:
    mov ah, 1
    int 0x60
    cmp al, 0x1B
    je quit
    cmp al, 0x88
    je do_save
    cmp al, 0x84
    je set_md
    cmp al, 0x85
    je set_c
    cmp al, 0x86
    je set_py
    cmp al, 0x80
    je mv_up
    cmp al, 0x81
    je mv_down
    cmp al, 0x82
    je mv_left
    cmp al, 0x83
    je mv_right
    cmp al, 0x0D
    je do_enter
    cmp al, 0x08
    je do_back
    cmp al, 32
    jb main
    cmp al, 127
    jae main
    call ins_char
    jmp main
do_save:
    mov byte ptr [saved], 1
    mov si, save_name
    mov di, buf
    mov cx, 1920
    mov ah, 7
    int 0x60
    call render
    jmp main
set_md:
    mov byte ptr [mode], 0
    call render
    jmp main
set_c:
    mov byte ptr [mode], 1
    call render
    jmp main
set_py:
    mov byte ptr [mode], 2
    call render
    jmp main
mv_up:
    cmp byte ptr [ky], 0
    je main
    dec byte ptr [ky]
    call render
    jmp main
mv_down:
    cmp byte ptr [ky], 23
    jae main
    inc byte ptr [ky]
    call render
    jmp main
mv_left:
    cmp byte ptr [kx], 0
    je main
    dec byte ptr [kx]
    call render
    jmp main
mv_right:
    cmp byte ptr [kx], 79
    jae main
    inc byte ptr [kx]
    call render
    jmp main
do_enter:
    mov byte ptr [kx], 0
    cmp byte ptr [ky], 23
    jae main
    inc byte ptr [ky]
    call render
    jmp main
do_back:
    cmp byte ptr [kx], 0
    je main
    dec byte ptr [kx]
    mov al, byte ptr [ky]
    xor ah, ah
    mov dx, 80
    mul dx
    mov bl, byte ptr [kx]
    xor bh, bh
    add ax, bx
    mov di, buf
    add di, ax
    mov byte ptr [di], 32
    call render
    jmp main
quit:
    mov ah, 5
    int 0x60
    jmp quit

ins_char:
    mov byte ptr [tmpc], al
    mov al, byte ptr [ky]
    xor ah, ah
    mov dx, 80
    mul dx
    mov bl, byte ptr [kx]
    xor bh, bh
    add ax, bx
    mov bx, ax
    mov cx, 79
    mov al, byte ptr [kx]
    xor ah, ah
    sub cx, ax
    jz ic_put
    mov si, buf
    add si, bx
    add si, 78
    mov di, si
    inc di
    std
    rep movsb
    cld
ic_put:
    mov di, buf
    add di, bx
    mov al, byte ptr [tmpc]
    mov byte ptr [di], al
    cmp byte ptr [kx], 79
    jae ic_done
    inc byte ptr [kx]
ic_done:
    call render
    ret

copy_lines:
    push ax
    push si
    push di
copy_loop:
    lodsb
    test al, al
    jz copy_done
    stosb
    jmp copy_loop
copy_done:
    pop di
    pop si
    pop ax
    ret

render:
    push ax
    push bx
    push cx
    push si
    push di
    mov ax, 0xB800
    mov es, ax
    xor di, di
    mov si, buf
    mov byte ptr [r], 0
rd_row:
    push si
    push di
    call hl_line
    pop di
    mov ah, 0x07
    test al, al
    jz rd_attr
    mov ah, 0x70
rd_attr:
    mov cx, 80
rd_col:
    mov al, byte ptr [si]
    stosw
    inc si
    loop rd_col
    pop si
    add si, 80
    inc byte ptr [r]
    cmp byte ptr [r], 24
    jb rd_row
    call status
    pop di
    pop si
    pop cx
    pop bx
    pop ax
    ret

hl_line:
    mov al, byte ptr [si]
    cmp al, 35
    je hl_yes
    mov di, hl_tab
    mov cx, 9
hl_l:
    mov ax, word ptr [si]
    cmp ax, word ptr [di]
    jne hl_n
    mov al, byte ptr [si+2]
    cmp al, byte ptr [di+2]
    jne hl_n
    mov al, 1
    ret
hl_n:
    add di, 3
    dec cx
    jnz hl_l
    xor al, al
    ret
hl_yes:
    mov al, 1
    ret

status:
    push ax
    push bx
    push cx
    push si
    push di
    push es
    mov ax, 0xB800
    mov es, ax
    mov di, 3840
    mov si, st_text
    mov cx, 80
st_l:
    mov al, byte ptr [si]
    test al, al
    jz st_pad
    mov ah, 0x70
    stosw
    inc si
    dec cx
    jnz st_l
    jmp st_mode
st_pad:
    mov al, 32
    mov ah, 0x70
    rep stosw
st_mode:
    mov bl, byte ptr [mode]
    xor bh, bh
    mov si, mode_letters
    add si, bx
    mov al, byte ptr [si]
    mov ah, 0x70
    mov di, 3852
    stosw
    cmp byte ptr [saved], 0
    je st_nosave
    mov di, 3876
    mov si, saved_txt
    mov cx, 6
st_sv:
    mov al, byte ptr [si]
    mov ah, 0x70
    stosw
    inc si
    loop st_sv
st_nosave:
    pop es
    pop di
    pop si
    pop cx
    pop bx
    pop ax
    ret

sample: db {{SAMPLE}}
st_text: db {{ST_TEXT}}
mode_letters: db 77, 67, 80
saved_txt: db 83, 65, 86, 69, 68, 32
save_name: db 78, 79, 84, 69, 83, 32, 32, 32, 84, 88, 84
saved: db 0
hl_tab: db 73, 70, 32, 70, 79, 82, 87, 72, 73, 68, 69, 70, 73, 78, 84, 82, 69, 84, 80, 82, 73, 73, 77, 80, 67, 76, 65
kx: db 0
ky: db 0
mode: db 0
r: db 0
tmpc: db 0
buf: db {{BUF1920}}
