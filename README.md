# TashMachine

## Elevator Pitch

It's a behavioral clone of the Integrated Woz Machine, the ASIC that acts as the floppy controller in the Mac (and the Apple IIgs and IIc+, maybe others?), written in Verilog and sized to fit in an Atmel/Microchip ATF1508 CPLD.


## Project Status

Early days.  Much testing (and probably debugging) remains to be done.  It can boot a Macintosh Plus and do some basic disk reads and writes to a Floppy Emu, but this only tests the asynchronous/latch mode of the IWM at 8 MHz, and the chip has many other combinations of mode settings that remain to be proven.

This is my first major project in HDL.  Constructive criticism is welcome, but please be gentle.  :)


## Building

This project is built using Quartus II 13.0.1 Build 232 06/12/2013 SJ Web Edition, the output of which is converted from POF to JED for use in the ATF1508 using Microchip's POF2JED utility.  Other build environments have not been tested.
