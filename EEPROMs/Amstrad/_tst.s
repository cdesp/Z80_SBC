
defs $66
org $66
; Assuming this is placed at your NMI handler address (or jumped to from 0x0066)
nmi_test_handler:
    ; Save all standard registers
    push af
    push bc
    push de
    push hl
    push ix
    push iy
    
    ; Save alternate registers (shadow registers)
    exx
    ex af, af'
    push af
    push bc
    push de
    push hl
    
    ; --- NO CODE HERE (Zero payload test) ---
    
    ; Restore alternate registers
    pop hl
    pop de
    pop bc
    pop af
    ex af, af'
    exx
    
    ; Restore standard registers
    pop iy
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    
    ; Return from NMI (automatically restores IFF1/interrupt state)
    retn