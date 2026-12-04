.code16
.intel_syntax noprefix
.global _start

# Valores da ficha (iguais no disco de correcao)
.equ HDR,   0x7E00          # onde o cabecalho (LBA 1) e lido
.equ TAB,   0x7E00 + 0xE2   # inicio da tabela: byte 226 do setor
.equ PILHA_SS, 0x7500
.equ PILHA_SP, 0x87F0

_start:
    # 1. Ambiente
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti
    mov [drive], dl

    # 2. Reset do disco
    xor ah, ah
    int 0x13

    # 3. Cabecalho (LBA 1) -> 0000:7E00
    mov ax, 1
    mov bx, HDR
    call read_lba

    # 4. Pedacos do kernel
    mov si, TAB
    xor cx, cx
    mov cl, [si]            # n = quantidade de pedacos
    add si, 5               # si -> primeira entrada
    jcxz handoff

piece:
    push cx
    xor bx, bx
    mov bl, [si+3]          # destino
    shl bx, 5               # destino * 512 / 16 (em paragrafos)
    add bx, [TAB+1]         # + SEGMENTO
    mov es, bx              # ES:0000 = SEGMENTO:(destino*512)
    xor bx, bx
    mov ax, [si]            # LBA do pedaco
    xor cx, cx
    mov cl, [si+2]          # quantidade de setores
    jcxz piece_done

sector:
    call read_lba           # le 1 setor (LBA em AX) para ES:BX
    inc ax                  # proximo LBA
    mov dx, es
    add dx, 32              # +512 bytes
    mov es, dx
    loop sector

piece_done:
    add si, 4               # proxima entrada
    pop cx
    loop piece

    # 5. Entrega do controle
handoff:
    mov ax, [TAB+1]         # SEGMENTO
    mov cx, [TAB+3]         # confirmacao -> CX (ficha)
    mov dl, [drive]         # drive de boot
    cli
    mov bx, PILHA_SS
    mov ss, bx
    mov sp, PILHA_SP
    sti
    # 6. Salto para SEGMENTO:0000
    push ax
    push 0
    retf

# Le 1 setor. Entrada: AX = LBA, ES:BX = destino. Preserva registradores.
read_lba:
    pusha
    xor dx, dx
    mov cx, 18
    div cx                  # AX = LBA/18, DX = LBA mod 18
    inc dl
    mov cl, dl              # S = (LBA mod 18) + 1
    mov dh, al
    and dh, 1               # H = (LBA/18) mod 2
    shr ax, 1
    mov ch, al              # C = LBA/36
    mov dl, [drive]
    mov di, 3               # tentativas
retry:
    mov ax, 0x0201          # AH=02 leitura, AL=1 setor
    int 0x13
    jnc read_ok
    xor ah, ah              # erro: reset e tenta de novo
    int 0x13
    dec di
    jnz retry
    mov ax, 0x0E45          # imprime 'E' e trava
    xor bh, bh
    int 0x10
hang:
    hlt
    jmp hang
read_ok:
    popa
    ret

drive: .byte 0

end:
    .fill 510-(.-_start), 1, 0
    .byte 0x55, 0xaa
