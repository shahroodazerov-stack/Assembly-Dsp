# CELLULOID 86 v3 — pure x86-64 assembly film-score synthesizer
# Runtime has zero libc and zero external libraries (raw Linux syscalls only).
# Build uses GNU as + GNU ld + build-time Golden CM encoder + Python 3 stdlib packer.

AS       := as
LD       := ld
CC       := gcc
ASFLAGS  := --64 -Iinclude
LDFLAGS  := -z noexecstack --build-id=none -s
BUILD    := build
BIN      := $(BUILD)/celluloid86
RAW_BIN  := $(BUILD)/celluloid86.raw
CLAP     := $(BUILD)/celluloid86.clap
PACK_CM  := $(BUILD)/pack_cm
OBJS     := $(BUILD)/main.o $(BUILD)/io.o $(BUILD)/dsp.o $(BUILD)/fx.o $(BUILD)/audio.o \
            $(BUILD)/presets.o $(BUILD)/preset_text.o $(BUILD)/font.o \
            $(BUILD)/ui.o $(BUILD)/x11.o $(BUILD)/perform.o $(BUILD)/drums.o $(BUILD)/layer.o $(BUILD)/idea.o $(BUILD)/loop.o $(BUILD)/metronome.o $(BUILD)/arp.o

.PHONY: all raw clap clean check run render shots demo-reel docs-assets install uninstall
all: $(BIN) $(RAW_BIN) $(CLAP)

raw: $(RAW_BIN)

clap: $(CLAP)

$(BUILD):
	@mkdir -p $(BUILD)

$(BUILD)/%.o: src/%.s include/celluloid.inc | $(BUILD)
	$(AS) $(ASFLAGS) -o $@ $<

$(PACK_CM): tools/pack_cm.c | $(BUILD)
	$(CC) -O3 -fno-fast-math -ffp-contract=off -o $@ $< -lm

$(RAW_BIN): $(OBJS)
	$(LD) $(LDFLAGS) -o $@ $(OBJS)
	@printf '  RAW   '; size -A $(RAW_BIN) | awk '/^\.(text|rodata|data|bss)/ {printf "%s=%s ", $$1, $$2} END {print ""}'

# Each plugin instance runs a private copy of this image, so only clap_entry may need relocation (checked by tests/clap_test.py).
# The plugin draws its window with the program's own files, assembled once more without the parts a music program has itself.
CLAP_OBJS := $(filter-out $(BUILD)/ui.o $(BUILD)/x11.o,$(OBJS)) $(BUILD)/clap.o $(BUILD)/clap_ui.o $(BUILD)/clap_draw.o

$(BUILD)/clap_draw.o: src/ui.s include/celluloid.inc | $(BUILD)
	$(AS) $(ASFLAGS) --defsym PLUG=1 -o $@ $<

$(BUILD)/clap_ui.o: src/x11.s

$(CLAP): $(CLAP_OBJS) src/clap.map
	$(LD) -shared -z noexecstack -z max-page-size=4096 --build-id=none -s --version-script=src/clap.map -o $@ $(CLAP_OBJS)

$(BIN): $(OBJS) $(PACK_CM) src/stage0.s src/loader.s tools/pack.py
	python3 tools/pack.py $@

run: $(RAW_BIN)
	./$(RAW_BIN)

# The program (the unpacked one, which opens at once), its entry in the applications menu, and the plugin.
PREFIX   ?= $(HOME)/.local
CLAPDIR  ?= $(HOME)/.clap
APP      := $(PREFIX)/bin/celluloid86
DESKTOP  := $(PREFIX)/share/applications/celluloid86.desktop
ICON     := $(PREFIX)/share/icons/hicolor/scalable/apps/celluloid86.svg

install: $(RAW_BIN) $(CLAP)
	install -Dm755 $(RAW_BIN) "$(DESTDIR)$(APP)"
	install -Dm755 $(CLAP) "$(DESTDIR)$(CLAPDIR)/celluloid86.clap"
	install -Dm644 assets/celluloid86.svg "$(DESTDIR)$(ICON)"
	install -d "$(DESTDIR)$(PREFIX)/share/applications"
	printf '%s\n' '[Desktop Entry]' Type=Application 'Name=Celluloid 86' 'Comment=Film score synthesizer' \
	  'Exec="$(APP)" --ui' 'Icon=$(ICON)' 'Categories=AudioVideo;Audio;Midi;' \
	  StartupWMClass=Celluloid86 >"$(DESTDIR)$(DESKTOP)"

uninstall:
	rm -f "$(DESTDIR)$(APP)" "$(DESTDIR)$(CLAPDIR)/celluloid86.clap" "$(DESTDIR)$(ICON)" "$(DESTDIR)$(DESKTOP)"

render: $(BIN)
	./$(BIN) --render $(BUILD)/preview.wav --preset 173 --note 60 --duration 8

check: $(BIN)
	./tests/run_checks.sh

# Regenerate documentation assets (Python 3 standard library only).
shots: $(BIN)
	python3 tools/make_screenshots.py

demo-reel: $(BIN)
	python3 tools/make_demo_reel.py

docs-assets: shots demo-reel

clean:
	rm -rf $(BUILD)
