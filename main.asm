; Main program code
;
; Formatting:
; - Width: 132 Columns
; - Tab Size: 4, using tab
; - Comments: Column 57

; enable backslash escape sequences
.feature string_escapes +

; Reset handler
Reset:
		lda #$00										; clear RAM
		tax
@clrmem:
		sta $00,x
		sta $0100,x
		sta $0200,x
		sta $0300,x
		sta $0400,x
		sta $0500,x
		sta $0600,x
		sta $0700,x
		inx
		bne @clrmem
		
		jsr InitZPStack
		jsr InitBuffer
		jsr MoveSpritesOffscreen
		jsr InitNametables
		
		lda #BUFFER_SIZE								; set VRAM buffer size
		sta VRAM_BUFFER_SIZE

		lda #%10000000									; enable NMIs & change background pattern map access
		sta PPU_CTRL_MIRROR
		sta PPU_CTRL
		
Main:
		jsr ReadOrDownPads								; read controllers + expansion port
		jsr ProcessMode
		jsr WaitForNMI
		beq Main										; back to main loop

; "NMI" routine which is entered to bypass the BIOS check
Bypass:
		lda #$00										; disable NMIs since we don't need them anymore
		sta PPU_CTRL
		
		lda #<NonMaskableInterrupt						; put real NMI handler in NMI vector 3
		sta NMI_3
		lda #>NonMaskableInterrupt
		sta NMI_3+1
		
		lda #$35										; tell the FDS that the BIOS "did its job"
		sta RST_FLAG
		lda #$ac
		sta RST_TYPE
		
		jmp ($fffc)										; jump to reset FDS
		
; NMI handler
NonMaskableInterrupt:
		bit NMIRunning									; exit if NMI is already in progress
		bmi InterruptRequest
		
		sec
		ror NMIRunning									; set flag for NMI in progress
		
		pha												; back up A/X/Y
		txa
		pha
		tya
		pha
		
		lda NMIReady									; check if ready to do NMI logic (i.e. not a lag frame)
		beq NotReady
		
		jsr SpriteDMA
		
		lda NeedDraw									; transfer Data to PPU if required
		beq :+
		
		jsr WriteVRAMBuffer								; transfer data from VRAM buffer at $0302
		jsr SetScroll									; reset scroll after PPUADDR writes
		dec NeedDraw
		
:
		lda NeedPPUMask									; write PPUMASK if required
		beq :+
		
		lda PPU_MASK_MIRROR
		sta PPU_MASK
		dec NeedPPUMask

:
		dec NMIReady

NotReady:
		jsr SetScroll									; remember to set scroll on lag frames
		
		pla												; restore X/Y/A
		tay
		pla
		tax
		pla
		
		asl NMIRunning									; clear flag for NMI in progress before exiting
		
; IRQ handler (unused for now)
InterruptRequest:
		rti

; Init BIOS ZP & stack variables to the expected values after clearing them
.proc ZPStackData
	.byte $ff, $2e, 0, 0, 0, $06, $10, $c0, $80, $35, $53
.endproc

InitZPStack:
		ldx #.sizeof(ZPStackData)
@loop:
		lda ZPStackData,x
		sta a:FDS_EXT_MIRROR,x
		dex
		bpl @loop
		rts

EnableRendering:
		lda #%00011110									; enable rendering and queue it for next NMI
	.byte $2c											; [skip 2 bytes]

DisableSprites:
		lda #%00001010
	.byte $2c											; [skip 2 bytes]

DisableRendering:
		lda #%00000000									; disable background and queue it for next NMI

UpdatePPUMask:
		sta PPU_MASK_MIRROR
		lda #$01
		sta NeedPPUMask
		rts

MoveSpritesOffscreen:
		lda #$ff										; fill OAM buffer with $ff to move offscreen
		ldx #>oam
		ldy #>oam
		jmp MemFill

InitNametables:
		lda #$20										; top-left
		jsr InitNametable
		lda #$2C										; bottom-right (works for both arrangements)

InitNametable:
		ldx #$00										; clear nametable & attributes for high address held in A
		ldy #$00
		jmp VRAMFill

NumToChars:												; converts A into hex chars and puts them in X/Y
		pha
		and #$0f
		tay
		lda NybbleToChar,y
		tay
		pla
		lsr
		lsr
		lsr
		lsr
		tax
		lda NybbleToChar,x
		tax
		rts

NybbleToChar:
	.byte "0123456789ABCDEF"


WaitForNMI:
		inc NMIReady
:
		lda NMIReady
		bne :-
		rts

; Jump table for main logic
ProcessMode:
		lda Mode
		jsr JumpEngine
	.addr BGInit
	.addr DumpModeSelect
	.addr Prep
; Read mode
	.addr ReadData
	.addr SaveDiskFiles
; Write/Rewrite mode
	.addr LoadDiskFiles
	.addr WriteData
; (shared)
	.addr Success
	.addr DoNothing

; Initialise background to display the program name and FDS BIOS revision
BGInit:
		jsr DisableRendering
		jsr WaitForNMI
		jsr VRAMStructWrite
	.addr BGData
		inc Mode
		jmp EnableRendering								; remember to enable rendering for the next NMI

; Selection interface for various modes
DumpModeSelect:
		lda P1_PRESSED
		and #BUTTON_START
		beq :+
		
		inc Mode										; go to next mode on start press
		rts
:
		lda P1_PRESSED
		and #(BUTTON_UP | BUTTON_DOWN)
		beq :+
		
		lda DumpMode									; toggle dump mode on up/down press
		eor #$01
		sta DumpMode
:
		lda P1_PRESSED
		and #BUTTON_SELECT
		beq :+
		
		lda RewriteMode									; toggle rewrite mode on up/down press
		eor #$01
		sta RewriteMode
		jsr QueueWriteProtectMessage
		lda #$01										; queue VRAM transfer for next NMI
		sta NeedDraw
:

		ldx DumpMode
		lda CursorYPos,x
		sta oam											; Y position
		lda #$1f										; (rightwards arrow)
		sta oam+1										; tile number
		lda #$00
		sta oam+2										; attributes
		lda #60
		sta oam+3										; X position
		rts

CursorYPos:
	.byte 120-1, 136-1

; Print a message before accessing the Turbo File and/or disk
Prep:
		jsr InitFileHeader
		ldx DumpMode
		lda FileSizes,x
		sta FileHeader+12								; set file size hi byte
		lda MaxFileNums,x
		sta FileNumCMP+1								; set max file count - 1
		
		jsr QueuePrepMessage
		vram_addr_string $2000, 9, 15, BlankMsg, BlankMsgLength
		vram_addr_string $2000, 9, 17, BlankMsg, BlankMsgLength
		jsr DisableSprites								; avoid visible OAM decay during dumping process
		
		inc Mode										; next mode
		lda RewriteMode
		asl a
		adc Mode
		sta Mode
		
		lda #$01										; queue VRAM transfer for next NMI
		sta NeedDraw
		rts

QueueWriteProtectMessage:
		lda RewriteMode
		bne :+
		vram_addr_string $2000, 16, 23, SaveMsg, SaveMsgLength
		vram_addr_string $2000, 24, 25, WriteProtectON, WriteProtectONLength
		rts
:
		vram_addr_string $2000, 16, 23, LoadMsg, LoadMsgLength
		vram_addr_string $2000, 24, 25, WriteProtectOFF, WriteProtectOFFLength
		rts

QueuePrepMessage:
		lda RewriteMode
		bne :+
		vram_addr_string $2000, 10, 12, SavePrepMsg, SavePrepMsgLength
		rts
:
		vram_addr_string $2000, 10, 12, LoadPrepMsg, LoadPrepMsgLength
		rts

.include "turbofile-access.asm"

ReadData:
		jsr VINTWait_Safe								; disable NMIs
		jsr InitPointer
@loop:
		jsr TurboFile_ReadByte
		sta (DataPtr),y
		inc DataPtr
		bne @loop
		inc DataPtr+1
		lda DataPtr+1
		cmp #>(__FILE4_DAT_RUN__ + DATA_SIZE)
		bcc @loop
		
		inc Mode
		jmp EnableNMI

WriteData:
		jsr VINTWait_Safe								; disable NMIs
		jsr InitPointer
@loop:
		lda (DataPtr),y
		jsr TurboFile_WriteByte
		inc DataPtr
		bne @loop
		inc DataPtr+1
		lda DataPtr+1
		cmp #>(__FILE4_DAT_RUN__ + DATA_SIZE)
		bcc @loop
		
		inc Mode
		jmp EnableNMI

InitBuffer:
		lda #$00
		ldx #>__FILE4_DAT_RUN__
		ldy #>(__FILE4_DAT_RUN__ + DATA_SIZE - 1)
		jmp MemFill

InitPointer:
		lda #<__FILE4_DAT_RUN__
		sta DataPtr
		lda #>__FILE4_DAT_RUN__
		sta DataPtr+1
		ldy #0
		jmp TurboFile_ResetAddress

; Write the data to 1KiB disk files & show error messages if necessary
SaveDiskFiles:
		jsr VINTWait_Safe								; disable NMIs
		lda FileNum										; this should resume after the last valid file
		jsr WriteFile
	.addr DiskID
	.addr FileHeader
		beq :+
		
		jsr PrintError
		jmp SaveDiskFiles
		
:
		lda FileNum
FileNumCMP:
		cmp #$0b										; check if dump all done
		beq FinishDump									; end loop
		
		inc FileNum										; update file number
		ldx #$08
		inc FileHeader,x								; update file name
		ldx #$0C
		lda FileHeader,x								; get size
		ldx #$0A
		adc FileHeader,x
		sta FileHeader,x								; update start addr
		ldx #$0F
		sta FileHeader,x								; update start addr
		bne SaveDiskFiles								; [unconditional branch]
		
FinishDump:
		lda Mode										; go to next mode on successful write
		adc #$02										; [carry already set]
		sta Mode
		
EnableNMI:
		bit PPU_STATUS									; in case this was called with the vblank flag set
:
		bit PPU_STATUS									; wait for vblank
		bpl :-
		lda PPU_CTRL_MIRROR								; enable NMI
		ora #%10000000
		sta PPU_CTRL_MIRROR								; write to mirror first for thread safety
		sta PPU_CTRL
		rts

VINTWait_Safe:
		bit PPU_STATUS
		jsr VINTWait
		cli
		rts

; Print the error message and wait for an inserted disk before retrying
PrintError:
		jsr NumToChars
		stx ErrorNum
		sty ErrorNum+1
		vram_addr_string $2000, 22, 12, ErrorMsg, ErrorMsgLength
		vram_addr_string $2000, 22+ErrorMsgLength, 12, ErrorNum, ErrorNumLength
		lda #$01										; queue VRAM transfer for next NMI
		sta NeedDraw
		jsr EnableNMI									; but enable NMI first
		jsr WaitForNMI
		
SideError:
		lda FDS_DRIVE_STATUS
		and #$01
		beq SideError									; wait until disk is ejected

Insert:
		lda FDS_DRIVE_STATUS
		and #$01
		bne Insert										; wait until disk is inserted
		
		vram_addr_string $2000, 22, 12, BlankMsg, BlankMsgLength		; clear error message
		lda #$01										; queue VRAM transfer for next NMI
		sta NeedDraw
		jmp WaitForNMI

InitFileHeader:
		ldx #$10
@loop:
		lda FileHeaderR,x
		sta FileHeader,x
		dex
		bpl @loop
		lda #$04
		sta FileNum
		rts

LoadDiskFiles:
		jsr VINTWait_Safe								; disable NMIs
		jsr LoadFiles
	.addr DiskID
	.addr FileList
		beq :+
		
@WrongCount:
		jsr PrintError
		jmp LoadDiskFiles
		
:
		ldx DumpMode
		tya												; check loaded file count
		cmp FileCounts,x
		beq :+
		lda #$40
		bne @WrongCount									; [unconditional branch]
:
		inc Mode
		jmp EnableNMI

DiskID:
	.byte $00 ; manufacturer
	.byte "TUR " ; game ID, normal disk
	.byte $00 ; game version
	.byte $00 ; side
	.byte $00 ; disk
	.byte $00 ; disk type
	.byte $00 ; unknown

FileHeaderR:
	.byte 4
	.byte "ASCIITF0"
	.word __FILE4_DAT_RUN__
	.word __FILE4_DAT_SIZE__
	.byte 0 ; PRG
	.word __FILE4_DAT_RUN__
	.byte $00

FileSizes:
	.hibytes DATA_SIZE, __FILE4_DAT_SIZE__

MaxFileNums:
	.byte $04, $0b

FileList:
	.byte $04, $ff

FileCounts:
	.byte $01, $08

; Display a success message
Success:
		vram_addr_string $2000, 22, 12, SuccessMsg, SuccessMsgLength
		inc Mode										; next mode
		lda #$01										; queue VRAM transfer for next NMI
		sta NeedDraw
		rts

; Once the dump is done, stay in this state forever
DoNothing:
		rts

; String data
Strings:
	define_string SaveMsg, "Save"
	define_string LoadMsg, "Load"
	define_string WriteProtectON, "ON "
	define_string WriteProtectOFF, "OFF"
	define_string SavePrepMsg, " Dumping... "
	define_string LoadPrepMsg, " Loading... "
	define_string BlankMsg, "              "
	define_string ErrorMsg, "Err. "
	define_string ErrorNum, "00"
	define_string SuccessMsg, "OK!"

; VRAM transfer structure
BGData:

; Just write to all 16 entries so PPUADDR safely leaves the palette RAM region
; PPUADDR ends at $3F20 before the next write (avoids rare palette corruption)
; (palette entries will never be changed anyway, so we might as well set them all)
Palettes:
	.dbyt $3f00
	encode_length INC1, COPY, PaletteDataSize

.proc PaletteData
	.repeat 8
	.byte $0f, $00, $10, $20
	.endrepeat
.endproc
PaletteDataSize = .sizeof(PaletteData)

TextData:
	vram_addr $2000, 6, 4
	encode_string INC1, COPY, "FDS-TurboFile-Dumper"

	vram_addr $2000, 4, 6
	encode_string INC1, COPY, "Select = Toggle Save/Load"
	
	vram_addr $2000, 10, 12
	encode_string INC1, COPY, "\x1C/\x1D = Mode:"
	vram_addr $2000, 9, 15
	encode_string INC1, COPY, "Fast - 1 File"
	vram_addr $2000, 9, 17
	encode_string INC1, COPY, "Slow - 8 Files"
	
	vram_addr $2000, 11, 23
	encode_string INC1, COPY, "Disk Save"
	vram_addr $2000, 5, 25
	encode_string INC1, COPY, "TF write protect = ON"
	
	encode_terminator

