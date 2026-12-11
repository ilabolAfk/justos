start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    mov word ptr [0x180], sys_int60
    mov word ptr [0x182], 0
    mov ax, 0x0003
    int 0x10
    call clear_text
    mov si, banner
    call puts
    mov si, hint
    call puts
main:
    mov si, prompt
    call puts
    call read_line
    call process
    jmp main

clear_text:
    push ax
    push cx
    push di
    push es
    mov ax, 0xB800
    mov es, ax
    xor di, di
    mov ax, 0x0720
    mov cx, 2000
    rep stosw
    mov byte ptr [cur_row], 0
    mov byte ptr [cur_col], 0
    pop es
    pop di
    pop cx
    pop ax
    ret

newline:
    push ax
    mov al, 13
    call putc
    mov al, 10
    call putc
    pop ax
    ret

scroll:
    push ax
    push cx
    push si
    push di
    push ds
    push es
    mov ax, 0xB800
    mov es, ax
    mov ds, ax
    mov si, 160
    xor di, di
    mov cx, 1920
    rep movsw
    mov ax, 0x0720
    mov cx, 80
    rep stosw
    pop es
    pop ds
    pop di
    pop si
    pop cx
    pop ax
    dec byte ptr [cur_row]
    ret

putc:
    push ax
    push bx
    push cx
    push dx
    push di
    push es
    cmp al, 10
    je putc_lf
    cmp al, 13
    je putc_cr
    cmp al, 8
    je putc_bs
    mov bl, al
    mov ax, 0xB800
    mov es, ax
    mov al, byte ptr [cur_row]
    mov ah, 80
    mul ah
    mov dl, byte ptr [cur_col]
    xor dh, dh
    add ax, dx
    shl ax, 1
    mov di, ax
    mov al, bl
    mov ah, 0x07
    stosw
    inc byte ptr [cur_col]
    cmp byte ptr [cur_col], 80
    jb putc_done
    mov byte ptr [cur_col], 0
    inc byte ptr [cur_row]
    jmp putc_check
putc_lf:
    mov byte ptr [cur_col], 0
    inc byte ptr [cur_row]
    jmp putc_check
putc_cr:
    mov byte ptr [cur_col], 0
    jmp putc_done
putc_bs:
    cmp byte ptr [cur_col], 0
    je putc_done
    dec byte ptr [cur_col]
    mov ax, 0xB800
    mov es, ax
    mov al, byte ptr [cur_row]
    mov ah, 80
    mul ah
    mov dl, byte ptr [cur_col]
    xor dh, dh
    add ax, dx
    shl ax, 1
    mov di, ax
    mov ax, 0x0720
    stosw
    jmp putc_done
putc_check:
    cmp byte ptr [cur_row], 25
    jb putc_done
    call scroll
putc_done:
    pop es
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret

puts:
    push ax
    push si
puts_loop:
    lodsb
    test al, al
    jz puts_done
    call putc
    jmp puts_loop
puts_done:
    pop si
    pop ax
    ret

getkey:
getkey_poll:
    in al, 0x64
    test al, 1
    jz getkey_poll
    test al, 0x20
    jz getkey_kbd
    in al, 0x60
    jmp getkey_poll
getkey_kbd:
    in al, 0x60
    test al, 0x80
    jnz getkey_poll
    cmp al, 0xE0
    je getkey_ext
    cmp al, 0x3B
    je getkey_f1
    cmp al, 0x3C
    je getkey_f2
    cmp al, 0x3D
    je getkey_f3
    cmp al, 0x3E
    je getkey_f4
    cmp al, 0x39
    ja getkey_zero
    xor ah, ah
    mov bx, scancodes
    add bx, ax
    mov al, byte ptr [bx]
    ret
getkey_f1:
    mov al, 0x84
    ret
getkey_f2:
    mov al, 0x85
    ret
getkey_f3:
    mov al, 0x86
    ret
getkey_f4:
    mov al, 0x88
    ret
getkey_ext:
    in al, 0x64
    test al, 1
    jz getkey_ext
    in al, 0x60
    cmp al, 0x48
    je getkey_up
    cmp al, 0x50
    je getkey_down
    cmp al, 0x4B
    je getkey_left
    cmp al, 0x4D
    je getkey_right
    cmp al, 0x53
    je getkey_del
    xor al, al
    ret
getkey_up:
    mov al, 0x80
    ret
getkey_down:
    mov al, 0x81
    ret
getkey_left:
    mov al, 0x82
    ret
getkey_right:
    mov al, 0x83
    ret
getkey_del:
    mov al, 0x87
    ret
getkey_zero:
    xor al, al
    ret

read_line:
    mov di, linebuf
    mov byte ptr [linelen], 0
read_loop:
    call getkey
    test al, al
    jz read_loop
    cmp al, 13
    je read_enter
    cmp al, 8
    je read_bs
    cmp al, 32
    jb read_loop
    cmp al, 127
    jae read_loop
    cmp byte ptr [linelen], 60
    jae read_loop
    cmp al, 97
    jb read_store
    cmp al, 122
    ja read_store
    sub al, 32
read_store:
    mov byte ptr [di], al
    inc di
    inc byte ptr [linelen]
    call putc
    jmp read_loop
read_bs:
    cmp byte ptr [linelen], 0
    je read_loop
    dec di
    dec byte ptr [linelen]
    mov al, 8
    call putc
    mov al, 32
    call putc
    mov al, 8
    call putc
    jmp read_loop
read_enter:
    mov byte ptr [di], 0
    call newline
    ret

is_cmd:
    push si
    push di
    push bx
is_cmd_loop:
    mov al, byte ptr [si]
    mov bl, byte ptr [di]
    test bl, bl
    jz is_cmd_end
    cmp al, bl
    jne is_cmd_no
    inc si
    inc di
    jmp is_cmd_loop
is_cmd_end:
    test al, al
    jz is_cmd_yes
    cmp al, 32
    je is_cmd_yes
is_cmd_no:
    xor al, al
    jmp is_cmd_ret
is_cmd_yes:
    mov al, 1
is_cmd_ret:
    pop bx
    pop di
    pop si
    ret

process:
    cmp byte ptr [linebuf], 0
    je process_ret
    mov si, linebuf
    mov di, c_help
    call is_cmd
    test al, al
    jz process_1
    call do_help
    ret
process_1:
    mov si, linebuf
    mov di, c_ver
    call is_cmd
    test al, al
    jz process_2
    mov si, s_ver
    call puts
    call newline
    ret
process_2:
    mov si, linebuf
    mov di, c_cls
    call is_cmd
    test al, al
    jz process_3
    call clear_text
    ret
process_3:
    mov si, linebuf
    mov di, c_mem
    call is_cmd
    test al, al
    jz process_4
    mov si, s_mem
    call puts
    call newline
    ret
process_4:
    mov si, linebuf
    mov di, c_echo
    call is_cmd
    test al, al
    jz process_5
    mov si, linebuf
    add si, 5
    call puts
    call newline
    ret
process_5:
    mov si, linebuf
    mov di, c_gui
    call is_cmd
    test al, al
    jz process_6
    call gui_main
    ret
process_6:
    mov si, linebuf
    mov di, c_reboot
    call is_cmd
    test al, al
    jz process_6b
    jmp 0xFFFF:0x0000
process_6b:
    mov si, linebuf
    mov di, c_apps
    call is_cmd
    test al, al
    jz process_6c
    call do_apps
    ret
process_6c:
    mov si, linebuf
    mov di, c_run
    call is_cmd
    test al, al
    jz process_6d
    call do_run
    ret
process_6d:
    mov si, linebuf
    mov di, c_time
    call is_cmd
    test al, al
    jz process_6e
    call do_time
    ret
process_6e:
    mov si, linebuf
    mov di, c_date
    call is_cmd
    test al, al
    jz process_6f
    call do_date
    ret
process_6f:
    mov si, linebuf
    mov di, c_beep
    call is_cmd
    test al, al
    jz process_6g
    call do_beep
    ret
process_6g:
    mov si, linebuf
    mov di, c_exec
    call is_cmd
    test al, al
    jz process_6h
    call do_exec
    ret
process_6h:
    mov si, linebuf
    mov di, c_dir
    call is_cmd
    test al, al
    jz process_6i
    call fs_mount
    call fs_list
    ret
process_6i:
    mov si, linebuf
    mov di, c_type
    call is_cmd
    test al, al
    jz process_6j
    call fs_mount
    mov si, linebuf
    add si, 5
    call parse_name
    call fs_cat
    ret
process_6j:
    mov si, linebuf
    mov di, c_del
    call is_cmd
    test al, al
    jz process_7
    call fs_mount
    mov si, linebuf
    add si, 4
    call parse_name
    call fs_delete
    ret
process_7:
    mov si, s_unknown
    call puts
    call newline
process_ret:
    ret

putnum:
    push ax
    push bx
    push cx
    push dx
    xor cx, cx
    mov bx, 10
putnum_loop:
    xor dx, dx
    div bx
    push dx
    inc cx
    test ax, ax
    jnz putnum_loop
putnum_out:
    pop dx
    mov al, dl
    add al, 48
    call putc
    loop putnum_out
    pop dx
    pop cx
    pop bx
    pop ax
    ret

sys_int60:
    push bx
    push si
    push di
    push es
    cmp ah, 0
    je sys_putc
    cmp ah, 1
    je sys_getkey
    cmp ah, 2
    je sys_clear
    cmp ah, 3
    je sys_puts
    cmp ah, 4
    je sys_cursor
    cmp ah, 6
    je sys_poll
    cmp ah, 5
    je sys_exit
    cmp ah, 7
    je sys_save
    cmp ah, 8
    je sys_load
    jmp sys_done
sys_putc:
    call putc
    jmp sys_done
sys_getkey:
    call getkey
    jmp sys_done
sys_clear:
    call clear_text
    jmp sys_done
sys_puts:
    call puts
    jmp sys_done
sys_cursor:
    mov byte ptr [cur_row], dh
    mov byte ptr [cur_col], dl
    jmp sys_done
sys_save:
    push di
    push cx
    mov di, fs_name
    mov cx, 11
    rep movsb
    pop cx
    pop di
    call fs_mount
    call fs_save
    jmp sys_done
sys_load:
    push di
    push cx
    mov di, fs_name
    mov cx, 11
    rep movsb
    pop cx
    pop di
    call fs_mount
    call fs_load
    jmp sys_done
sys_exit:
    mov sp, word ptr [app_sp]
    ret
sys_poll:
    in al, 0x64
    test al, 1
    jz sys_poll_none
    test al, 0x20
    jz sys_poll_kbd
    in al, 0x60
sys_poll_none:
    xor al, al
    jmp sys_done
sys_poll_kbd:
    in al, 0x60
    test al, 0x80
    jnz sys_poll_none
    cmp al, 0x39
    ja sys_poll_none
    xor ah, ah
    mov bx, scancodes
    add bx, ax
    mov al, byte ptr [bx]
sys_done:
    pop es
    pop di
    pop si
    pop bx
    iret

do_apps:
    mov si, apptab
    mov cl, byte ptr [si]
    inc si
    xor ch, ch
apps_loop:
    test cx, cx
    jz apps_done
    push cx
    push si
    call puts
    mov al, 32
    call putc
    mov al, 40
    call putc
    mov ax, word ptr [si+14]
    call putnum
    mov al, 41
    call putc
    call newline
    pop si
    pop cx
    add si, 16
    dec cx
    jmp apps_loop
apps_done:
    ret

find_app:
    mov bx, apptab
    inc bx
    mov cl, byte ptr [apptab]
    xor ch, ch
find_loop:
    test cx, cx
    jz find_fail
    push cx
    push si
    push bx
    mov di, bx
find_cmp:
    mov al, byte ptr [si]
    mov dl, byte ptr [di]
    test al, al
    jz find_end
    cmp al, dl
    jne find_next
    inc si
    inc di
    jmp find_cmp
find_end:
    test dl, dl
    jz find_ok
find_next:
    pop bx
    pop si
    pop cx
    add bx, 16
    dec cx
    jmp find_loop
find_ok:
    pop bx
    pop si
    pop cx
    mov di, bx
    ret
find_fail:
    xor di, di
    ret

load_app:
    mov ax, word ptr [di+12]
    mov word ptr [ld_lba], ax
    mov ax, word ptr [di+14]
    mov word ptr [ld_cnt], ax
    mov ax, 0
    mov es, ax
    mov bx, 0x2000
load_loop:
    mov ax, word ptr [ld_lba]
    xor dx, dx
    mov cx, 36
    div cx
    mov byte ptr [ld_cyl], al
    mov ax, dx
    xor dx, dx
    mov cx, 18
    div cx
    mov byte ptr [ld_head], al
    mov al, dl
    inc al
    mov byte ptr [ld_sec], al
    mov ah, 2
    mov al, 1
    mov ch, byte ptr [ld_cyl]
    mov cl, byte ptr [ld_sec]
    mov dh, byte ptr [ld_head]
    mov dl, 0
    int 0x13
    jc load_err
    add bx, 512
    inc word ptr [ld_lba]
    dec word ptr [ld_cnt]
    jnz load_loop
    ret
load_err:
    ret

do_run:
    mov word ptr [kern_sp], sp
    mov si, linebuf
    add si, 4
    call find_app
    test di, di
    jz run_none
    call load_app
    mov ax, word ptr [0x2000]
    cmp ax, 0x414A
    jne run_bad
    mov ax, word ptr [0x2002]
    cmp ax, 0x5050
    jne run_bad
    mov ax, word ptr [0x2006]
    add ax, 0x2000
    mov word ptr [app_entry], ax
    mov ax, 0x0003
    int 0x10
    call clear_text
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    mov bx, run_back
    push bx
    mov ax, sp
    mov word ptr [app_sp], ax
    jmp word ptr [app_entry]
run_back:
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    jmp start
run_none:
    mov si, s_noapp
    call puts
    call newline
    ret
run_bad:
    mov si, s_badapp
    call puts
    call newline
    ret

cmos_read:
    out 0x70, al
    in al, 0x71
    ret

bcd2bin:
    mov byte ptr [bcd_lo], al
    and byte ptr [bcd_lo], 15
    shr al, 4
    xor ah, ah
    mov bl, 10
    mul bl
    add al, byte ptr [bcd_lo]
    ret

put2:
    push ax
    push bx
    push dx
    mov bl, 10
    xor ah, ah
    div bl
    mov dl, ah
    add al, 48
    call putc
    mov al, dl
    add al, 48
    call putc
    pop dx
    pop bx
    pop ax
    ret

do_time:
    mov al, 4
    call cmos_read
    call bcd2bin
    call put2
    mov al, 58
    call putc
    mov al, 2
    call cmos_read
    call bcd2bin
    call put2
    mov al, 58
    call putc
    mov al, 0
    call cmos_read
    call bcd2bin
    call put2
    call newline
    ret

do_date:
    mov al, 7
    call cmos_read
    call bcd2bin
    call put2
    mov al, 46
    call putc
    mov al, 8
    call cmos_read
    call bcd2bin
    call put2
    mov al, 46
    call putc
    mov al, 9
    call cmos_read
    call bcd2bin
    call put2
    call newline
    ret

do_beep:
    mov al, 0xB6
    out 0x43, al
    mov ax, 1491
    out 0x42, al
    mov al, ah
    out 0x42, al
    in al, 0x61
    or al, 3
    out 0x61, al
    mov cx, 40
beep_wait:
    push cx
    mov cx, 0xFFFF
beep_inner:
    dec cx
    jnz beep_inner
    pop cx
    loop beep_wait
    in al, 0x61
    and al, 0xFC
    out 0x61, al
    ret

do_exec:
    mov si, script_data
    call script_run
    ret

starts_with:
    push si
    push di
sw_loop:
    mov al, byte ptr [di]
    test al, al
    jz sw_ok
    mov ah, byte ptr [si]
    cmp ah, al
    jne sw_no
    inc si
    inc di
    jmp sw_loop
sw_ok:
    mov al, 1
    jmp sw_ret
sw_no:
    xor al, al
sw_ret:
    pop di
    pop si
    ret

print_eol:
pue_loop:
    mov al, byte ptr [si]
    test al, al
    jz pue_done
    cmp al, 10
    je pue_done
    call putc
    inc si
    jmp pue_loop
pue_done:
    cmp byte ptr [si], 10
    jne pue_nl
    inc si
pue_nl:
    call newline
    ret

skip_line:
sk_loop:
    mov al, byte ptr [si]
    test al, al
    jz sk_done
    cmp al, 10
    je sk_nl
    inc si
    jmp sk_loop
sk_nl:
    inc si
sk_done:
    ret

script_wait:
    push cx
    push dx
    mov dx, 6
sw_w1:
    mov cx, 0xFFFF
sw_w2:
    dec cx
    jnz sw_w2
    dec dx
    jnz sw_w1
    pop dx
    pop cx
    ret

script_run:
    push si
sr_loop:
    mov al, byte ptr [si]
    test al, al
    jz sr_end
    cmp al, 10
    je sr_nl
    push si
    mov di, kw_print
    call starts_with
    pop si
    test al, al
    jz sr_beep
    add si, 6
    call print_eol
    jmp sr_loop
sr_beep:
    push si
    mov di, kw_beep
    call starts_with
    pop si
    test al, al
    jz sr_wait
    add si, 4
    call do_beep
    call skip_line
    jmp sr_loop
sr_wait:
    push si
    mov di, kw_wait
    call starts_with
    pop si
    test al, al
    jz sr_endkw
    add si, 4
    call script_wait
    call skip_line
    jmp sr_loop
sr_endkw:
    push si
    mov di, kw_end
    call starts_with
    pop si
    test al, al
    jnz sr_end
    call skip_line
    jmp sr_loop
sr_nl:
    inc si
    jmp sr_loop
sr_end:
    pop si
    ret

disk_read:
    push ax
    push bx
    push cx
    push dx
    mov word ptr [io_lba], ax
    mov bx, di
    xor ax, ax
    mov es, ax
    mov ax, word ptr [io_lba]
    xor dx, dx
    mov cx, 36
    div cx
    mov byte ptr [io_cyl], al
    mov ax, dx
    xor dx, dx
    mov cx, 18
    div cx
    mov byte ptr [io_head], al
    mov al, dl
    inc al
    mov byte ptr [io_sec], al
    mov ah, 2
    mov al, 1
    mov ch, byte ptr [io_cyl]
    mov cl, byte ptr [io_sec]
    mov dh, byte ptr [io_head]
    mov dl, 0
    int 0x13
    pop dx
    pop cx
    pop bx
    pop ax
    ret

disk_write:
    push ax
    push bx
    push cx
    push dx
    mov word ptr [io_lba], ax
    mov bx, di
    xor ax, ax
    mov es, ax
    mov ax, word ptr [io_lba]
    xor dx, dx
    mov cx, 36
    div cx
    mov byte ptr [io_cyl], al
    mov ax, dx
    xor dx, dx
    mov cx, 18
    div cx
    mov byte ptr [io_head], al
    mov al, dl
    inc al
    mov byte ptr [io_sec], al
    mov ah, 3
    mov al, 1
    mov ch, byte ptr [io_cyl]
    mov cl, byte ptr [io_sec]
    mov dh, byte ptr [io_head]
    mov dl, 0
    int 0x13
    pop dx
    pop cx
    pop bx
    pop ax
    ret

fs_mount:
    mov ax, 80
    mov di, fs_buf
    call disk_read
    cmp word ptr [fs_buf], 0x464A
    jne fs_format
    cmp word ptr [fs_buf+2], 0x3153
    jne fs_format
    ret
fs_format:
    mov di, fs_buf
    mov cx, 256
    xor ax, ax
    rep stosw
    mov byte ptr [fs_buf], 0x4A
    mov byte ptr [fs_buf+1], 0x46
    mov byte ptr [fs_buf+2], 0x53
    mov byte ptr [fs_buf+3], 0x31
    mov word ptr [fs_buf+4], 81
    mov word ptr [fs_buf+6], 0
    mov ax, 80
    mov di, fs_buf
    call disk_write
    ret

fs_entry:
    mov ax, word ptr [fs_idx]
    mov bx, 16
    mul bx
    add ax, 8
    add ax, fs_buf
    ret

fs_list:
    mov word ptr [fs_idx], 0
fsl_loop:
    mov ax, word ptr [fs_idx]
    cmp ax, word ptr [fs_buf+6]
    jae fsl_done
    call fs_entry
    mov si, ax
    cmp byte ptr [si], 0
    je fsl_next
    push si
    mov cx, 8
fsl_name:
    lodsb
    test al, al
    jz fsl_pad
    call putc
    loop fsl_name
    jmp fsl_ext
fsl_pad:
    mov al, 32
    call putc
    loop fsl_pad
fsl_ext:
    mov al, 46
    call putc
    mov cx, 3
fsl_ext2:
    lodsb
    test al, al
    jz fsl_ext3
    call putc
    loop fsl_ext2
    jmp fsl_size
fsl_ext3:
    mov al, 32
    call putc
    loop fsl_ext3
fsl_size:
    mov al, 32
    call putc
    pop si
    push si
    mov ax, word ptr [si+14]
    call putnum
    mov al, 75
    call putc
    pop si
    call newline
fsl_next:
    inc word ptr [fs_idx]
    jmp fsl_loop
fsl_done:
    ret

parse_name:
    push si
    push di
    mov di, fs_name
    mov cx, 11
    mov al, 32
    rep stosb
    mov di, fs_name
    mov cx, 8
pn_l1:
    mov al, byte ptr [si]
    test al, al
    jz pn_done
    cmp al, 46
    je pn_ext
    mov byte ptr [di], al
    inc si
    inc di
    loop pn_l1
pn_skip:
    cmp byte ptr [si], 46
    jne pn_done
pn_ext:
    inc si
    mov di, fs_name+8
    mov cx, 3
pn_l2:
    mov al, byte ptr [si]
    test al, al
    jz pn_done
    mov byte ptr [di], al
    inc si
    inc di
    loop pn_l2
pn_done:
    pop di
    pop si
    ret

fs_find:
    mov word ptr [fs_idx], 0
ff_loop:
    mov ax, word ptr [fs_idx]
    cmp ax, word ptr [fs_buf+6]
    jae ff_fail
    call fs_entry
    mov di, ax
    mov si, fs_name
    mov cx, 11
    push di
    repe cmpsb
    pop di
    je ff_ok
    inc word ptr [fs_idx]
    jmp ff_loop
ff_fail:
    xor di, di
    ret
ff_ok:
    ret

fs_cat:
    call fs_find
    test di, di
    jz fc_none
    mov ax, word ptr [di+12]
    mov word ptr [fs_lba], ax
    mov ax, word ptr [di+14]
    mov word ptr [fs_left], ax
fc_loop:
    cmp word ptr [fs_left], 0
    jz fc_done
    mov ax, word ptr [fs_lba]
    mov di, io_buf
    call disk_read
    mov si, io_buf
    mov cx, 512
fc_chars:
    lodsb
    test al, al
    jz fc_done
    call putc
    loop fc_chars
    inc word ptr [fs_lba]
    dec word ptr [fs_left]
    jmp fc_loop
fc_done:
    call newline
    ret
fc_none:
    mov si, s_nofile
    call puts
    call newline
    ret

fs_delete:
    call fs_find
    test di, di
    jz fc_none
    mov byte ptr [di], 0
    mov ax, 80
    mov di, fs_buf
    call disk_write
    ret

fs_save:
    mov word ptr [fs_data], di
    mov word ptr [fs_len], cx
    mov ax, word ptr [fs_buf+6]
    mov bx, 16
    mul bx
    add ax, 8
    add ax, fs_buf
    mov di, ax
    mov si, fs_name
    mov cx, 11
fsv_copy:
    mov al, byte ptr [si]
    mov byte ptr [di], al
    inc si
    inc di
    loop fsv_copy
    mov byte ptr [di], 0
    inc di
    mov ax, word ptr [fs_buf+4]
    mov word ptr [di], ax
    mov ax, word ptr [fs_len]
    add ax, 511
    mov cl, 9
    shr ax, cl
    mov word ptr [fs_newsecs], ax
    mov word ptr [di+2], ax
    add ax, word ptr [fs_buf+4]
    mov word ptr [fs_buf+4], ax
    inc word ptr [fs_buf+6]
    mov ax, 80
    mov di, fs_buf
    call disk_write
    mov ax, word ptr [fs_buf+4]
    sub ax, word ptr [fs_newsecs]
    mov word ptr [fs_lba], ax
    mov word ptr [fs_left], 0
    mov di, word ptr [fs_data]
fsv_loop:
    mov ax, word ptr [fs_left]
    cmp ax, word ptr [fs_newsecs]
    jae fsv_done
    mov ax, word ptr [fs_lba]
    call disk_write
    add di, 512
    inc word ptr [fs_lba]
    inc word ptr [fs_left]
    jmp fsv_loop
fsv_done:
    ret

fs_load:
    call fs_find
    test di, di
    jz fl_none
    mov ax, word ptr [di+12]
    mov word ptr [fs_lba], ax
    mov ax, word ptr [di+14]
    mov word ptr [fs_left], ax
    mov word ptr [fs_newsecs], ax
fl_loop:
    cmp word ptr [fs_left], 0
    jz fl_done
    mov ax, word ptr [fs_lba]
    call disk_read
    add di, 512
    inc word ptr [fs_lba]
    dec word ptr [fs_left]
    jmp fl_loop
fl_done:
    mov ax, word ptr [fs_newsecs]
    mov cl, 9
    shl ax, cl
    mov cx, ax
    ret
fl_none:
    xor cx, cx
    ret

do_help:
    mov si, s_help
gui_main:
    mov ax, 0x0011
    int 0x10
    mov dx, 0x3C4
    mov al, 2
    out dx, al
    inc dx
    mov al, 1
    out dx, al
    call mouse_init
    call gui_draw
    mov word ptr [cx_pos], 320
    mov word ptr [cy_pos], 240
    mov byte ptr [gui_exit], 0
    mov byte ptr [mstate], 0
    mov byte ptr [mprev], 0
    call cursor_xor
gui_loop:
    call input_poll
    cmp byte ptr [gui_exit], 0
    jne gui_leave
    jmp gui_loop
gui_leave:
    call cursor_xor
    mov ax, 0x0003
    int 0x10
    call clear_text
    mov si, banner
    call puts
    mov si, hint
    call puts
    cmp byte ptr [gui_exit], 2
    jne gui_ret
    mov byte ptr [gui_exit], 0
    call run_app_index
gui_ret:
    ret

run_app_index:
    mov word ptr [kern_sp], sp
    mov al, byte ptr [launch_idx]
    xor ah, ah
    mov bx, ax
    shl bx, 4
    add bx, apptab
    inc bx
    mov di, bx
    call load_app
    mov ax, word ptr [0x2000]
    cmp ax, 0x414A
    jne gui_bad
    mov ax, word ptr [0x2002]
    cmp ax, 0x5050
    jne gui_bad
    mov ax, word ptr [0x2006]
    add ax, 0x2000
    mov word ptr [app_entry], ax
    mov ax, 0x0003
    int 0x10
    call clear_text
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    mov bx, run_back
    push bx
    mov ax, sp
    mov word ptr [app_sp], ax
    jmp word ptr [app_entry]
gui_bad:
    ret

ps2_wait:
    in al, 0x64
    test al, 2
    jnz ps2_wait
    ret

mouse_init:
    push ax
    push bx
    push cx
    mov al, 0xA8
    out 0x64, al
    call ps2_wait
    mov al, 0x20
    out 0x64, al
    call ps2_wait
    in al, 0x60
    mov bl, al
    and bl, 0xCF
    mov al, 0x60
    out 0x64, al
    call ps2_wait
    mov al, bl
    out 0x60, al
    call ps2_wait
    mov al, 0xD4
    out 0x64, al
    call ps2_wait
    mov al, 0xF4
    out 0x60, al
    call ps2_wait
    in al, 0x60
    mov cx, 64
mouse_flush:
    in al, 0x64
    test al, 1
    jz mouse_init_done
    in al, 0x60
    dec cx
    jnz mouse_flush
mouse_init_done:
    pop cx
    pop bx
    pop ax
    ret

input_poll:
    in al, 0x64
    test al, 1
    jz input_done
    test al, 0x20
    jz input_kbd
    in al, 0x60
    call mouse_byte
    jmp input_done
input_kbd:
    in al, 0x60
    test al, 0x80
    jnz input_done
    cmp al, 1
    jne input_done
    mov byte ptr [gui_exit], 1
input_done:
    ret

mouse_byte:
    mov bl, byte ptr [mstate]
    test bl, bl
    jnz mouse_next
    test al, 0x08
    jz mouse_ret
    mov byte ptr [mbuf], al
    mov byte ptr [mstate], 1
    ret
mouse_next:
    cmp bl, 1
    jne mouse_third
    mov byte ptr [mbuf+1], al
    mov byte ptr [mstate], 2
    ret
mouse_third:
    mov byte ptr [mbuf+2], al
    mov byte ptr [mstate], 0
    call mouse_packet
mouse_ret:
    ret

mouse_packet:
    call cursor_xor
    mov al, byte ptr [mbuf]
    mov byte ptr [mflags], al
    xor ah, ah
    mov al, byte ptr [mbuf+1]
    test byte ptr [mflags], 0x10
    jz mouse_dx
    mov ah, 0xFF
mouse_dx:
    add word ptr [cx_pos], ax
    xor ah, ah
    mov al, byte ptr [mbuf+2]
    test byte ptr [mflags], 0x20
    jz mouse_dy
    mov ah, 0xFF
mouse_dy:
    sub word ptr [cy_pos], ax
    cmp word ptr [cx_pos], 0
    jge mouse_c1
    mov word ptr [cx_pos], 0
mouse_c1:
    cmp word ptr [cx_pos], 623
    jle mouse_c2
    mov word ptr [cx_pos], 623
mouse_c2:
    cmp word ptr [cy_pos], 0
    jge mouse_c3
    mov word ptr [cy_pos], 0
mouse_c3:
    cmp word ptr [cy_pos], 463
    jle mouse_c4
    mov word ptr [cy_pos], 463
mouse_c4:
    cmp byte ptr [dragging], 0
    je mouse_nodrag
    call outline
    mov ax, word ptr [cx_pos]
    sub ax, word ptr [dragx]
    add ax, word ptr [wdx0]
    mov word ptr [wdx], ax
    mov ax, word ptr [cy_pos]
    sub ax, word ptr [dragy]
    add ax, word ptr [wdy0]
    mov word ptr [wdy], ax
    call outline
mouse_nodrag:
    call cursor_xor
    mov al, byte ptr [mflags]
    and al, 1
    mov bl, byte ptr [mprev]
    and bl, 1
    mov byte ptr [mprev], al
    test al, al
    jnz mouse_held
    cmp byte ptr [dragging], 0
    je mouse_held
    mov byte ptr [dragging], 0
    call outline
    call gui_draw
    call cursor_xor
    ret
mouse_held:
    cmp al, bl
    je mouse_no_mark
    push ax
    push bx
    call click_mark
    pop bx
    pop ax
mouse_no_mark:
    test al, al
    jz mouse_done
    test bl, bl
    jnz mouse_done
    call click_dispatch
mouse_done:
    ret

click_mark:
    push ax
    mov word ptr [gx], 600
    mov word ptr [gy], 4
    mov word ptr [gw], 8
    mov word ptr [gh], 8
    test al, al
    jz click_mark_white
    mov byte ptr [gc], 0
    jmp click_mark_draw
click_mark_white:
    mov byte ptr [gc], 1
click_mark_draw:
    call fill_rect
    pop ax
    ret

outline:
    mov byte ptr [wm], 0
    mov cx, 400
    mov ax, word ptr [wdx]
    add ax, 40
    mov word ptr [px], ax
    mov ax, word ptr [wdy]
    add ax, 60
    mov word ptr [py], ax
outline_top:
    push cx
    call plot_xor
    inc word ptr [px]
    pop cx
    loop outline_top
    mov cx, 400
    mov ax, word ptr [wdx]
    add ax, 40
    mov word ptr [px], ax
    mov ax, word ptr [wdy]
    add ax, 299
    mov word ptr [py], ax
outline_bot:
    push cx
    call plot_xor
    inc word ptr [px]
    pop cx
    loop outline_bot
    mov cx, 240
    mov ax, word ptr [wdy]
    add ax, 60
    mov word ptr [py], ax
    mov ax, word ptr [wdx]
    add ax, 40
    mov word ptr [px], ax
outline_left:
    push cx
    call plot_xor
    inc word ptr [py]
    pop cx
    loop outline_left
    mov cx, 240
    mov ax, word ptr [wdy]
    add ax, 60
    mov word ptr [py], ax
    mov ax, word ptr [wdx]
    add ax, 439
    mov word ptr [px], ax
outline_right:
    push cx
    call plot_xor
    inc word ptr [py]
    pop cx
    loop outline_right
    ret

click_dispatch:
    mov ax, word ptr [cy_pos]
    cmp ax, 460
    jb click_dispatch2
    mov ax, word ptr [cx_pos]
    cmp ax, 26
    jb click_tb_edit
    cmp ax, 110
    jb click_tb_edit
    cmp ax, 210
    jb click_tb_snake
    cmp ax, 300
    jb click_tb_pong
    ret
click_tb_edit:
    mov byte ptr [launch_idx], 0
    jmp click_tb_go
click_tb_snake:
    mov byte ptr [launch_idx], 1
    jmp click_tb_go
click_tb_pong:
    mov byte ptr [launch_idx], 2
click_tb_go:
    mov byte ptr [gui_exit], 2
    ret
click_dispatch2:
    cmp byte ptr [dialog_open], 0
    jne click_dialog
    cmp byte ptr [menu_open], 0
    jne click_dropdown
    mov ax, word ptr [cy_pos]
    cmp ax, 20
    jb click_menubar
    mov ax, word ptr [cx_pos]
    sub ax, word ptr [wdx]
    mov word ptr [rx], ax
    mov bx, word ptr [cy_pos]
    sub bx, word ptr [wdy]
    mov word ptr [ry], bx
    cmp byte ptr [fullscr], 0
    jne click_inner
    cmp bx, 60
    jb click_ret
    cmp bx, 80
    ja click_inner
    cmp ax, 40
    jb click_ret
    cmp ax, 439
    ja click_ret
    cmp ax, 46
    jb click_zoom
    cmp ax, 57
    ja click_zoom
    mov byte ptr [gui_exit], 1
    ret
click_zoom:
    cmp ax, 420
    jb click_drag
    cmp ax, 438
    ja click_drag
    mov byte ptr [fullscr], 1
    mov word ptr [wdx], 0
    mov word ptr [wdy], 0
    call gui_draw
    call cursor_xor
    ret
click_drag:
    mov byte ptr [dragging], 1
    mov ax, word ptr [cx_pos]
    mov word ptr [dragx], ax
    mov ax, word ptr [cy_pos]
    mov word ptr [dragy], ax
    mov ax, word ptr [wdx]
    mov word ptr [wdx0], ax
    mov ax, word ptr [wdy]
    mov word ptr [wdy0], ax
    ret
click_inner:
    cmp byte ptr [fullscr], 0
    jne click_full
    mov ax, word ptr [cx_pos]
    cmp ax, 500
    jb click_win_icon
    cmp ax, 610
    ja click_win_icon
    mov bx, word ptr [cy_pos]
    cmp bx, 105
    jb click_win_icon
    cmp bx, 150
    jbe dk_edit
    cmp bx, 175
    jb click_win_icon
    cmp bx, 220
    jbe dk_snake
    cmp bx, 245
    jb click_win_icon
    cmp bx, 290
    jbe dk_pong
    jmp click_win_icon
dk_edit:
    mov byte ptr [launch_idx], 0
    jmp dk_go
dk_snake:
    mov byte ptr [launch_idx], 1
    jmp dk_go
dk_pong:
    mov byte ptr [launch_idx], 2
dk_go:
    mov byte ptr [gui_exit], 2
    ret
click_win_icon:
    call click_icon
    ret
click_full:
    mov ax, word ptr [cx_pos]
    cmp ax, 600
    jb cf_rows
    cmp ax, 613
    ja cf_rows
    mov bx, word ptr [cy_pos]
    cmp bx, 28
    jb cf_rows
    cmp bx, 41
    ja cf_rows
    mov byte ptr [fullscr], 0
    call gui_draw
    call cursor_xor
    ret
cf_rows:
    mov bx, word ptr [cy_pos]
    mov ax, word ptr [cx_pos]
    cmp ax, 50
    jb click_ret
    cmp ax, 300
    ja click_ret
    cmp bx, 95
    jb click_ret
    cmp bx, 125
    jbe cf_edit
    cmp bx, 165
    jb click_ret
    cmp bx, 195
    jbe cf_snake
    cmp bx, 235
    jb click_ret
    cmp bx, 265
    jbe cf_pong
    ret
cf_edit:
    mov byte ptr [launch_idx], 0
    jmp cf_launch
cf_snake:
    mov byte ptr [launch_idx], 1
    jmp cf_launch
cf_pong:
    mov byte ptr [launch_idx], 2
cf_launch:
    mov byte ptr [gui_exit], 2
    ret
click_ret:
    ret

click_menubar:
    mov ax, word ptr [cx_pos]
    cmp ax, 100
    jb click_ret
    cmp ax, 132
    jb mb_file
    cmp ax, 156
    jb click_ret
    cmp ax, 188
    jb mb_edit
    cmp ax, 212
    jb click_ret
    cmp ax, 244
    jb mb_view
    cmp ax, 268
    jb click_ret
    cmp ax, 324
    jb mb_special
    ret
mb_file:
    mov word ptr [menu_x], 100
    jmp open_menu
mb_edit:
    mov word ptr [menu_x], 156
    jmp open_menu
mb_view:
    mov word ptr [menu_x], 212
    jmp open_menu
mb_special:
    mov word ptr [menu_x], 268
open_menu:
    mov byte ptr [menu_open], 1
    call draw_dropdown
    ret

click_dropdown:
    mov ax, word ptr [cx_pos]
    mov bx, word ptr [menu_x]
    cmp ax, bx
    jb dd_close
    add bx, 104
    cmp ax, bx
    ja dd_close
    mov ax, word ptr [cy_pos]
    cmp ax, 20
    jb dd_close
    cmp ax, 76
    ja dd_close
    sub ax, 22
    shr ax, 4
    cmp ax, 0
    je dd_about
    mov byte ptr [gui_exit], 1
    ret
dd_close:
    mov byte ptr [menu_open], 0
    call gui_draw
    call cursor_xor
    ret
dd_about:
    mov byte ptr [menu_open], 0
    mov byte ptr [dialog_open], 1
    call gui_draw
    call cursor_xor
    call draw_dialog
    ret

click_dialog:
    mov byte ptr [dialog_open], 0
    call gui_draw
    call cursor_xor
    ret

click_icon:
    mov bx, word ptr [ry]
    cmp bx, 111
    jb click_ret
    cmp bx, 172
    ja click_ret
    mov ax, word ptr [rx]
    cmp ax, 52
    jb ci_two
    cmp ax, 110
    ja ci_two
    mov byte ptr [inv_x], 0
    jmp icon_edit
ci_two:
    cmp ax, 170
    jb ci_three
    cmp ax, 228
    ja ci_three
    jmp icon_snake
ci_three:
    cmp ax, 288
    jb click_ret
    cmp ax, 346
    ja click_ret
    jmp icon_pong
icon_edit:
    cmp byte ptr [sel_icon], 1
    je launch_edit
    mov byte ptr [sel_icon], 1
    mov word ptr [inv_x], 52
    mov word ptr [inv_y], 111
    mov word ptr [inv_w], 58
    mov word ptr [inv_h], 62
    call invert_area
    ret
icon_snake:
    cmp byte ptr [sel_icon], 2
    je launch_snake
    mov byte ptr [sel_icon], 2
    mov word ptr [inv_x], 170
    mov word ptr [inv_y], 111
    mov word ptr [inv_w], 58
    mov word ptr [inv_h], 62
    call invert_area
    ret
icon_pong:
    cmp byte ptr [sel_icon], 3
    je launch_pong
    mov byte ptr [sel_icon], 3
    mov word ptr [inv_x], 288
    mov word ptr [inv_y], 111
    mov word ptr [inv_w], 58
    mov word ptr [inv_h], 62
    call invert_area
    ret
launch_edit:
    mov byte ptr [launch_idx], 0
    mov byte ptr [gui_exit], 2
    ret
launch_snake:
    mov byte ptr [launch_idx], 1
    mov byte ptr [gui_exit], 2
    ret
launch_pong:
    mov byte ptr [launch_idx], 2
    mov byte ptr [gui_exit], 2
    ret

invert_area:
    mov ax, word ptr [inv_y]
    mov dx, word ptr [inv_h]
ia_row2:
    cmp dx, 0
    je ia_done2
    mov bx, word ptr [inv_x]
    mov cx, word ptr [inv_w]
ia_col2:
    cmp cx, 0
    je ia_next2
    mov ax, bx
    add ax, word ptr [wdx]
    mov word ptr [px], ax
    mov ax, word ptr [inv_y]
    add ax, word ptr [wdy]
    mov word ptr [py], ax
    push bx
    push cx
    push dx
    call plot_xor
    pop dx
    pop cx
    pop bx
    inc bx
    dec cx
    jmp ia_col2
ia_next2:
    inc word ptr [inv_y]
    dec dx
    jmp ia_row2
ia_done2:
    ret

draw_dropdown:
    mov ax, word ptr [menu_x]
    mov word ptr [gx], ax
    mov word ptr [gy], 20
    mov word ptr [gw], 104
    mov word ptr [gh], 56
    mov byte ptr [gc], 1
    call fill_rect
    mov ax, word ptr [menu_x]
    mov word ptr [gx], ax
    mov word ptr [gy], 20
    mov word ptr [gw], 104
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov ax, word ptr [menu_x]
    mov word ptr [gx], ax
    mov word ptr [gy], 75
    mov word ptr [gw], 104
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov ax, word ptr [menu_x]
    mov word ptr [gx], ax
    mov word ptr [gy], 20
    mov word ptr [gw], 1
    mov word ptr [gh], 56
    mov byte ptr [gc], 0
    call fill_rect
    mov ax, word ptr [menu_x]
    add ax, 103
    mov word ptr [gx], ax
    mov word ptr [gy], 20
    mov word ptr [gw], 1
    mov word ptr [gh], 56
    mov byte ptr [gc], 0
    call fill_rect
    mov ax, word ptr [menu_x]
    add ax, 8
    mov word ptr [gx], ax
    mov word ptr [gy], 26
    mov byte ptr [gc], 0
    mov si, m_about
    call draw_text
    mov ax, word ptr [menu_x]
    add ax, 8
    mov word ptr [gx], ax
    mov word ptr [gy], 42
    mov byte ptr [gc], 0
    mov si, m_close
    call draw_text
    mov ax, word ptr [menu_x]
    add ax, 8
    mov word ptr [gx], ax
    mov word ptr [gy], 58
    mov byte ptr [gc], 0
    mov si, m_quit
    call draw_text
    ret

draw_dialog:
    mov word ptr [gx], 170
    mov word ptr [gy], 170
    mov word ptr [gw], 300
    mov word ptr [gh], 110
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 170
    mov word ptr [gy], 170
    mov word ptr [gw], 300
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 170
    mov word ptr [gy], 279
    mov word ptr [gw], 300
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 170
    mov word ptr [gy], 170
    mov word ptr [gw], 1
    mov word ptr [gh], 110
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 469
    mov word ptr [gy], 170
    mov word ptr [gw], 1
    mov word ptr [gh], 110
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 190
    mov word ptr [gy], 190
    mov byte ptr [gc], 0
    mov si, m_dlg1
    call draw_text
    mov word ptr [gx], 190
    mov word ptr [gy], 210
    mov byte ptr [gc], 0
    mov si, m_dlg2
    call draw_text
    mov word ptr [gx], 190
    mov word ptr [gy], 250
    mov byte ptr [gc], 0
    mov si, m_dlg3
    call draw_text
    ret

plot:
    push ax
    push bx
    push cx
    push dx
    push di
    push es
    mov ax, word ptr [px]
    mov dx, word ptr [py]
    cmp byte ptr [wm], 0
    je plot_noff
    add ax, word ptr [wdx]
    add dx, word ptr [wdy]
plot_noff:
    mov word ptr [sx], ax
    mov word ptr [sy], dx
    mov ax, dx
    mov bx, 80
    mul bx
    mov di, ax
    mov ax, word ptr [sx]
    mov cl, 3
    shr ax, cl
    add di, ax
    mov ax, word ptr [sx]
    and ax, 7
    mov cl, 7
    sub cl, al
    mov al, 1
    shl al, cl
    mov bl, byte ptr [gc]
    test bl, bl
    jz plot_black
    mov dx, 0xA000
    mov es, dx
    or byte ptr es:[di], al
    jmp plot_done
plot_black:
    mov bl, al
    mov ax, 0xA000
    mov es, ax
    not bl
    and byte ptr es:[di], bl
plot_done:
    pop es
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret

plot_xor:
    push ax
    push bx
    push cx
    push dx
    push di
    push es
    mov ax, word ptr [px]
    mov dx, word ptr [py]
    cmp byte ptr [wm], 0
    je plotx_noff
    add ax, word ptr [wdx]
    add dx, word ptr [wdy]
plotx_noff:
    mov word ptr [sx], ax
    mov word ptr [sy], dx
    mov ax, dx
    mov bx, 80
    mul bx
    mov di, ax
    mov ax, word ptr [sx]
    mov cl, 3
    shr ax, cl
    add di, ax
    mov ax, word ptr [sx]
    and ax, 7
    mov cl, 7
    sub cl, al
    mov al, 1
    shl al, cl
    mov dx, 0xA000
    mov es, dx
    xor byte ptr es:[di], al
    pop es
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret

fill_rect:
    push ax
    push cx
    push dx
    push si
    mov si, word ptr [gy]
    mov dx, word ptr [gh]
fill_row:
    cmp dx, 0
    je fill_done
    mov word ptr [py], si
    mov ax, word ptr [gx]
    mov cx, word ptr [gw]
fill_col:
    cmp cx, 0
    je fill_next
    mov word ptr [px], ax
    push ax
    push cx
    call plot
    pop cx
    pop ax
    inc ax
    dec cx
    jmp fill_col
fill_next:
    inc si
    dec dx
    jmp fill_row
fill_done:
    pop si
    pop dx
    pop cx
    pop ax
    ret

draw_char:
    push ax
    push bx
    push di
    sub al, 32
    jae draw_ch_ok
    xor al, al
draw_ch_ok:
    cmp al, 59
    jb draw_ch_idx
    xor al, al
draw_ch_idx:
    xor ah, ah
    shl ax, 3
    add ax, font
    mov word ptr [fontptr], ax
    mov byte ptr [trow], 0
draw_ch_row:
    cmp byte ptr [trow], 8
    je draw_ch_done
    mov si, word ptr [fontptr]
    mov al, byte ptr [trow]
    xor ah, ah
    add si, ax
    mov al, byte ptr [si]
    mov byte ptr [tbits], al
    mov byte ptr [tcol], 0
draw_ch_col:
    cmp byte ptr [tcol], 8
    je draw_ch_next
    mov al, byte ptr [tbits]
    test al, 0x80
    jz draw_ch_skip
    mov ax, word ptr [gx]
    mov bl, byte ptr [tcol]
    xor bh, bh
    add ax, bx
    mov word ptr [px], ax
    mov ax, word ptr [gy]
    mov bl, byte ptr [trow]
    xor bh, bh
    add ax, bx
    mov word ptr [py], ax
    mov al, byte ptr [gc]
    mov byte ptr [gc], al
    call plot
draw_ch_skip:
    shl byte ptr [tbits], 1
    inc byte ptr [tcol]
    jmp draw_ch_col
draw_ch_next:
    inc byte ptr [trow]
    jmp draw_ch_row
draw_ch_done:
    pop di
    pop bx
    pop ax
    ret

draw_text:
    push ax
    push si
draw_tx_loop:
    lodsb
    test al, al
    jz draw_tx_done
    push si
    call draw_char
    pop si
    add word ptr [gx], 8
    jmp draw_tx_loop
draw_tx_done:
    pop si
    pop ax
    ret

gui_draw:
    mov word ptr [gx], 0
    mov word ptr [gy], 0
    mov word ptr [gw], 640
    mov word ptr [gh], 480
    mov byte ptr [gc], 1
    call fill_rect
    call draw_desktop
    call draw_menubar
    cmp byte ptr [fullscr], 0
    jne gui_full
    call draw_window
    call draw_icons
    call draw_taskbar
    ret
gui_full:
    call draw_fullscreen
    call draw_taskbar
    ret

draw_taskbar:
    mov byte ptr [wm], 0
    mov word ptr [gx], 0
    mov word ptr [gy], 460
    mov word ptr [gw], 640
    mov word ptr [gh], 20
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 0
    mov word ptr [gy], 460
    mov word ptr [gw], 640
    mov word ptr [gh], 1
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 30
    mov word ptr [gy], 466
    mov byte ptr [gc], 1
    mov si, m_btn_edit
    call draw_text
    mov word ptr [gx], 120
    mov word ptr [gy], 466
    mov byte ptr [gc], 1
    mov si, m_btn_snake
    call draw_text
    mov word ptr [gx], 220
    mov word ptr [gy], 466
    mov byte ptr [gc], 1
    mov si, m_btn_pong
    call draw_text
    mov word ptr [gx], 4
    mov word ptr [gy], 464
    mov word ptr [gw], 14
    mov word ptr [gh], 14
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 7
    mov word ptr [gy], 467
    mov word ptr [gw], 8
    mov word ptr [gh], 8
    mov byte ptr [gc], 0
    call fill_rect
    ret

draw_fullscreen:
    mov byte ptr [wm], 0
    mov word ptr [gx], 0
    mov word ptr [gy], 20
    mov word ptr [gw], 640
    mov word ptr [gh], 460
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 0
    mov word ptr [gy], 20
    mov word ptr [gw], 640
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 0
    mov word ptr [gy], 479
    mov word ptr [gw], 640
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 0
    mov word ptr [gy], 20
    mov word ptr [gw], 1
    mov word ptr [gh], 460
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 639
    mov word ptr [gy], 20
    mov word ptr [gw], 1
    mov word ptr [gh], 460
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 8
    mov word ptr [gy], 30
    mov byte ptr [gc], 0
    mov si, m_files
    call draw_text
    mov word ptr [gx], 600
    mov word ptr [gy], 28
    mov word ptr [gw], 13
    mov word ptr [gh], 13
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 602
    mov word ptr [gy], 30
    mov word ptr [gw], 9
    mov word ptr [gh], 9
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 604
    mov word ptr [gy], 32
    mov word ptr [gw], 5
    mov word ptr [gh], 5
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 60
    mov word ptr [gy], 100
    call draw_folder
    mov word ptr [gx], 120
    mov word ptr [gy], 108
    mov byte ptr [gc], 0
    mov si, m_empty
    call draw_text
    mov word ptr [gx], 60
    mov word ptr [gy], 170
    call draw_folder
    mov word ptr [gx], 120
    mov word ptr [gy], 178
    mov byte ptr [gc], 0
    mov si, m_system
    call draw_text
    mov word ptr [gx], 60
    mov word ptr [gy], 240
    call draw_folder
    mov word ptr [gx], 120
    mov word ptr [gy], 248
    mov byte ptr [gc], 0
    mov si, m_copy
    call draw_text
    mov word ptr [gx], 60
    mov word ptr [gy], 320
    mov byte ptr [gc], 0
    mov si, m_fs_hint
    call draw_text
    ret

draw_desktop:
    push ax
    push bx
    push cx
    push di
    push es
    mov ax, 0xA000
    mov es, ax
    mov word ptr [py], 20
desktop_row:
    cmp word ptr [py], 480
    jae desktop_done
    mov ax, word ptr [py]
    mov bx, 80
    mul bx
    mov di, ax
    mov al, 0xAA
    test byte ptr [py], 1
    jz desktop_pat
    mov al, 0x55
desktop_pat:
    mov cx, 80
    rep stosb
    inc word ptr [py]
    jmp desktop_row
desktop_done:
    pop es
    pop di
    pop cx
    pop bx
    pop ax
    ret

draw_menubar:
    mov word ptr [gx], 0
    mov word ptr [gy], 0
    mov word ptr [gw], 640
    mov word ptr [gh], 20
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 0
    mov word ptr [gy], 20
    mov word ptr [gw], 640
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 6
    mov word ptr [gy], 2
    mov word ptr [gw], 16
    mov word ptr [gh], 16
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 28
    mov word ptr [gy], 6
    mov byte ptr [gc], 0
    mov si, m_menu
    call draw_text
    ret

draw_window:
    mov byte ptr [wm], 1
    mov word ptr [gx], 40
    mov word ptr [gy], 60
    mov word ptr [gw], 400
    mov word ptr [gh], 240
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 40
    mov word ptr [gy], 60
    mov word ptr [gw], 400
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 40
    mov word ptr [gy], 299
    mov word ptr [gw], 400
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 40
    mov word ptr [gy], 60
    mov word ptr [gw], 1
    mov word ptr [gh], 240
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 439
    mov word ptr [gy], 60
    mov word ptr [gw], 1
    mov word ptr [gh], 240
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [py], 62
stripes:
    cmp word ptr [py], 79
    jae stripes_done
    mov word ptr [gx], 41
    mov word ptr [gy], 0
    mov ax, word ptr [py]
    mov word ptr [gy], ax
    mov word ptr [gw], 398
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    add word ptr [py], 2
    jmp stripes
stripes_done:
    mov word ptr [gx], 46
    mov word ptr [gy], 66
    mov word ptr [gw], 11
    mov word ptr [gh], 11
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 46
    mov word ptr [gy], 66
    mov word ptr [gw], 11
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 46
    mov word ptr [gy], 76
    mov word ptr [gw], 11
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 46
    mov word ptr [gy], 66
    mov word ptr [gw], 1
    mov word ptr [gh], 11
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 56
    mov word ptr [gy], 66
    mov word ptr [gw], 1
    mov word ptr [gh], 11
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 49
    mov word ptr [gy], 69
    mov word ptr [gw], 5
    mov word ptr [gh], 5
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 192
    mov word ptr [gy], 63
    mov word ptr [gw], 96
    mov word ptr [gh], 14
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 196
    mov word ptr [gy], 66
    mov byte ptr [gc], 0
    mov si, m_title
    call draw_text
    mov word ptr [gx], 41
    mov word ptr [gy], 80
    mov word ptr [gw], 398
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 46
    mov word ptr [gy], 83
    mov byte ptr [gc], 0
    mov si, m_items
    call draw_text
    mov word ptr [gx], 160
    mov word ptr [gy], 83
    mov byte ptr [gc], 0
    mov si, m_disk
    call draw_text
    mov word ptr [gx], 320
    mov word ptr [gy], 83
    mov byte ptr [gc], 0
    mov si, m_avail
    call draw_text
    mov word ptr [gx], 41
    mov word ptr [gy], 95
    mov word ptr [gw], 398
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 70
    mov word ptr [gy], 115
    call draw_folder
    mov word ptr [gx], 44
    mov word ptr [gy], 152
    mov byte ptr [gc], 0
    mov si, m_empty
    call draw_text
    mov word ptr [gx], 180
    mov word ptr [gy], 115
    call draw_folder
    mov word ptr [gx], 150
    mov word ptr [gy], 152
    mov byte ptr [gc], 0
    mov si, m_system
    call draw_text
    mov word ptr [gx], 300
    mov word ptr [gy], 115
    call draw_disk
    mov word ptr [gx], 264
    mov word ptr [gy], 152
    mov byte ptr [gc], 0
    mov si, m_copy
    call draw_text
    mov word ptr [gx], 56
    mov word ptr [gy], 274
    mov byte ptr [gc], 0
    mov si, m_hint
    call draw_text
    mov word ptr [gx], 424
    mov word ptr [gy], 96
    mov word ptr [gw], 16
    mov word ptr [gh], 203
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 424
    mov word ptr [gy], 96
    mov word ptr [gw], 16
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 424
    mov word ptr [gy], 298
    mov word ptr [gw], 16
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 424
    mov word ptr [gy], 96
    mov word ptr [gw], 1
    mov word ptr [gh], 203
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 439
    mov word ptr [gy], 96
    mov word ptr [gw], 1
    mov word ptr [gh], 203
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 430
    mov word ptr [gy], 112
    mov word ptr [gw], 4
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 430
    mov word ptr [gy], 128
    mov word ptr [gw], 4
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 430
    mov word ptr [gy], 160
    mov word ptr [gw], 4
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 430
    mov word ptr [gy], 268
    mov word ptr [gw], 4
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 430
    mov word ptr [gy], 284
    mov word ptr [gw], 4
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov byte ptr [wm], 0
    ret

draw_folder:
    push ax
    push bx
    push cx
    push dx
    mov ax, word ptr [gx]
    mov bx, word ptr [gy]
    mov word ptr [fx], ax
    mov word ptr [fy], bx
    mov word ptr [gx], ax
    mov word ptr [gy], bx
    mov word ptr [gw], 32
    mov word ptr [gh], 24
    mov byte ptr [gc], 0
    call fill_rect
    mov ax, word ptr [fx]
    inc ax
    mov word ptr [gx], ax
    mov bx, word ptr [fy]
    add bx, 5
    mov word ptr [gy], bx
    mov word ptr [gw], 30
    mov word ptr [gh], 18
    mov byte ptr [gc], 1
    call fill_rect
    mov ax, word ptr [fx]
    mov word ptr [gx], ax
    mov bx, word ptr [fy]
    mov word ptr [gy], bx
    mov word ptr [gw], 14
    mov word ptr [gh], 4
    mov byte ptr [gc], 0
    call fill_rect
    mov ax, word ptr [fx]
    inc ax
    mov word ptr [gx], ax
    mov bx, word ptr [fy]
    inc bx
    mov word ptr [gy], bx
    mov word ptr [gw], 12
    mov word ptr [gh], 2
    mov byte ptr [gc], 1
    call fill_rect
    pop dx
    pop cx
    pop bx
    pop ax
    ret

draw_disk:
    push ax
    push bx
    push cx
    push dx
    mov ax, word ptr [gx]
    mov bx, word ptr [gy]
    mov word ptr [fx], ax
    mov word ptr [fy], bx
    mov word ptr [gw], 32
    mov word ptr [gh], 24
    mov byte ptr [gc], 0
    call fill_rect
    mov ax, word ptr [fx]
    inc ax
    mov word ptr [gx], ax
    mov bx, word ptr [fy]
    inc bx
    mov word ptr [gy], bx
    mov word ptr [gw], 30
    mov word ptr [gh], 22
    mov byte ptr [gc], 1
    call fill_rect
    mov ax, word ptr [fx]
    inc ax
    mov word ptr [gx], ax
    mov bx, word ptr [fy]
    add bx, 4
    mov word ptr [gy], bx
    mov word ptr [gw], 20
    mov word ptr [gh], 4
    mov byte ptr [gc], 0
    call fill_rect
    mov ax, word ptr [fx]
    add ax, 20
    mov word ptr [gx], ax
    mov bx, word ptr [fy]
    add bx, 14
    mov word ptr [gy], bx
    mov word ptr [gw], 8
    mov word ptr [gh], 7
    mov byte ptr [gc], 0
    call fill_rect
    pop dx
    pop cx
    pop bx
    pop ax
    ret

draw_icons:
    mov word ptr [gx], 520
    mov word ptr [gy], 110
    call draw_folder
    mov word ptr [gx], 504
    mov word ptr [gy], 146
    mov byte ptr [gc], 0
    mov si, m_btn_edit
    call draw_text
    mov word ptr [gx], 520
    mov word ptr [gy], 180
    call draw_folder
    mov word ptr [gx], 504
    mov word ptr [gy], 216
    mov byte ptr [gc], 0
    mov si, m_btn_snake
    call draw_text
    mov word ptr [gx], 520
    mov word ptr [gy], 250
    call draw_folder
    mov word ptr [gx], 504
    mov word ptr [gy], 286
    mov byte ptr [gc], 0
    mov si, m_btn_pong
    call draw_text
    mov word ptr [gx], 520
    mov word ptr [gy], 40
    call draw_disk
    mov word ptr [gx], 492
    mov word ptr [gy], 70
    mov byte ptr [gc], 0
    mov si, m_sysdisk
    call draw_text
    mov word ptr [gx], 520
    mov word ptr [gy], 400
    mov word ptr [gw], 32
    mov word ptr [gh], 24
    mov byte ptr [gc], 1
    call fill_rect
    mov word ptr [gx], 520
    mov word ptr [gy], 400
    mov word ptr [gw], 32
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 520
    mov word ptr [gy], 423
    mov word ptr [gw], 32
    mov word ptr [gh], 1
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 520
    mov word ptr [gy], 400
    mov word ptr [gw], 1
    mov word ptr [gh], 24
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 551
    mov word ptr [gy], 400
    mov word ptr [gw], 1
    mov word ptr [gh], 24
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 528
    mov word ptr [gy], 400
    mov word ptr [gw], 1
    mov word ptr [gh], 20
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 536
    mov word ptr [gy], 400
    mov word ptr [gw], 1
    mov word ptr [gh], 20
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 544
    mov word ptr [gy], 400
    mov word ptr [gw], 1
    mov word ptr [gh], 20
    mov byte ptr [gc], 0
    call fill_rect
    mov word ptr [gx], 504
    mov word ptr [gy], 430
    mov byte ptr [gc], 0
    mov si, m_trash
    call draw_text
    ret

cursor_xor:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov byte ptr [crow], 0
cur_row_loop:
    cmp byte ptr [crow], 16
    je cur_done
    mov al, byte ptr [crow]
    xor ah, ah
    shl ax, 1
    mov si, cursor_bits
    add si, ax
    mov dx, word ptr [si]
    mov byte ptr [ccol], 0
cur_col_loop:
    cmp byte ptr [ccol], 16
    je cur_next
    test dx, 0x8000
    jz cur_skip
    mov ax, word ptr [cx_pos]
    mov bl, byte ptr [ccol]
    xor bh, bh
    add ax, bx
    mov word ptr [px], ax
    mov ax, word ptr [cy_pos]
    mov bl, byte ptr [crow]
    xor bh, bh
    add ax, bx
    mov word ptr [py], ax
    call plot_xor
cur_skip:
    shl dx, 1
    inc byte ptr [ccol]
    jmp cur_col_loop
cur_next:
    inc byte ptr [crow]
    jmp cur_row_loop
cur_done:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

banner: db {{BANNER}}
hint: db {{HINT}}
prompt: db {{PROMPT}}
s_help: db {{S_HELP}}
s_ver: db {{S_VER}}
s_mem: db {{S_MEM}}
s_unknown: db {{S_UNKNOWN}}
c_help: db {{C_HELP}}
c_ver: db {{C_VER}}
c_cls: db {{C_CLS}}
c_mem: db {{C_MEM}}
c_echo: db {{C_ECHO}}
c_gui: db {{C_GUI}}
c_reboot: db {{C_REBOOT}}
c_apps: db {{C_APPS}}
c_time: db {{C_TIME}}
c_date: db {{C_DATE}}
c_beep: db {{C_BEEP}}
c_exec: db {{C_EXEC}}
kw_print: db 80, 82, 73, 78, 84, 0
kw_beep: db 66, 69, 69, 80, 0
kw_wait: db 87, 65, 73, 84, 0
kw_end: db 69, 78, 68, 0
script_data: db {{SCRIPT_DATA}}
bcd_lo: db 0
io_lba: dw 0
io_cyl: db 0
io_head: db 0
io_sec: db 0
io_buf: db {{ZEROS512}}
fs_buf: db {{ZEROS512}}
fs_name: db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
fs_idx: dw 0
fs_lba: dw 0
fs_left: dw 0
fs_newsecs: dw 0
fs_data: dw 0
fs_len: dw 0
notes_name: db 78, 79, 84, 69, 83, 32, 32, 32, 84, 88, 84
c_dir: db {{C_DIR}}
c_type: db {{C_TYPE}}
c_del: db {{C_DEL}}
s_nofile: db {{S_NOFILE}}
c_run: db {{C_RUN}}
s_noapp: db {{S_NOAPP}}
s_badapp: db {{S_BADAPP}}
m_menu: db {{M_MENU}}
m_title: db {{M_TITLE}}
m_items: db {{M_ITEMS}}
m_disk: db {{M_DISK}}
m_avail: db {{M_AVAIL}}
m_empty: db {{M_EMPTY}}
m_system: db {{M_SYSTEM}}
m_copy: db {{M_COPY}}
m_sysdisk: db {{M_SYSDISK}}
m_trash: db {{M_TRASH}}
m_hint: db {{M_HINT}}
m_files: db {{M_FILES}}
m_fs_hint: db {{M_FS_HINT}}
m_btn_edit: db {{M_BTN_EDIT}}
m_btn_snake: db {{M_BTN_SNAKE}}
m_btn_pong: db {{M_BTN_PONG}}
m_about: db {{M_ABOUT}}
m_close: db {{M_CLOSE}}
m_quit: db {{M_QUIT}}
m_dlg1: db {{M_DLG1}}
m_dlg2: db {{M_DLG2}}
m_dlg3: db {{M_DLG3}}
font: db {{FONT}}
scancodes: db {{SCAN}}
cursor_bits: dw {{CURSOR}}
cur_row: db 0
cur_col: db 0
linelen: db 0
linebuf: db {{ZEROS64}}
px: dw 0
py: dw 0
gc: db 0
gx: dw 0
gy: dw 0
gw: dw 0
gh: dw 0
trow: db 0
tcol: db 0
tbits: db 0
fontptr: dw 0
fx: dw 0
fy: dw 0
cx_pos: dw 0
cy_pos: dw 0
mstate: db 0
mflags: db 0
mprev: db 0
gui_exit: db 0
crow: db 0
ccol: db 0
mbuf: db 0, 0, 0
app_entry: dw 0
app_sp: dw 0
kern_sp: dw 0
ld_lba: dw 0
ld_cnt: dw 0
ld_cyl: db 0
ld_head: db 0
ld_sec: db 0
apptab: db {{APPTAB}}
wm: db 0
fullscr: db 0
rx: dw 0
ry: dw 0
wdx: dw 0
wdy: dw 0
sx: dw 0
sy: dw 0
dragging: db 0
dragx: dw 0
dragy: dw 0
wdx0: dw 0
wdy0: dw 0
sel_icon: db 0
launch_idx: db 0
menu_open: db 0
dialog_open: db 0
menu_x: dw 0
inv_x: dw 0
inv_y: dw 0
inv_w: dw 0
inv_h: dw 0

