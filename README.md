# Bootloader x86 em modo real (16 bits)

Trabalho Prático 02 da disciplina de Sistemas Operacionais. É um bootloader de um setor (512 bytes), escrito em Assembly x86 de 16 bits (sintaxe Intel, GNU `as`), que roda logo depois que a BIOS liga a máquina. Ele lê do disquete um kernel guardado em pedaços espalhados pelo disco, monta esses pedaços na memória e passa o controle para o kernel.

## O problema

O kernel não fica em setores contíguos. Ele foi dividido em pedaços gravados em posições arbitrárias de um disquete de 1,44 MB, e um cabeçalho no **setor LBA 1** diz onde cada pedaço está e para onde ele vai. O bootloader precisa:

1. ler esse cabeçalho;
2. carregar cada pedaço no lugar certo da memória;
3. preparar os registradores e a pilha que o kernel espera;
4. saltar para o kernel.

Os pedaços mudam de posição de um disco para outro, por isso o bootloader **não pode fixar endereços de setores no código**: ele lê tudo do cabeçalho. Só o formato do cabeçalho e as convenções de entrega são fixos.

## Formato do cabeçalho

A tabela começa no byte `0xE2` (226) do setor LBA 1:

| Deslocamento | Tamanho | Conteúdo |
|---|---|---|
| `+0` | 1 byte | `n`: quantidade de pedaços |
| `+1` | 2 bytes | `SEGMENTO`: segmento onde o kernel será montado |
| `+3` | 2 bytes | valor de confirmação, entregue ao kernel em `CX` |
| `+5` | 4 × `n` bytes | entradas da tabela, uma por pedaço |

Cada entrada tem 4 bytes:

| Byte | Conteúdo |
|---|---|
| 0–1 | LBA do primeiro setor do pedaço |
| 2 | quantidade de setores do pedaço |
| 3 | setor de destino dentro do kernel |

Os valores de 2 bytes são little-endian. Um pedaço com destino `d` é carregado em `SEGMENTO:(d × 512)`.

## Como o bootloader funciona

1. **Ambiente:** zera `DS`, `ES` e `SS`, põe uma pilha provisória abaixo de `0x7C00` e guarda o número do drive de boot que a BIOS deixou em `DL`.
2. **Reset do disco:** chama `int 0x13` com `AH = 0`.
3. **Cabeçalho:** lê o LBA 1 para `0000:7E00`.
4. **Pedaços:** para cada entrada, calcula o segmento de destino (`SEGMENTO + destino × 32` parágrafos) e lê os setores um a um, avançando o `ES` em 512 bytes a cada leitura. Ler um setor por vez evita leituras que cruzam trilhas e limites de 64 KiB de DMA.
5. **Entrega do controle:**
   - `CX` = valor de confirmação do cabeçalho
   - `DL` = drive de boot
   - pilha em `SS:SP = 0x7500:0x87F0`
6. **Salto:** faz `push SEGMENTO`, `push 0` e `retf` para chegar a `SEGMENTO:0000`.

### Leitura de setores (`read_lba`)

A BIOS do disquete trabalha com CHS (cilindro, cabeça, setor), então a rotina converte o LBA usando a geometria do disquete de 1,44 MB (18 setores por trilha, 2 cabeças):

```
S = (LBA mod 18) + 1
H = (LBA / 18) mod 2
C =  LBA / 36
```

Cada leitura é tentada até 3 vezes, com reset do controlador entre as tentativas. Se todas falharem, o bootloader imprime `E` na tela e trava com `hlt`.

## Compilação

Você precisa de GNU binutils (`as`, `ld` e `objcopy`):

```sh
as -o bootloader.o bootloader.s
ld -Ttext 0x7c00 -o bootloader.elf bootloader.o
objcopy -O binary -j .text bootloader.elf bootloader
```

O resultado é um binário de exatamente 512 bytes que termina com a assinatura de boot `0x55AA`.

## Teste no QEMU

O bootloader precisa de um disco no formato descrito acima. O código não acompanha o disco, que é fornecido pela disciplina. Para testar, grave o bootloader no setor 0 de uma cópia do disco:

```sh
cp disco.img teste.img
dd if=bootloader of=teste.img conv=notrunc
qemu-system-i386 -drive file=teste.img,format=raw,if=floppy
```

Se tudo der certo, o kernel inicia e confere os valores recebidos.

## Estrutura

```
bootloader.s   código-fonte do bootloader
README.md      este arquivo
```
