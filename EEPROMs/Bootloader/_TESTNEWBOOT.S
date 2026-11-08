

ORG $6000

DEVMMU EQU $00

LD A,$82
LD B,0
CALL MMU_WRITE
INC A
INC B
CALL MMU_WRITE
JP 0



; MAP A PAGE TO A BANK
; IN:  B = bank number (0-7)
;      A = page for that bank
MMU_WRITE:      
                LD C, DEVMMU
                SLA B                     ; Shift bank number to align with CPLD pins
                SLA B
                SLA B
                SLA B
                SLA B                     ; Bank number in B is now shifted by 5
                OUT (C), A
                RET