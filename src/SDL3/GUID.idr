module SDL3.GUID

import SDL3.Error
import SDL3.Internal.Video
import SDL3.Raw

%default total

||| A validated 16-byte SDL GUID represented by canonical hexadecimal text.
|||
export
data GUID : Type where
  MkGUID : String -> GUID

||| Returns the canonical 32-character native hexadecimal encoding.
|||
export
guidString : GUID -> String
guidString (MkGUID value) = value

export
Eq GUID where
  a == b = guidString a == guidString b

export
Show GUID where
  show = guidString

||| Checks an ASCII hexadecimal character.
|||
hexChar : Char -> Bool
hexChar c = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')

||| Parses exactly 32 hexadecimal digits rather than accepting truncated GUIDs.
|||
export
parseGUID : String -> IO (Either SDLError GUID)
parseGUID value =
  let chars = unpack value in
  if length chars == 32 && all hexChar chars
     then map (map MkGUID) (checkedString "SDL_GUIDToString" (prim__guidNormalize value))
     else pure (Left (MkSDLError "SDL_StringToGUID" "Expected exactly 32 hexadecimal digits"))

||| Hardware metadata encoded in an SDL joystick GUID, where available.
|||
public export
record JoystickGUIDInfo where
  constructor MkJoystickGUIDInfo
  vendor : Maybe Bits16
  product : Maybe Bits16
  version : Maybe Bits16
  crc : Maybe Bits16

||| SDL reports unavailable hardware fields as zero.
|||
optionalField : Int64 -> Maybe Bits16
optionalField 0 = Nothing
optionalField n = Just (cast n)

||| Decodes the vendor, product, version and optional distinguishing CRC.
|||
export
joystickGUIDInfo : GUID -> IO (Either SDLError JoystickGUIDInfo)
joystickGUIDInfo guid = withSnapshot "SDL_GetJoystickGUIDInfo" (prim__guidJoystickInfo (guidString guid)) $ \ptr => do
  vendor <- primIO (prim__snapshotInt ptr 0)
  product <- primIO (prim__snapshotInt ptr 1)
  version <- primIO (prim__snapshotInt ptr 2)
  crc <- primIO (prim__snapshotInt ptr 3)
  pure (MkJoystickGUIDInfo (optionalField vendor) (optionalField product) (optionalField version) (optionalField crc))
