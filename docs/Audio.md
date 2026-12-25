# Audio management

SDL3 audio uses streams rather than SDL2's device queue API. An audio
stream can convert PCM samples without opening hardware, feed a playback
device, or receive samples from a recording device. The library provides
`SDL3.Audio`, re-exported by `SDL3`, and generated raw FFI wrappers.

## PCM formats and specifications

Resolve a sample format using `audioFormat`. Portable selectors support
unsigned and signed 8-bit PCM, 16-bit and 32-bit signed PCM, and 32-bit
floating-point PCM, with explicit little-endian, big-endian and
native-endian selectors where applicable. Queried native format codes
are preserved. `AudioSpec` specifies the format, interleaved channel
count and frequency in Hz.

```idris
format <- audioFormat PCM_S16
let spec = MkAudioSpec format 2 48000
```

The managed creation and format-setting APIs reject unknown formats,
channel counts outside 1 through 8, and rates outside the positive native
int range. SDL may reject additional unsupported configurations.
`audioFrameBytes` computes the size of a complete interleaved PCM frame.

## Discovery and device ownership

- `getAudioDrivers` enumerates compiled backends before initialization.
- `getCurrentAudioDriver` requires an active audio subsystem.
- `getAudioDevices Playback` and `getAudioDevices Recording` list
  physical device IDs. These are the same identifier type used in
  audio device events. IDs may become stale after hotplug.
- `getAudioDeviceName` and `getAudioDeviceInfo` query device metadata.
  Default targets resolve using SDL's native constants, not fixed values.
- `withAudioDevice` opens a logical device using SDL's preferences.
  `withBoundAudioStream` creates and binds a child stream using the
  application's PCM specification. Nest these scopes to mix multiple
  playback streams or receive recording data through multiple streams.
- `withAudioDeviceStream` opens a device and stream together. It starts
  paused and is destroyed as one owned resource.

A logical device may be paused, resumed or given a gain. A stream bound
to a device exposes equivalent controls without creating an independently
owned device handle. Pausing a logical device pauses all its streams.
Use `getOpenedAudioDeviceInfo` or `getAudioStreamDeviceInfo` to inspect
the negotiated native format and buffer size in sample frames.

## Conversion and buffers

`withAudioStream source destination` creates an unbound conversion stream.
It does not initialize an audio backend. Conversion includes sample format,
channel count and sample rate changes. SDL performs conversion as output
is requested, not when input is queued.

```idris
convert : IO (Either SDLError Nat)
convert = do
  u8 <- audioFormat PCM_U8
  s16 <- audioFormat PCM_S16LE
  withAudioStream (MkAudioSpec u8 1 8000)
                  (MkAudioSpec s16 1 8000) $ \stream =>
    withBytes 4 $ \src => withBytes 8 $ \dst => do
      queued <- putAudioData stream src 4
      case queued of
        Left err => pure (Left err)
        Right () => do
          flushed <- flushAudioStream stream
          case flushed of
            Left err => pure (Left err)
            Right () => getAudioData stream dst 8
```

This example converts four zero-valued unsigned PCM bytes. For unsigned
8-bit PCM, silence is 128, not zero.

Both transfer functions work with the existing length-indexed
`ByteBuffer n`. A requested byte count must fit the live buffer and
SDL's signed int length. Input must consist of complete PCM frames.
Output reads return the actual number of bytes written, including zero
when nothing is available. Only those returned bytes are newly written.
SDL copies input data synchronously, so its source buffer may be
released after a successful write.

- `getAudioStreamQueued`: input bytes still queued, before conversion.
- `getAudioStreamAvailable`: output bytes currently ready to read.
- `flushAudioStream`: release pending resampler output for end-of-input.
- `clearAudioStream`: discard queued data.
- `getAudioStreamFormats`: copy both current formats.
- `setAudioStreamFormats`: change both formats of an unbound stream.
  Previously queued input retains its original format.
- `get/setAudioStreamGain`: gain, where 1 is unchanged and 0 is silence.
- `get/setAudioStreamFrequencyRatio`: speed/pitch ratio from 0.01 to 100.

For continuous streaming, flush only at a genuine end of input, not
after every chunk. SDL can retain resampler history between chunks.
The queue length is not a guarantee that physical playback is finished.

## Playback and recording

Use `withAudioDeviceStream DefaultPlayback spec` for a single playback
stream. Queue input bytes, call `resumeAudioStreamDevice`, and keep the
scope active while playback progresses. Use `DefaultRecording` to
receive PCM bytes in the specified application-side format. Resume the
device, then use `getAudioStreamAvailable` and bounded `getAudioData`
reads to consume recorded samples. No callback or background Idris
thread is necessary.

Only the application's side is specified with the convenience opening
function. SDL negotiates the hardware side automatically. The high-level
format setter deliberately rejects bound streams rather than silently
ignoring changes to their device-controlled side.

## WAV loading

`withWAV path` owns a decoded sample buffer and its metadata.
`getWAVInfo` returns the native PCM specification and logical byte
length. Use `copyWAVData` with a sufficiently large scoped buffer or
`putWAVData` to queue samples directly. The latter verifies an exact
match with the stream input format, including sample rate and channels.
A stream owns its queued copy independently of the WAV scope. Large
transfers beyond the SDL int byte-count limit are rejected.

Run the playback example with a WAV file:

```sh
pack run sdl3-audio-example /absolute/path/to/file.wav
```

The example uses a bounded wait for queue consumption and a short final
delay. It is not a sample-accurate hardware drain mechanism.

## Resource management

Audio operations on managed values use the existing main-thread
resource slots. Escaped aliases are invalidated before destruction.
An independently opened device outlives all nested bound streams.
Device-owned streams destroy their own logical device automatically.
Both device scopes retain an audio subsystem reference throughout.
Offline streams and WAV buffers require no audio subsystem reference,
but all resources block final `shutdown` while their scopes are active.

Cleanup is deterministic on returned success and structured failure.
It does not promise cleanup after arbitrary runtime exceptions or
process termination. The raw API retains SDL's own threading semantics
and must not be used to destroy resources managed by the high-level API.

## Validation and limitations

The Idris2 and C checks cover PCM conversion, resampling/channel
conversion in the Idris2 test, bounds, queued/available bytes, flush,
clear, gain, frequency ratio, WAV decoding, scoped lifetime,
and playback/recording device setup using SDL's dummy backend.
The fixture in `test/fixtures/phase4.wav` is an original four-sample
unsigned 8-bit mono PCM WAV. Dummy device tests do not require
speakers or a microphone, or assert asynchronous sample delivery times.

Live streams support deferred get/put callback notifications.
See [Callbacks.md](Callbacks.md). Immediate managed audio callbacks and
postmix hooks, channel maps, custom hardware format preferences,
application-side format changes on bound streams, direct WAV IO-stream
loading, planar formats, SDL_mixer integration, and real-device
latency and capture verification. No external dependency beyond SDL3
is introduced.

## SDL references

- https://wiki.libsdl.org/SDL3/SDL_CreateAudioStream
- https://wiki.libsdl.org/SDL3/SDL_OpenAudioDeviceStream
- https://wiki.libsdl.org/SDL3/SDL_BindAudioStreams
- https://wiki.libsdl.org/SDL3/SDL_GetAudioStreamData
- https://wiki.libsdl.org/SDL3/SDL_SetAudioStreamFormat
- https://wiki.libsdl.org/SDL3/SDL_LoadWAV
