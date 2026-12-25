module SDL3.Sensor

import Data.Vect
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Internal.Video
import public SDL3.Device.Types

%default total

||| An opened sensor. Aliases are invalidated at the end of its scope.
|||
export
data SensorHandle : Type where
  MkSensorHandle : Resource AnyPtr -> SensorHandle

||| Opens and closes a sensor while retaining the sensor subsystem.
|||
export
withSensor : SensorID -> (SensorHandle -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSensor (MkSensorID id) action = withSDL [SDL3.Init.Sensor] $
  withResource (openNative "SDL_OpenSensor" (prim__openSensor id))
    (primIO . prim__closeSensor) (action . MkSensorHandle)

||| Lists available sensor instance IDs.
|||
export
getSensors : IO (Either SDLError (List SensorID))
getSensors = withDeviceCheck SDL3.Init.Sensor "SDL_GetSensors" $
  deviceList "SDL_GetSensors" prim__sensorDeviceList prim__sensorDeviceCount
    prim__sensorDeviceAt (MkSensorID . cast)

||| Copies a sensor name before opening.
|||
export
getSensorNameForID : SensorID -> IO (Either SDLError String)
getSensorNameForID (MkSensorID id) = withDeviceCheck SDL3.Init.Sensor "SDL_GetSensorNameForID" $
  checkedString "SDL_GetSensorNameForID" (prim__sensorNameForID id)

||| Queries the ID of an open sensor.
|||
export
getSensorID : SensorHandle -> IO (Either SDLError SensorID)
getSensorID (MkSensorHandle resource) = useResource "SDL_GetSensorID" resource $ \p =>
  checkedId "SDL_GetSensorID" MkSensorID (prim__sensorID p)

||| Copies the sensor name.
|||
export
getSensorName : SensorHandle -> IO (Either SDLError String)
getSensorName (MkSensorHandle resource) = useResource "SDL_GetSensorName" resource $ \p =>
  checkedString "SDL_GetSensorName" (prim__sensorName p)

||| Reads the exact native sensor type, retaining unrecognized values.
|||
export
getSensorType : SensorHandle -> IO (Either SDLError Int32)
getSensorType (MkSensorHandle resource) = useResource "SDL_GetSensorType" resource $ \p =>
  map (map cast) (checkedInt "SDL_GetSensorType" (-1) (prim__sensorType p))

||| Reads the platform-specific sensor type.
|||
export
getSensorNonPortableType : SensorHandle -> IO (Either SDLError Int32)
getSensorNonPortableType (MkSensorHandle resource) = useResource "SDL_GetSensorNonPortableType" resource $ \p =>
  map (map cast) (checkedInt "SDL_GetSensorNonPortableType" (-1) (prim__sensorNonPortableType p))

||| Copies a sensor sample with a length-indexed result, bounded to 1 through 16.
|||
export
getSensorSample : (n : Nat) -> SensorHandle -> IO (Either SDLError (Vect n Double))
getSensorSample n (MkSensorHandle resource) = useResource "SDL_GetSensorData" resource $ \p =>
  if n == 0 || n > 16 then pure (Left (MkSDLError "SDL_GetSensorData" "Count must be 1 to 16"))
     else withSnapshot "SDL_GetSensorData" (prim__sensorSample p (cast n)) (readSamples n 0)

||| Updates the native sensor state.
|||
export
updateSensors : IO (Either SDLError ())
updateSensors = withDeviceCheck SDL3.Init.Sensor "SDL_UpdateSensors" $ do
  primIO prim__updateSensors
  pure (Right ())
