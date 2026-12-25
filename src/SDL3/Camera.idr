module SDL3.Camera

import SDL3.Error
import SDL3.Init
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Internal.Video
import SDL3.Pixels
import SDL3.Raw
import SDL3.Surface
import public SDL3.Events.Types
import public SDL3.Video.Types

%default total

||| A scoped camera device. No frame is acquired by opening alone.
|||
export
data CameraHandle : Type where
  MkCameraHandle : Resource AnyPtr -> CameraHandle

||| Device positioning as reported by the native backend.
|||
public export
data CameraPosition = CameraPositionUnknown | CameraFront | CameraBack

||| Permission is asynchronous on platforms that require user consent.
|||
public export
data CameraPermission = CameraDenied | CameraPending | CameraApproved | CameraPermissionUnknown

||| Native camera output format and exact rational frame rate.
|||
public export
record CameraSpec where
  constructor MkCameraSpec
  format : PixelFormat
  colorspace : Colorspace
  dimensions : Size
  frameRateNumerator : Int32
  frameRateDenominator : Int32

||| Reads the fields of an owned normalized specification snapshot.
|||
readSpec : AnyPtr -> IO CameraSpec
readSpec ptr = do
  format <- primIO (prim__snapshotInt ptr 0)
  space <- primIO (prim__snapshotInt ptr 1)
  w <- primIO (prim__snapshotInt ptr 2)
  h <- primIO (prim__snapshotInt ptr 3)
  num <- primIO (prim__snapshotInt ptr 4)
  den <- primIO (prim__snapshotInt ptr 5)
  pure (MkCameraSpec (MkPixelFormat (cast format)) (MkColorspace (cast space))
                    (MkSize (cast w) (cast h)) (cast num) (cast den))

||| Checks a requested format before passing it to SDL.
|||
public export
validCameraSpec : CameraSpec -> Bool
validCameraSpec spec = positiveSize spec.dimensions &&
  spec.frameRateNumerator > 0 && spec.frameRateDenominator > 0

||| Returns names of compiled camera backends without opening hardware.
|||
export
cameraDrivers : IO (Either SDLError (List String))
cameraDrivers = do
  count <- primIO prim__cameraDriverCount
  if count < 0 || count > 4096 then pure (Left (MkSDLError "camera drivers" "Invalid driver count"))
     else collectChecked (cast count) 0 $ \i =>
       checkedString "SDL_GetCameraDriver" (prim__cameraDriver (cast i))

||| Queries the active camera backend.
|||
export
currentCameraDriver : IO (Either SDLError String)
currentCameraDriver = withDeviceCheck Camera "SDL_GetCurrentCameraDriver" $
  checkedString "SDL_GetCurrentCameraDriver" prim__cameraCurrentDriver

||| Reads a zero-terminated camera list within the caller's bound.
|||
readIDs : Nat -> Bits32 -> AnyPtr -> IO (Either SDLError (List CameraDeviceID))
readIDs remaining index ptr = do
  id <- primIO (prim__cameraIDAt ptr index)
  if id == 0 then pure (Right [])
     else case remaining of
       Z => pure (Left (MkSDLError "SDL_GetCameras" "Camera list exceeds limit"))
       S n => map (map (MkCameraDeviceID id ::)) (readIDs n (index + 1) ptr)

||| Enumerates connected cameras without opening them.
|||
export
getCamerasWithin : Nat -> IO (Either SDLError (List CameraDeviceID))
getCamerasWithin maximum = withDeviceCheck Camera "SDL_GetCameras" $
  if maximum > 4096 then pure (Left (MkSDLError "SDL_GetCameras" "Camera limit exceeds 4096"))
     else do
       result <- withSnapshot "SDL_GetCameras" prim__cameraIDs (readIDs maximum 0)
       pure (result >>= id)

||| Enumerates connected camera IDs within the default bound.
|||
export
getCameras : IO (Either SDLError (List CameraDeviceID))
getCameras = getCamerasWithin 256

||| Copies the name of a connected camera.
|||
export
getCameraName : CameraDeviceID -> IO (Either SDLError String)
getCameraName (MkCameraDeviceID id) = withDeviceCheck Camera "SDL_GetCameraName" $
  checkedString "SDL_GetCameraName" (prim__cameraName id)

||| Queries the physical orientation if known to the backend.
|||
export
getCameraPosition : CameraDeviceID -> IO (Either SDLError CameraPosition)
getCameraPosition (MkCameraDeviceID id) = withDeviceCheck Camera "SDL_GetCameraPosition" $ do
  tag <- primIO (prim__cameraPosition id)
  pure (Right (case tag of
    1 => CameraFront
    2 => CameraBack
    _ => CameraPositionUnknown))

||| Obtains copied native specs, failing instead of truncating a long list.
|||
export
getCameraFormatsWithin : CameraDeviceID -> Nat -> IO (Either SDLError (List CameraSpec))
getCameraFormatsWithin (MkCameraDeviceID id) maximum =
  withDeviceCheck Camera "SDL_GetCameraSupportedFormats" $
    if maximum > 4096 then pure (Left (MkSDLError "camera formats" "Format limit exceeds 4096"))
       else withResource (openNative "camera formats" (prim__cameraFormats id (cast maximum)))
              (\p => primIO (prim__cameraFormatsFree p))
              (\resource => useResource "camera formats" resource $ \p => do
                count <- primIO (prim__cameraFormatCount p)
                collectChecked (cast count) 0 $ \i =>
                  withSnapshot "camera format" (prim__cameraFormatAt p i) readSpec)

||| Obtains native supported camera formats with a default upper bound.
|||
export
getCameraFormats : CameraDeviceID -> IO (Either SDLError (List CameraSpec))
getCameraFormats id = getCameraFormatsWithin id 256

||| Opens a camera with a default or explicitly requested output spec.
||| The operating system may ask the user for camera access.
|||
export
withCamera : CameraDeviceID -> Maybe CameraSpec -> (CameraHandle -> IO (Either SDLError a)) -> IO (Either SDLError a)
withCamera (MkCameraDeviceID id) requested action = withDeviceCheck Camera "SDL_OpenCamera" $
  let acquire = case requested of
        Nothing => openNative "SDL_OpenCamera" (prim__cameraOpenDefault id)
        Just spec =>
          if not (validCameraSpec spec) then pure (Left (MkSDLError "SDL_OpenCamera" "Invalid camera spec"))
             else openNative "SDL_OpenCamera" (prim__cameraOpenSpec id spec.format.value spec.colorspace.value
                    (cast spec.dimensions.width) (cast spec.dimensions.height)
                    (cast spec.frameRateNumerator) (cast spec.frameRateDenominator))
   in withResource acquire (\p => primIO (prim__cameraClose p)) (action . MkCameraHandle)

||| Checks a live camera without transferring its ownership.
|||
export
unsafeWithCameraPtr : String -> CameraHandle -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithCameraPtr op (MkCameraHandle resource) = useResource op resource

||| Describes the current camera permission decision.
|||
export
getCameraPermission : CameraHandle -> IO (Either SDLError CameraPermission)
getCameraPermission camera = unsafeWithCameraPtr "camera permission" camera $ \ptr => do
  tag <- primIO (prim__cameraPermission ptr)
  pure (Right (case tag of
    -1 => CameraDenied
    0 => CameraPending
    1 => CameraApproved
    _ => CameraPermissionUnknown))

||| Reads the instance ID of an opened camera.
|||
export
getOpenedCameraID : CameraHandle -> IO (Either SDLError CameraDeviceID)
getOpenedCameraID camera = unsafeWithCameraPtr "SDL_GetCameraID" camera $ \ptr =>
  checkedId "SDL_GetCameraID" MkCameraDeviceID (prim__cameraGetID ptr)

||| Queries the negotiated output spec after permission is granted.
|||
export
getCameraFormat : CameraHandle -> IO (Either SDLError CameraSpec)
getCameraFormat camera = unsafeWithCameraPtr "SDL_GetCameraFormat" camera $ \ptr =>
  withSnapshot "SDL_GetCameraFormat" (prim__cameraGetFormat ptr) readSpec

||| Nonblocking frame acquisition. The native frame is immediately released.
||| A copied surface is scoped to the callback and can use normal surface APIs.
||| Right Nothing means that no frame was ready.
|||
export
withCameraFrame : CameraHandle -> (Bits64 -> Surface -> IO (Either SDLError a)) -> IO (Either SDLError (Maybe a))
withCameraFrame camera action = unsafeWithCameraPtr "SDL_AcquireCameraFrame" camera $ \ptr =>
  withResource (openNative "camera frame copy" (prim__cameraCopy ptr))
    (\p => primIO (prim__cameraCopyFree p))
    (\resource => useResource "camera frame copy" resource $ \copy => do
      ready <- primIO (prim__cameraCopyHasFrame copy)
      if ready == 0 then pure (Right Nothing)
         else do
           stamp <- primIO (prim__cameraCopyTimestamp copy)
           map (map Just) (unsafeWithOwnedSurface "camera surface copy" (prim__cameraCopyTake copy) (action stamp)))
