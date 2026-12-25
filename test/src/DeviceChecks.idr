module DeviceChecks

import Data.Fin
import Data.IORef
import Data.Vect
import SDL3
import System

%default covering

||| Requires a successful result.
|||
ok : Either SDLError a -> IO a
ok (Right x) = pure x
ok (Left err) = die (show err)

||| Requires a structured error.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected device failure"

||| Checks a test assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: " ++ label)

||| Finds an event for exactly the injected device, ignoring other controllers.
|||
findAxis : Nat -> JoystickID -> EventTypeCode -> IO Bool
findAxis Z _ _ = pure False
findAxis (S n) id code = do
  next <- ok !(getQueuedEvent (OnlyEvent code))
  case next of
    Nothing => pure False
    Just event => case event.payload of
      JoystickAxisData who axis value =>
        if who == id && axis == 1 && value == -12345 then pure True
           else findAxis n id code
      _ => findAxis n id code

||| Exercises a virtual joystick without requiring hardware.
|||
joystickChecks : IO (Either SDLError ())
joystickChecks = do
  (id, escaped, virtual) <- ok !(withVirtualJoystick
    (MkVirtualJoystickConfig "Idris2 virtual joystick" 0x1234 0x5678 (RawControls 2 3 1 1)) $ \v => do
      let id = virtualJoystickID v
      let handle = virtualJoystickHandle v
      assert "virtual id listed" (elem id !(ok !getJoysticks))
      assert "virtual flag" !(ok !(isJoystickVirtual id))
      assert "connected" !(ok !(joystickConnected handle))
      assert "same id" (!(ok !(getJoystickID handle)) == id)
      assert "name" (!(ok !(getJoystickName handle)) == "Idris2 virtual joystick")
      identity <- ok !(getJoystickIdentity handle)
      assert "USB identity" (identity.vendor == 0x1234 && identity.product == 0x5678)
      layout <- ok !(getJoystickLayout handle)
      assert ("layout axes: expected 2, got " ++ show layout.axes) (layout.axes == 2)
      assert ("layout buttons: expected 3, got " ++ show layout.buttons) (layout.buttons == 3)
      assert ("layout hats: expected 1, got " ++ show layout.hats) (layout.hats == 1)
      assert ("layout balls: expected 0 or 1, got " ++ show layout.balls) (layout.balls <= 1)
      bad !(getJoystickBall handle 1)
      bad !(setVirtualBall v 1 0 0)
      bad !(getJoystickAxis handle 2)
      bad !(getJoystickButton handle 3)
      bad !(getJoystickHat handle 1)
      bad !(setVirtualAxis v 2 0)
      bad !(setVirtualGamepadAxis v LeftX 0)
      bad !shutdown
      ok !(setJoystickEventsEnabled True)
      axisType <- eventKindCode JoystickAxisMotion
      case axisType of
        Nothing => die "Missing joystick axis event code"
        Just code => do
          ok !(flushEvents (OnlyEvent code))
          ok !(setVirtualAxis v 1 (-12345))
          ok !(setVirtualButton v 2 True)
          diagonal <- hatState HatRightUp
          ok !(setVirtualHat v 0 diagonal)
          if layout.balls == 1
             then ok !(setVirtualBall v 0 (-6) 9)
             else do
               putStrLn "SKIP: SDL virtual joystick did not expose the requested trackball"
               bad !(setVirtualBall v 0 (-6) 9)
               bad !(getJoystickBall handle 0)
          ok !updateJoysticks
          assert "signed axis" (!(ok !(readJoystickAxis handle (the (Fin 2) (FS FZ)))) == -12345)
          assert "button down" !(ok !(getJoystickButton handle 2))
          assert "hat diagonal" (!(ok !(getJoystickHat handle 0)) == diagonal)
          when (layout.balls == 1) $ do
            ball <- ok !(getJoystickBall handle 0)
            assert "ball delta" (ball.x == -6 && ball.y == 9)
            ballAgain <- ok !(getJoystickBall handle 0)
            assert "ball consumed" (ballAgain.x == 0 && ballAgain.y == 0)
          assert "typed axis event" !(findAxis 256 id code)
          ok !(setVirtualButton v 2 False)
          ok !(setVirtualAxis v 1 0)
          ok !updateJoysticks
          assert "button released" (not !(ok !(getJoystickButton handle 2)))
          assert "axis zero" (!(ok !(getJoystickAxis handle 1)) == 0)
      pure (Right (id, handle, v)))
  bad !(getJoystickName escaped)
  bad !(setVirtualAxis virtual 0 12)
  assert "detached" (not (elem id !(ok !getJoysticks)))
  pure (Right ())

||| Checks standardized gamepad mapping and handle cleanup.
|||
gamepadChecks : IO (Either SDLError ())
gamepadChecks = do
  (id, escaped) <- ok !(withVirtualJoystick
    (MkVirtualJoystickConfig "Idris2 virtual gamepad" 0 0 StandardGamepadWithTouchSensors) $ \v => do
      let id = virtualJoystickID v
      assert "gamepad recognized" !(ok !(isGamepad id))
      assert "gamepad enumerated" (elem id !(ok !getGamepads))
      gamepad <- ok !(withGamepad id $ \pad => do
        assert "gamepad open" !(ok !(gamepadConnected pad))
        assert "mapped axis" !(ok !(gamepadHasAxis pad LeftX))
        assert "mapped button" !(ok !(gamepadHasButton pad South))
        ok !(setVirtualGamepadAxis v LeftX 23456)
        ok !(setVirtualGamepadButton v South True)
        ok !updateGamepads
        assert "mapped axis value" (!(ok !(getGamepadAxis pad LeftX)) == 23456)
        assert "mapped button value" !(ok !(getGamepadButton pad South))
        ok !(setVirtualGamepadButton v South False)
        ok !updateGamepads
        assert "mapped button released" (not !(ok !(getGamepadButton pad South)))
        assert "one touchpad" (!(ok !(getGamepadNumTouchpads pad)) == 1)
        assert "two finger slots" (!(ok !(getGamepadNumTouchpadFingers pad 0)) == 2)
        ok !(setVirtualTouchpad v 0 0 (MkTouchpadFinger True (MkFPoint 0.25 0.5) 0.75))
        ok !updateGamepads
        touch <- ok !(getGamepadTouchpadFinger pad 0 0)
        assert "virtual touchpad" (touch.down && touch.position.x == 0.25 && touch.position.y == 0.5 && touch.pressure == 0.75)
        assert "virtual accelerometer" !(ok !(gamepadHasSensor pad Accelerometer))
        ok !(setGamepadSensorEnabled pad Accelerometer True)
        ok !(sendVirtualSensor v Accelerometer !ticksNS [1.25, -2.5, 3.75])
        ok !updateGamepads
        sample <- ok !(getGamepadSensorSample pad Accelerometer 3)
        assert "virtual sensor sample" (sample == [1.25, -2.5, 3.75])
        ok !(setGamepadSensorEnabled pad Accelerometer False)
        pure (Right pad))
      bad !(getGamepadName gamepad)
      pure (Right (id, gamepad)))
  bad !(getGamepadID escaped)
  assert "virtual gamepad detached" (not (elem id !(ok !getGamepads)))
  pure (Right ())

||| Checks cleanup after an application returns a structured failure.
|||
failureChecks : IO (Either SDLError ())
failureChecks = do
  slot <- newIORef (the (Maybe JoystickID) Nothing)
  result <- withVirtualJoystick {a = ()}
    (MkVirtualJoystickConfig "Idris2 error scope" 0 0 (RawControls 1 0 0 0)) $ \v => do
      writeIORef slot (Just (virtualJoystickID v))
      pure (Left (MkSDLError "test" "intentional"))
  bad result
  after <- ok !getJoysticks
  case !(readIORef slot) of
    Nothing => die "Virtual callback did not run"
    Just id => assert "no leaked virtual attachment" (not (elem id after))
  pure (Right ())

||| Exercises Phase 3 without requiring real input hardware.
|||
export
deviceChecks : IO ()
deviceChecks = do
  bad !getJoysticks
  bad !getGamepads
  bad !getSensors
  bad !getHaptics
  ok !(setHint "SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS" "1")
  ok !(withSDL [SDL3.Init.Gamepad] $ do
    ok !joystickChecks
    ok !gamepadChecks
    ok !failureChecks
    _ <- ok !getTouchDevices
    pure (Right ()))
  flags <- initialized [SDL3.Init.Joystick, SDL3.Init.Gamepad]
  assert "device subsystems released" (flags == 0)
