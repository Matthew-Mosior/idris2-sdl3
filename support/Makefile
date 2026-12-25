TARGET = sdl3-idris
SDL_MIN_VERSION ?= 3.4.0
PKG_CONFIG ?= pkg-config

CC ?= cc
CFLAGS ?= -O3 -Wall -Wextra -Wpedantic
CPPFLAGS += $(shell $(PKG_CONFIG) --cflags sdl3 2>/dev/null)
LDLIBS += $(shell $(PKG_CONFIG) --libs sdl3 2>/dev/null)
LDFLAGS ?=
UNAME := $(shell uname -s)

ifeq ($(UNAME),Darwin)
EXT = dylib
SHARED = -dynamiclib -Wl,-install_name,@rpath/lib$(TARGET).dylib
TEST_SHARED = -dynamiclib
else
EXT = so
SHARED = -shared -Wl,-soname,lib$(TARGET).so
TEST_SHARED = -shared
CFLAGS += -fPIC
endif

LIB = lib$(TARGET).$(EXT)
LIBDIR ?= ../lib

.PHONY: all check-version install clean test FORCE verify-native test-callbacks test-threads test-async test-platform test-remaining
all: $(LIB)

check-version:
	@$(PKG_CONFIG) --atleast-version=$(SDL_MIN_VERSION) sdl3 || { echo "SDL3 >= $(SDL_MIN_VERSION) development files required (pkg-config sdl3)" >&2; exit 1; }
	@version=$$($(PKG_CONFIG) --modversion sdl3) && case "$$version" in 3.*) echo "Using SDL $$version";; *) echo "SDL major version 3 required" >&2; exit 1;; esac

# Rebuild when the effective compiler, flags or discovered SDL changes.
.native-config: FORCE | check-version
	@set -e; tmp=$@.$$$$; trap 'rm -f "$$tmp"' EXIT HUP INT TERM; \
	  printf '%s\n' "$(CC)" "$(CPPFLAGS)" "$(CFLAGS)" "$(LDFLAGS)" "$(LDLIBS)" "$(SHARED)" "$$($(PKG_CONFIG) --modversion sdl3)" > "$$tmp"; \
	  if ! cmp -s "$$tmp" "$@"; then mv "$$tmp" "$@"; fi

FORCE:

$(LIB): sdl3-idris.c sdl3-idris.h .native-config
	@set -e; tmp=$@.$$$$; trap 'rm -f "$$tmp"' EXIT HUP INT TERM; \
	  $(CC) $(CPPFLAGS) $(CFLAGS) -std=c11 $(SHARED) $(LDFLAGS) -o "$$tmp" sdl3-idris.c $(LDLIBS); \
	  mv "$$tmp" "$@"

verify-native: $(LIB)
	CC="$(CC)" ../scripts/check-native-abi.sh "$(LIB)"

install: all
	install -d "$(LIBDIR)"
	@set -e; tmp="$(LIBDIR)/$(LIB).$$$$"; trap 'rm -f "$$tmp"' EXIT HUP INT TERM; install -m 755 "$(LIB)" "$$tmp"; mv "$$tmp" "$(LIBDIR)/$(LIB)"

test-shared-fixture.$(EXT): test-shared-fixture.c
	$(CC) $(CFLAGS) -std=c11 $(TEST_SHARED) $(LDFLAGS) -o $@ $<

test-native: test.c sdl3-idris.c sdl3-idris.h test-shared-fixture.$(EXT) .native-config
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c11 $(LDFLAGS) -o $@ test.c sdl3-idris.c $(LDLIBS)

test: test-native
	../scripts/run-with-timeout.sh 180 ./test-native

# Standalone concurrency fixture for the generated bridge, with mock SDL APIs.
test-callback-bridge: test-callback-bridge.c ../scripts/callback-bridge.c
	$(CC) $(CFLAGS) -std=c11 -pthread $(LDFLAGS) -o $@ test-callback-bridge.c

test-callbacks: test-callback-bridge
	./test-callback-bridge

# Standalone native thread bridge fixture, independent of the SDL installation.
test-thread-bridge: test-thread-bridge.c ../scripts/thread-bridge.c
	$(CC) $(CFLAGS) -std=c11 -pthread $(LDFLAGS) -o $@ test-thread-bridge.c

test-threads: test-thread-bridge
	./test-thread-bridge

# Standalone deferred mock async I/O fixture.
test-async-bridge: test-async-bridge.c ../scripts/async-bridge.c
	$(CC) $(CFLAGS) -std=c11 $(LDFLAGS) -o $@ test-async-bridge.c

test-async: test-async-bridge
	./test-async-bridge

# Standalone platform fixture, without access to system UI services.
test-platform-bridge: test-platform-bridge.c ../scripts/platform-bridge.c
	$(CC) $(CFLAGS) -std=c11 $(LDFLAGS) -o $@ test-platform-bridge.c

test-platform: test-platform-bridge
	./test-platform-bridge

# Standalone camera, environment, process and native symbol fixture.
test-remaining-bridge: test-remaining-bridge.c ../scripts/remaining-bridge.c
	$(CC) $(CFLAGS) -std=c11 $(LDFLAGS) -o $@ test-remaining-bridge.c

test-remaining: test-remaining-bridge
	./test-remaining-bridge

clean:
	rm -f .native-config lib$(TARGET).so lib$(TARGET).dylib test-native test-callback-bridge test-thread-bridge test-async-bridge test-platform-bridge test-remaining-bridge test-shared-fixture.so test-shared-fixture.dylib
	rm -f ../lib/lib$(TARGET).so ../lib/lib$(TARGET).dylib
