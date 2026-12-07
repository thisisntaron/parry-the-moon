# Builds Parry the Moon into a .3dsx file you can run from the Homebrew Launcher.
# Needs devkitARM, libctru, citro2d and citro3d (the GitHub build has them).

ifeq ($(strip $(DEVKITARM)),)
$(error "DEVKITARM is not set")
endif

include $(DEVKITARM)/3ds_rules

TARGET   := parry
CTRULIB  := $(DEVKITPRO)/libctru
ARCH     := -march=armv6k -mtune=mpcore -mfloat-abi=hard -mtp=soft
CFLAGS   := -g -Wall -O2 -mword-relocations -ffunction-sections $(ARCH) \
            -I$(CTRULIB)/include -Isource -D__3DS__ -std=gnu11
LDFLAGS  := -specs=3dsx.specs -g $(ARCH) -Wl,-Map,$(TARGET).map -L$(CTRULIB)/lib
LIBS     := -lcitro2d -lcitro3d -lctru -lm

all: $(TARGET).3dsx

# The art: tex3ds turns the png files in the repo's art folder into one sprites.t3x file,
# which goes inside the .3dsx as its romfs.
romfs/gfx/sprites.t3x: gfx/sprites.t3s $(wildcard ../../art/*.png)
	mkdir -p romfs/gfx
	tex3ds -i gfx/sprites.t3s -o $@

$(TARGET).elf: source/main.c source/game.c source/game.h
	$(CC) $(CFLAGS) source/main.c source/game.c -o $@ $(LDFLAGS) $(LIBS)

$(TARGET).smdh:
	smdhtool --create "Parry the Moon" "Launch, then parry everything" "Aaron" $(CTRULIB)/default_icon.png $@

$(TARGET).3dsx: $(TARGET).elf $(TARGET).smdh romfs/gfx/sprites.t3x
	3dsxtool $(TARGET).elf $@ --smdh=$(TARGET).smdh --romfs=romfs

clean:
	rm -rf $(TARGET).elf $(TARGET).3dsx $(TARGET).smdh $(TARGET).map romfs

.PHONY: all clean
