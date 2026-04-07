# FDS Turbo File Dumper

This program dumps/rewrites the contents of a connected ASCII Turbo File (8KiB) via an FDS disk.

## Disclaimer

The author, TakuikaNinja, does not and cannot take responsibility for any data loss caused by this program. Enable the Turbo File's write protection if unsure, and use at your own risk!

## Usage

1. Connect the ASCII Turbo File (TF) to the FC's expansion port. Enabling the write protection is recommended to prevent accidental data loss.
2. Load the program. Drive emulators such as the [FDSKey](https://github.com/ClusterM/fdskey) are recommended for easy access after dumping. Physical disks will work, but dumping capabilities may be limited by write protection measures added to later disk drives.
3. A menu will appear. Use the Up/Down buttons to pick between 2 speed settings:
    1. Fast - 1x 8KiB file (recommended for drive emulators, or drives with write protections disabled)
    2. Slow - 8x 1KiB files (recommended for drives with write protections present)
4. Use the Select button to toggle between saving the TF data to disk, or loading TF data from disk. Set the TF's write protection switch as instructed.
5. Press the Start button to begin the process.
6. Keep the disk inserted until the "OK!" message appears. Note that TF data will not be overwritten if a disk error occurs during loading.
    1. Should any issues occur, an error message/code will be displayed. Make a note of the error number and reinsert the disk. The program will automatically retry from the file it failed on.

### TF Data Location(s)

The dumped TF data is located in the following disk files:

1. Fast - `ASCIITF0` contains the entire 8KiB (8192 bytes).
2. Slow - `ASCIITF0` through `ASCIITF7` contain 1KiB (1024 bytes) each.

### Error Numbers

TODO: Print messages for common errors?

Please refer to the error list on [NESdev Wiki](https://www.nesdev.org/wiki/FDS_BIOS#Error_list). The displayed error number is already in Binary-Coded Decimal (BCD) format.

Note that error 40 will be thrown during loading if the selected number of files doesn't match the number of files found on the disk (i.e. from a previous dump).

## Building

The CC65 toolchain is required to build the program: https://cc65.github.io/
A simple `make` should then work.

## Acknowledgements

- Hardware references: [NESdev Wiki](https://www.nesdev.org/wiki/Turbo_File) and [nocash](https://problemkaputt.de/everynes.htm#storageturbofile)
- `Jroatch-chr-sheet.chr` was converted from the following placeholder CHR sheet: https://www.nesdev.org/wiki/File:Jroatch-chr-sheet.chr.png
  - It contains tiles from Generitiles by Drag, Cavewoman by Sik, and Chase by shiru.
- The NESdev Wiki, Forums, and Discord have been a massive help. Kudos to everyone keeping this console generation alive!

