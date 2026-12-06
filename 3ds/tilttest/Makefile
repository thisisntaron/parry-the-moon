# Builds the tilt test into a .3dsx file you can run from the Homebrew Launcher.
# Needs devkitARM and libctru (the GitHub build has both).

ifeq ($(strip $(DEVKITARM)),)
$(error "DEVKITARM is not set")
endif

include $(DEVKITARM)/3ds_rules

TARGET   := tilttest
CTRULIB  := $(DEVKITPRO)/libctru
ARCH     := -march=armv6k -mtune=mpcore -mfloat-abi=hard -mtp=soft
CFLAGS   := -g -Wall -O2 -mword-relocations -ffunction-sections $(ARCH) \
            -I$(CTRULIB)/include -D__3DS__
LDFLAGS  := -specs=3dsx.specs -g $(ARCH) -Wl,-Map,$(TARGET).map -L$(CTRULIB)/lib
LIBS     := -lctru -lm

all: $(TARGET).3dsx

$(TARGET).elf: source/main.c
	$(CC) $(CFLAGS) $< -o $@ $(LDFLAGS) $(LIBS)

$(TARGET).smdh:
	smdhtool --create "Parry Tilt Test" "Tilt readout for Parry the Moon" "Aaron" $(CTRULIB)/default_icon.png $@

$(TARGET).3dsx: $(TARGET).elf $(TARGET).smdh
	3dsxtool $(TARGET).elf $@ --smdh=$(TARGET).smdh

clean:
	rm -f $(TARGET).elf $(TARGET).3dsx $(TARGET).smdh $(TARGET).map

.PHONY: all clean
