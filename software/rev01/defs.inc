; Apple //c memory + clock card: shared definitions (slot 4)

; --- card registers, in the card's CPLD (cpld/rev01)
XAL      = $C0C0        ; pointer low
XAM      = $C0C1        ; pointer middle
XAH      = $C0C2        ; pointer high nibble
PORT     = $C0C3        ; data; in RTC mode, the clock port
XEN      = $C400        ; any access to $C4xx turns the registers on (they're off after /RESET)

; --- ProDOS 8 global page
MLI      = $BF00
DATETIME = $BF06        ; JMP clock driver (RTS when none)
DATE     = $BF90        ; DATELO, DATEHI
TIME     = $BF92        ; minute, hour
MACHID   = $BF98

COUT     = $FDED
