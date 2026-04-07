; ASCII Turbo File access routines
; by TakuikaNinja

; Reset address to $0000
TurboFile_ResetAddress:
		lda #$00
		sta JOY1
		lda #$02
		sta JOY1
		rts

; Read a bit (and write the unchanged value back)
; Returns: A bit 0 = data
TurboFile_ReadBit:
		lda JOY2
		lsr a
		lsr a											; [fall through to write routine]

; Write a new bit
; Parameter: A bit 0 = data
TurboFile_WriteBit:
		and #1
		ora #%00000110									; clock high
		sta JOY1
		and #%00000011									; clock low
		sta JOY1
		rts

; Read a byte
; Returns: TurboFile_Data, A = data
TurboFile_ReadByte:
		lda #%10000000									; ring counter
		sta TurboFile_Data
@loop:
		jsr TurboFile_ReadBit
		lsr a
		ror TurboFile_Data
		bcc @loop
		lda TurboFile_Data
		rts
		
; Write a byte
; Parameter: A = data
; Clobbers: TurboFile_Data, A, X
TurboFile_WriteByte:
		sta TurboFile_Data
		ldx #$08
@loop:
		lsr TurboFile_Data
		rol a
		jsr TurboFile_WriteBit
		dex
		bne @loop
		rts
		
