PREFIX ?= /usr/local
BIN = .build/release/keyboard-dim

.PHONY: build install uninstall

build:
	swift build -c release --disable-sandbox
	strip -x "$(BIN)"

install:
	@test -x "$(BIN)" || { echo "Run make first."; exit 1; }
	install -d "$(PREFIX)/bin"
	install -m 755 "$(BIN)" "$(PREFIX)/bin/keyboard-dim"

uninstall:
	rm -f "$(PREFIX)/bin/keyboard-dim"
