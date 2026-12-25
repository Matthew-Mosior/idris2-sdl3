module SDL3.Audio

import SDL3.App
import SDL3.Error
import SDL3.Init
import SDL3.Memory
import SDL3.Raw
import SDL3.Internal.Memory
import SDL3.Internal.Resource
import SDL3.Internal.Device
import SDL3.Internal.Video
import public SDL3.Events.Types

%default total

||| Supported PCM sample representations, including native-endian forms.
|||
public export
data PCMFormat = PCM_U8 | PCM_S8 | PCM_S16LE | PCM_S16BE
               | PCM_S32LE | PCM_S32BE | PCM_F32LE | PCM_F32BE
               | PCM_S16 | PCM_S32 | PCM_F32

||| A native audio format code. Unknown codes are retained on queries.
|||
public export
record AudioFormat where
  constructor MkAudioFormat
  code : Bits32

public export
Eq AudioFormat where
  x == y = x.code == y.code

||| Resolves a portable PCM selector against the native SDL headers.
|||
export
audioFormat : PCMFormat -> IO AudioFormat
audioFormat format = MkAudioFormat <$> primIO (prim__audioFormat (case format of
  PCM_U8 => 0
  PCM_S8 => 1
  PCM_S16LE => 2
  PCM_S16BE => 3
  PCM_S32LE => 4
  PCM_S32BE => 5
  PCM_F32LE => 6
  PCM_F32BE => 7
  PCM_S16 => 8
  PCM_S32 => 9
  PCM_F32 => 10))

||| PCM sample format, channel count and sample rate in Hz.
|||
public export
record AudioSpec where
  constructor MkAudioSpec
  format : AudioFormat
  channels : Nat
  frequency : Nat

public export
Eq AudioSpec where
  x == y = x.format == y.format && x.channels == y.channels && x.frequency == y.frequency

||| Computes the byte size of one complete interleaved PCM frame.
|||
export
audioFrameBytes : AudioSpec -> IO (Either SDLError Nat)
audioFrameBytes spec = do
  bytes <- primIO (prim__audioFormatBytes spec.format.code)
  if bytes == 0 || spec.channels == 0 || spec.channels > 8 ||
     spec.frequency == 0 || spec.frequency > 2147483647
     then pure (Left (MkSDLError "audio specification" "Unsupported PCM format, channels or sample rate"))
     else pure (Right (cast bytes * spec.channels))

||| Selects the direction of physical audio device enumeration.
|||
public export
data AudioDirection = Playback | Recording

||| Selects a system default or an enumerated physical audio device.
|||
public export
data AudioTarget = DefaultPlayback | DefaultRecording | PhysicalAudioDevice AudioDeviceID

||| Device PCM format and native buffer size in sample frames.
|||
public export
record AudioDeviceInfo where
  constructor MkAudioDeviceInfo
  spec : AudioSpec
  sampleFrames : Nat

||| Both input and output PCM specifications of a stream.
|||
public export
record AudioStreamFormats where
  constructor MkAudioStreamFormats
  source : AudioSpec
  destination : AudioSpec

||| An owned logical audio device, invalidated on scope exit.
|||
export
data AudioDeviceHandle : Type where
  MkAudioDeviceHandle : Resource Bits32 -> AudioDeviceHandle

||| A scoped native audio stream, optionally bound to an audio device.
|||
export
data AudioStream : Type where
  MkAudioStream : Resource AnyPtr -> AudioStream

||| An owned decoded WAV sample buffer and its native PCM specification.
|||
export
data WAVData : Type where
  MkWAVData : Resource AnyPtr -> WAVData

||| Resolves the native device selector without hardcoding SDL constants.
|||
targetID : AudioTarget -> IO Bits32
targetID DefaultPlayback = primIO (prim__defaultAudioDevice 0)
targetID DefaultRecording = primIO (prim__defaultAudioDevice 1)
targetID (PhysicalAudioDevice (MkAudioDeviceID id)) = pure id

||| Copies all compiled audio driver names, even before audio initialization.
|||
export
getAudioDrivers : IO (Either SDLError (List String))
getAudioDrivers = do
  main <- requireMainThread "SDL_GetNumAudioDrivers"
  case main of
    Left err => pure (Left err)
    Right () => do
      count <- checkedCount "SDL_GetNumAudioDrivers" prim__audioDriverCount
      case count of
        Left err => pure (Left err)
        Right n => drivers n 0
  where
    drivers : Nat -> Bits32 -> IO (Either SDLError (List String))
    drivers Z _ = pure (Right [])
    drivers (S n) i = do
      name <- checkedString "SDL_GetAudioDriver" (prim__audioDriverName i)
      case name of
        Left err => pure (Left err)
        Right value => map (map (value ::)) (drivers n (i + 1))

||| Copies the active audio driver name while audio is initialized.
|||
export
getCurrentAudioDriver : IO (Either SDLError String)
getCurrentAudioDriver = withDeviceCheck SDL3.Init.Audio "SDL_GetCurrentAudioDriver" $
  checkedString "SDL_GetCurrentAudioDriver" prim__currentAudioDriver

||| Enumerates physical playback or recording devices.
|||
export
getAudioDevices : AudioDirection -> IO (Either SDLError (List AudioDeviceID))
getAudioDevices direction = withDeviceCheck SDL3.Init.Audio "SDL_GetAudioDevices" $
  deviceList "SDL_GetAudioDevices" (prim__audioDeviceList (case direction of
    Playback => 0
    Recording => 1))
    prim__audioDeviceCount prim__audioDeviceAt (MkAudioDeviceID . cast)

||| Copies a physical or default audio device name.
|||
export
getAudioDeviceName : AudioTarget -> IO (Either SDLError String)
getAudioDeviceName target = withDeviceCheck SDL3.Init.Audio "SDL_GetAudioDeviceName" $ do
  id <- targetID target
  checkedString "SDL_GetAudioDeviceName" (prim__audioDeviceName id)

||| Reads a PCM specification from three consecutive native snapshot fields.
|||
readSpec : AnyPtr -> Bits32 -> IO AudioSpec
readSpec ptr i = do
  format <- primIO (prim__snapshotInt ptr i)
  channels <- primIO (prim__snapshotInt ptr (i + 1))
  frequency <- primIO (prim__snapshotInt ptr (i + 2))
  pure (MkAudioSpec (MkAudioFormat (cast format)) (cast channels) (cast frequency))

||| Reads a copied device format and its preferred sample frame count.
|||
deviceInfo : Bits32 -> IO (Either SDLError AudioDeviceInfo)
deviceInfo id = withSnapshot "SDL_GetAudioDeviceFormat" (prim__audioDeviceFormat id) $ \p => do
  spec <- readSpec p 0
  frames <- primIO (prim__snapshotInt p 3)
  pure (MkAudioDeviceInfo spec (cast frames))

||| Queries a physical or default audio device.
|||
export
getAudioDeviceInfo : AudioTarget -> IO (Either SDLError AudioDeviceInfo)
getAudioDeviceInfo target = withDeviceCheck SDL3.Init.Audio "SDL_GetAudioDeviceFormat" $
  targetID target >>= deviceInfo

||| Opens an independent logical device with SDL's default preferences.
||| It remains open until all nested stream scopes have returned.
|||
export
withAudioDevice : AudioTarget -> (AudioDeviceHandle -> IO (Either SDLError a)) -> IO (Either SDLError a)
withAudioDevice target action = withSDL [SDL3.Init.Audio] $ do
  id <- targetID target
  withResource (checkedId "SDL_OpenAudioDevice" (\x => x) (prim__openAudioDevice id))
    (primIO . prim__closeAudioDevice) (action . MkAudioDeviceHandle)

||| Queries the negotiated format of a logical audio device.
|||
export
getOpenedAudioDeviceInfo : AudioDeviceHandle -> IO (Either SDLError AudioDeviceInfo)
getOpenedAudioDeviceInfo (MkAudioDeviceHandle resource) =
  useResource "SDL_GetAudioDeviceFormat" resource deviceInfo

||| Validates the PCM specification before narrowing integers for the FFI.
|||
withSpec : AudioSpec -> (Bits32 -> Bits32 -> Bits32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSpec spec action = do
  valid <- audioFrameBytes spec
  case valid of
    Left err => pure (Left err)
    Right _ => action spec.format.code (cast spec.channels) (cast spec.frequency)

||| Acquires an unbound stream for offline conversion without opening hardware.
|||
export
withAudioStream : AudioSpec -> AudioSpec -> (AudioStream -> IO (Either SDLError a)) -> IO (Either SDLError a)
withAudioStream source destination action =
  withResource
    (withSpec source $ \sf, sc, sr => withSpec destination $ \df, dc, dr =>
      openNative "SDL_CreateAudioStream" (prim__createAudioStream sf sc sr df dc dr))
    (primIO . prim__destroyAudioStream) (action . MkAudioStream)

||| Opens a paused playback or recording stream which owns its logical device.
||| The specification describes the application's side of the stream.
|||
export
withAudioDeviceStream : AudioTarget -> AudioSpec -> (AudioStream -> IO (Either SDLError a)) -> IO (Either SDLError a)
withAudioDeviceStream target spec action = withSDL [SDL3.Init.Audio] $ do
  id <- targetID target
  withResource
    (withSpec spec $ \f, c, r =>
      openNative "SDL_OpenAudioDeviceStream" (prim__openAudioDeviceStream id f c r))
    (primIO . prim__destroyAudioStream) (action . MkAudioStream)

||| Creates a stream bound to an existing logical device.
||| The device must outlive this nested scope and may have several streams.
|||
export
withBoundAudioStream : AudioDeviceHandle -> AudioSpec -> (AudioStream -> IO (Either SDLError a)) -> IO (Either SDLError a)
withBoundAudioStream (MkAudioDeviceHandle resource) spec action =
  useResource "SDL_BindAudioStream" resource $ \id =>
    withAudioStream spec spec $ \stream@(MkAudioStream sr) => do
      bound <- useResource "SDL_BindAudioStream" sr $ \p =>
        check "SDL_BindAudioStream" (prim__bindAudioStream id p)
      case bound of
        Left err => pure (Left err)
        Right () => action stream

||| Runs a native operation against the logical device associated with a live stream.
|||
withStreamDevice : String -> AudioStream -> (Bits32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
withStreamDevice op (MkAudioStream resource) action = useResource op resource $ \p => do
  id <- primIO (prim__audioStreamDevice p)
  if id == 0 then pure (Left (MkSDLError op "Stream is not bound to an audio device"))
             else action id

||| Copies the current source and destination PCM formats.
|||
export
getAudioStreamFormats : AudioStream -> IO (Either SDLError AudioStreamFormats)
getAudioStreamFormats (MkAudioStream resource) = useResource "SDL_GetAudioStreamFormat" resource $ \p =>
  withSnapshot "SDL_GetAudioStreamFormat" (prim__audioStreamFormats p) $ \s => do
    source <- readSpec s 0
    destination <- readSpec s 3
    pure (MkAudioStreamFormats source destination)

||| Changes both formats of an unbound conversion stream.
||| SDL preserves already queued input in its original format.
|||
export
setAudioStreamFormats : AudioStream -> AudioSpec -> AudioSpec -> IO (Either SDLError ())
setAudioStreamFormats (MkAudioStream resource) source destination =
  useResource "SDL_SetAudioStreamFormat" resource $ \p => do
    device <- primIO (prim__audioStreamDevice p)
    if device /= 0 then pure (Left (MkSDLError "SDL_SetAudioStreamFormat" "Cannot change both formats of a bound stream"))
       else withSpec source $ \sf, sc, sr => withSpec destination $ \df, dc, dr =>
         check "SDL_SetAudioStreamFormat" (prim__setAudioStreamFormats p sf sc sr df dc dr)

||| Checks that a requested transfer fits both the buffer and SDL's int length.
|||
withTransfer : String -> (n : Nat) -> Nat -> (Bits32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
withTransfer op capacity count action =
  if count > capacity || count > 2147483647
     then pure (Left (MkSDLError op "Transfer exceeds buffer capacity or native int"))
     else action (cast count)

||| Copies the first count bytes from a live buffer into the stream.
||| Input must consist of whole PCM frames in the current source format.
|||
export
putAudioData : {n : Nat} -> AudioStream -> ByteBuffer n -> Nat -> IO (Either SDLError ())
putAudioData (MkAudioStream resource) buffer count =
  useResource "SDL_PutAudioStreamData" resource $ \p =>
    unsafeWithBufferPtr "SDL_PutAudioStreamData" buffer $ \b =>
      withTransfer "SDL_PutAudioStreamData" n count $ \len =>
        check "SDL_PutAudioStreamData" (prim__putAudioStreamData p b len)

||| Copies up to count bytes into a live buffer, returning the actual byte count.
||| Zero bytes is a successful read when no converted samples are ready.
|||
export
getAudioData : {n : Nat} -> AudioStream -> ByteBuffer n -> Nat -> IO (Either SDLError Nat)
getAudioData (MkAudioStream resource) buffer count =
  useResource "SDL_GetAudioStreamData" resource $ \p =>
    unsafeWithBufferPtr "SDL_GetAudioStreamData" buffer $ \b =>
      withTransfer "SDL_GetAudioStreamData" n count $ \len =>
        checkedCount "SDL_GetAudioStreamData" (prim__getAudioStreamData p b len)

||| Loads a WAV file and releases its decoded PCM data on scope exit.
|||
export
withWAV : String -> (WAVData -> IO (Either SDLError a)) -> IO (Either SDLError a)
withWAV path action =
  if validCName path then withResource (openNative "SDL_LoadWAV" (prim__loadWAV path))
                           (primIO . prim__destroyWAV) (action . MkWAVData)
     else pure (Left (MkSDLError "SDL_LoadWAV" "Invalid WAV path"))

||| Returns the PCM specification and decoded byte length of a loaded WAV.
|||
export
getWAVInfo : WAVData -> IO (Either SDLError (AudioSpec, Nat))
getWAVInfo (MkWAVData resource) = useResource "WAV information" resource $ \p =>
  withSnapshot "WAV information" (prim__wavInfo p) $ \s => do
    spec <- readSpec s 0
    len <- primIO (prim__snapshotInt s 3)
    pure (spec, cast len)

||| Copies the WAV sample bytes into a buffer with sufficient capacity.
|||
export
copyWAVData : {n : Nat} -> WAVData -> ByteBuffer n -> IO (Either SDLError ())
copyWAVData (MkWAVData resource) buffer = useResource "copy WAV data" resource $ \p =>
  unsafeWithBufferPtr "copy WAV data" buffer $ \b =>
    let capacity : Bits64 = cast n in
    if cast capacity /= n then pure (Left (MkSDLError "copy WAV data" "Capacity exceeds native range"))
       else check "copy WAV data" (prim__copyWAV p b capacity)

||| Queues decoded WAV bytes if the stream's current source specification matches.
|||
export
putWAVData : AudioStream -> WAVData -> IO (Either SDLError ())
putWAVData (MkAudioStream stream) (MkWAVData wav) = useResource "put WAV data" stream $ \s =>
  useResource "put WAV data" wav $ \w => check "put WAV data" (prim__putWAV s w)

||| Queries queued input bytes, not converted output bytes.
|||
export
getAudioStreamQueued : AudioStream -> IO (Either SDLError Nat)
getAudioStreamQueued (MkAudioStream resource) = useResource "SDL_GetAudioStreamQueued" resource $ \p =>
  checkedCount "SDL_GetAudioStreamQueued" (prim__audioStreamQueued p)

||| Queries currently readable converted output bytes.
|||
export
getAudioStreamAvailable : AudioStream -> IO (Either SDLError Nat)
getAudioStreamAvailable (MkAudioStream resource) = useResource "SDL_GetAudioStreamAvailable" resource $ \p =>
  checkedCount "SDL_GetAudioStreamAvailable" (prim__audioStreamAvailable p)

||| Makes buffered resampler output available, without discarding queued data.
|||
export
flushAudioStream : AudioStream -> IO (Either SDLError ())
flushAudioStream (MkAudioStream resource) = useResource "SDL_FlushAudioStream" resource $ \p =>
  check "SDL_FlushAudioStream" (prim__flushAudioStream p)

||| Discards queued stream data.
|||
export
clearAudioStream : AudioStream -> IO (Either SDLError ())
clearAudioStream (MkAudioStream resource) = useResource "SDL_ClearAudioStream" resource $ \p =>
  check "SDL_ClearAudioStream" (prim__clearAudioStream p)

||| Queries the stream gain.
|||
export
getAudioStreamGain : AudioStream -> IO (Either SDLError Double)
getAudioStreamGain (MkAudioStream resource) = useResource "SDL_GetAudioStreamGain" resource $ \p => do
  value <- primIO (prim__audioStreamGain p)
  if value < 0 then Left <$> failure "SDL_GetAudioStreamGain" else pure (Right value)

||| Sets the stream gain.
|||
export
setAudioStreamGain : AudioStream -> Double -> IO (Either SDLError ())
setAudioStreamGain (MkAudioStream resource) value = useResource "SDL_SetAudioStreamGain" resource $ \p =>
  check "SDL_SetAudioStreamGain" (prim__setAudioStreamGain p value)

||| Queries the stream frequencyratio.
|||
export
getAudioStreamFrequencyRatio : AudioStream -> IO (Either SDLError Double)
getAudioStreamFrequencyRatio (MkAudioStream resource) = useResource "SDL_GetAudioStreamFrequencyRatio" resource $ \p => do
  value <- primIO (prim__audioStreamFrequencyRatio p)
  if value <= 0 then Left <$> failure "SDL_GetAudioStreamFrequencyRatio" else pure (Right value)

||| Sets the stream frequencyratio.
|||
export
setAudioStreamFrequencyRatio : AudioStream -> Double -> IO (Either SDLError ())
setAudioStreamFrequencyRatio (MkAudioStream resource) value = useResource "SDL_SetAudioStreamFrequencyRatio" resource $ \p =>
  check "SDL_SetAudioStreamFrequencyRatio" (prim__setAudioStreamFrequencyRatio p value)

||| Pauses processing on the logical device.
|||
export
pauseAudioDevice : AudioDeviceHandle -> IO (Either SDLError ())
pauseAudioDevice (MkAudioDeviceHandle resource) = useResource "SDL_PauseAudioDevice" resource $ \id =>
  check "SDL_PauseAudioDevice" (prim__pauseAudioDevice id)

||| Resumes processing on the logical device.
|||
export
resumeAudioDevice : AudioDeviceHandle -> IO (Either SDLError ())
resumeAudioDevice (MkAudioDeviceHandle resource) = useResource "SDL_ResumeAudioDevice" resource $ \id =>
  check "SDL_ResumeAudioDevice" (prim__resumeAudioDevice id)

||| Queries whether the logical device is paused.
|||
export
audioDevicePaused : AudioDeviceHandle -> IO (Either SDLError Bool)
audioDevicePaused (MkAudioDeviceHandle resource) = useResource "SDL_AudioDevicePaused" resource $ \id =>
  map (map (/= 0)) (checkedInt "SDL_AudioDevicePaused" (-1) (prim__audioDevicePaused id))

||| Reads the logical device gain.
|||
export
getAudioDeviceGain : AudioDeviceHandle -> IO (Either SDLError Double)
getAudioDeviceGain (MkAudioDeviceHandle resource) = useResource "SDL_GetAudioDeviceGain" resource $ \id => do
  value <- primIO (prim__audioDeviceGain id)
  if value < 0 then Left <$> failure "SDL_GetAudioDeviceGain" else pure (Right value)

||| Sets the logical device gain.
|||
export
setAudioDeviceGain : AudioDeviceHandle -> Double -> IO (Either SDLError ())
setAudioDeviceGain (MkAudioDeviceHandle resource) value = useResource "SDL_SetAudioDeviceGain" resource $ \id =>
  check "SDL_SetAudioDeviceGain" (prim__setAudioDeviceGain id value)

||| Pauses processing on the stream device.
|||
export
pauseAudioStreamDevice : AudioStream -> IO (Either SDLError ())
pauseAudioStreamDevice stream = withStreamDevice "SDL_PauseAudioDevice" stream $ \id =>
  check "SDL_PauseAudioDevice" (prim__pauseAudioDevice id)

||| Resumes processing on the stream device.
|||
export
resumeAudioStreamDevice : AudioStream -> IO (Either SDLError ())
resumeAudioStreamDevice stream = withStreamDevice "SDL_ResumeAudioDevice" stream $ \id =>
  check "SDL_ResumeAudioDevice" (prim__resumeAudioDevice id)

||| Queries whether the stream device is paused.
|||
export
audioStreamDevicePaused : AudioStream -> IO (Either SDLError Bool)
audioStreamDevicePaused stream = withStreamDevice "SDL_AudioDevicePaused" stream $ \id =>
  map (map (/= 0)) (checkedInt "SDL_AudioDevicePaused" (-1) (prim__audioDevicePaused id))

||| Reads the stream device gain.
|||
export
getAudioStreamDeviceGain : AudioStream -> IO (Either SDLError Double)
getAudioStreamDeviceGain stream = withStreamDevice "SDL_GetAudioDeviceGain" stream $ \id => do
  value <- primIO (prim__audioDeviceGain id)
  if value < 0 then Left <$> failure "SDL_GetAudioDeviceGain" else pure (Right value)

||| Sets the stream device gain.
|||
export
setAudioStreamDeviceGain : AudioStream -> Double -> IO (Either SDLError ())
setAudioStreamDeviceGain stream value = withStreamDevice "SDL_SetAudioDeviceGain" stream $ \id =>
  check "SDL_SetAudioDeviceGain" (prim__setAudioDeviceGain id value)

||| Returns the live logical device identifier, not a new owned handle.
|||
export
getOpenedAudioDeviceID : AudioDeviceHandle -> IO (Either SDLError AudioDeviceID)
getOpenedAudioDeviceID (MkAudioDeviceHandle resource) =
  useResource "audio device ID" resource (pure . Right . MkAudioDeviceID)

||| Queries the logical device associated with a bound stream.
|||
export
getAudioStreamDeviceID : AudioStream -> IO (Either SDLError AudioDeviceID)
getAudioStreamDeviceID stream =
  withStreamDevice "SDL_GetAudioStreamDevice" stream (pure . Right . MkAudioDeviceID)

||| Queries the negotiated native format of the device bound to a stream.
|||
export
getAudioStreamDeviceInfo : AudioStream -> IO (Either SDLError AudioDeviceInfo)
getAudioStreamDeviceInfo stream = withStreamDevice "SDL_GetAudioDeviceFormat" stream deviceInfo

||| Unsafe synchronous bridge to a live audio stream.
||| Never retain, destroy or replace callbacks outside the managed ownership model.
|||
export
unsafeWithAudioStreamPtr : String -> AudioStream ->
                           (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithAudioStreamPtr op (MkAudioStream resource) = useResource op resource
