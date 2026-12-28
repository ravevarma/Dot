X=riscv64-unknown-elf-
CF=-march=rv32im_zicsr_zifencei -mabi=ilp32 -mstrict-align -Os -ffreestanding -fno-builtin -nostdlib -Wall -Wextra -Ifw
B=build
include make/targets.mk
