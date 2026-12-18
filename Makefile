# CELLULOID 86 — pure x86-64 assembly film-score synthesizer
# Build needs only GNU as + GNU ld. No libc, no runtime, no external libs.

AS       := as
LD       := ld
ASFLAGS  := --64 -Iinclude
LDFLAGS  := -z noexecstack --build-id=none -s
BUILD    := build
BIN      := $(BUILD)/celluloid86
OBJS     := $(BUILD)/main.o $(BUILD)/io.o $(BUILD)/dsp.o $(BUILD)/fx.o $(BUILD)/audio.o \
            $(BUILD)/presets.o $(BUILD)/preset_text.o $(BUILD)/font.o \
            $(BUILD)/ui.o $(BUILD)/x11.o

.PHONY: all clean check run render shots demo-reel docs-assets
all: $(BIN)

$(BUILD):
	@mkdir -p $(BUILD)

$(BUILD)/%.o: src/%.s include/celluloid.inc | $(BUILD)
	$(AS) $(ASFLAGS) -o $@ $<

$(BIN): $(OBJS)
	$(LD) $(LDFLAGS) -o $@ $(OBJS)
	@printf '  SIZE  '; size -A $(BIN) | awk '/^\.(text|rodata|data|bss)/ {printf "%s=%s ", $$1, $$2} END {print ""}'
	@ls -l $(BIN) | awk '{printf "  FILE  %s bytes\n", $$5}'

run: $(BIN)
	./$(BIN)

render: $(BIN)
	./$(BIN) --render $(BUILD)/preview.wav --preset 173 --note 60 --duration 8

check: $(BIN)
	./tests/run_checks.sh

# Regenerate documentation assets (optional; requires python3 + Pillow for shots).
shots: $(BIN)
	python3 tools/make_screenshots.py

demo-reel: $(BIN)
	python3 tools/make_demo_reel.py

docs-assets: shots demo-reel

clean:
	rm -rf $(BUILD)
