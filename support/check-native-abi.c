/* Native ABI probe used by the Bash release checker. SDL headers are not
 * required: open the exact library supplied by the caller and resolve only
 * its three fixed-width, parameterless introspection functions. */
#include <dlfcn.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef uint64_t (*Fingerprint)(void);
typedef uint32_t (*Version)(void);

static int load_symbol(void *library, const char *name, void *destination,
                       size_t size)
{
    dlerror();
    void *symbol = dlsym(library, name);
    const char *error = dlerror();
    if (error || !symbol || size != sizeof(symbol)) {
        fprintf(stderr, "Cannot resolve %s: %s\n", name,
                error ? error : "unsupported or null function pointer");
        return 0;
    }
    /* POSIX dlsym supports function pointers. Copy their representation
     * rather than casting a data pointer to a function pointer in ISO C. */
    memcpy(destination, &symbol, size);
    return 1;
}

int main(int argc, char **argv)
{
    if (argc != 5) {
        fprintf(stderr, "usage: check-native-abi LIBRARY FINGERPRINT MIN MAX\n");
        return 2;
    }

    uint64_t expected = strtoull(argv[2], NULL, 16);
    unsigned long minimum = strtoul(argv[3], NULL, 10);
    unsigned long maximum = strtoul(argv[4], NULL, 10);
    void *library = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!library) {
        fprintf(stderr, "Cannot load shim: %s\n", dlerror());
        return 1;
    }

    Fingerprint fingerprint;
    Version compiled, runtime;
    int status = 1;
    if (load_symbol(library, "idris_sdl3_shimABIFingerprint",
                    &fingerprint, sizeof(fingerprint)) &&
        load_symbol(library, "idris_sdl3_compiledVersion", &compiled,
                    sizeof(compiled)) &&
        load_symbol(library, "idris_sdl3_runtimeVersion", &runtime,
                    sizeof(runtime))) {
        uint64_t actual = fingerprint();
        uint32_t headers = compiled();
        uint32_t linked = runtime();
        if (actual != expected) {
            fprintf(stderr, "Native fingerprint mismatch: rebuild the shim\n");
        } else if (headers < minimum || linked < headers || linked >= maximum) {
            fprintf(stderr, "SDL version mismatch: headers=%" PRIu32
                    " runtime=%" PRIu32 "\n", headers, linked);
        } else {
            status = 0;
        }
    }
    if (dlclose(library) != 0) {
        fprintf(stderr, "Cannot close shim: %s\n", dlerror());
        status = 1;
    }
    return status;
}
