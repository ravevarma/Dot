/* ref.c : reference run on mini-rv32ima by CNLohr (separate project, separate author). Prints 96 result words. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define MINI_RV32_RAM_SIZE 262144
#define MINIRV32_IMPLEMENTATION
#include "mini-rv32ima.h"
int main(int c, char **v) { static uint8_t m[MINI_RV32_RAM_SIZE + 64]; FILE *f = fopen(v[1], "rb"); fread(m, 1, sizeof m, f); struct MiniRV32IMAState s; memset(&s, 0, sizeof s); s.pc = 0x80000000; s.extraflags |= 3;
  for (int i = 0; i < 5000; i++) { MiniRV32IMAStep(&s, m, 0, 0, 1); if (*(uint32_t *)(m + 0x1000) == 1) break; } for (int i = 0; i < 96; i++) printf("%08x\n", ((uint32_t *)(m + 0x10000))[i]); return 0; }
