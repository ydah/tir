APP := build/tir.app
DEST ?= $(HOME)/Library/Input Methods
SIGN_ID ?= -
SWIFT_FLAGS ?=

.PHONY: build install test

test:
	swift test $(SWIFT_FLAGS)

build:
	swift build $(SWIFT_FLAGS) -c release
	plutil -lint App/Info.plist
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS"
	cp App/Info.plist "$(APP)/Contents/"
	cp -R App/Resources "$(APP)/Contents/"
	if test -f Data/dictionary.bin; then cp Data/dictionary.bin "$(APP)/Contents/Resources/"; fi
	if test -f Data/dictionary.bin && test -f Data/mozc/LICENSE; then cp Data/mozc/LICENSE Data/mozc/README.txt "$(APP)/Contents/Resources/"; fi
	cp .build/release/tir .build/release/tir-assist "$(APP)/Contents/MacOS/"
	codesign --force --sign "$(SIGN_ID)" "$(APP)/Contents/MacOS/tir-assist"
	codesign --force --sign "$(SIGN_ID)" "$(APP)"
	codesign --verify --deep --strict "$(APP)"

install: build
	mkdir -p "$(DEST)"
	@set -eu; \
	target="$(DEST)/tir.app"; \
	if test -e "$$target" && ! test "$$(plutil -extract CFBundleIdentifier raw "$$target/Contents/Info.plist")" = dev.ydah.inputmethod.tir; then \
		echo "Refusing to replace an unrelated application" >&2; exit 1; \
	fi; \
	stage=$$(mktemp -d "$(DEST)/.tir.XXXXXX"); \
	ditto "$(APP)" "$$stage/tir.app"; \
	codesign --verify --deep --strict "$$stage/tir.app"; \
	if test -d "$$target"; then mv "$$target" "$$stage/previous"; fi; \
	if ! mv "$$stage/tir.app" "$$target"; then \
		if test -d "$$stage/previous"; then mv "$$stage/previous" "$$target"; fi; exit 1; \
	fi; \
	rm -rf "$$stage"; \
	if test "$(DEST)" = "$(HOME)/Library/Input Methods"; then \
		pkill -U "$$(id -u)" -f "^$$target/Contents/MacOS/tir( |$$)" || test $$? = 1; \
	fi

.PHONY: goal
goal: test build
	Bench/goal.sh
