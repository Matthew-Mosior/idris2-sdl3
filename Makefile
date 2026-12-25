PACK ?= pack

.PHONY: all native build test profile clean verify check-mocks check-sanitizers check-tools native-check check-examples release-check
all: build

native:
	$(MAKE) -C support

build: native
	$(PACK) build sdl3.ipkg

test: native
	$(MAKE) -C support test
	scripts/run-with-timeout.sh 900 $(PACK) run sdl3-test

profile: native
	$(PACK) run sdl3-profile

verify:
	scripts/check-source.sh

check-mocks:
	CC="$(CC)" scripts/check-native-mocks.sh

check-sanitizers:
	CC="$(CC)" scripts/check-native-mocks.sh --sanitize

check-tools:
	CC="$(CC)" scripts/check-tools.sh

native-check:
	$(MAKE) -C support verify-native

check-examples:
	PACK="$(PACK)" scripts/check-examples.sh

release-check:
	$(MAKE) verify
	$(MAKE) check-mocks
	$(MAKE) check-sanitizers
	$(MAKE) check-tools
	$(MAKE) native-check
	$(MAKE) test
	$(MAKE) check-examples

clean:
	$(MAKE) -C support clean
	rm -rf build test/build profile/build
