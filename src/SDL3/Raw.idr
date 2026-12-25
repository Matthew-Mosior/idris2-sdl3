module SDL3.Raw

import Data.Linear.Ref1

%default total

||| Returns the generated native shim identity.
|||
export
%foreign "C:idris_sdl3_shimABIFingerprint,libsdl3-idris"
prim__shimABIFingerprint : PrimIO Bits64

||| Returns the SDL version encoded by the build headers.
|||
export
%foreign "C:idris_sdl3_compiledVersion,libsdl3-idris"
prim__compiledVersion : PrimIO Bits32

||| Returns the version of the linked SDL runtime.
|||
export
%foreign "C:idris_sdl3_runtimeVersion,libsdl3-idris"
prim__runtimeVersion : PrimIO Bits32

||| Returns an owned copy of the runtime revision string.
|||
export
%foreign "C:idris_sdl3_revision,libsdl3-idris"
prim__revision : PrimIO (Ptr String)

||| Copies the calling thread’s SDL error string.
|||
export
%foreign "C:idris_sdl3_getError,libsdl3-idris"
prim__getError : PrimIO (Ptr String)

||| Clears the calling thread’s SDL error.
|||
export
%foreign "C:idris_sdl3_clearError,libsdl3-idris"
prim__clearError : PrimIO Bits32

||| Sets an error, treating the supplied text as literal text.
|||
export
%foreign "C:idris_sdl3_setError,libsdl3-idris"
prim__setError : String -> PrimIO Bits32

||| Checks the SDL main-thread identity.
|||
export
%foreign "C:idris_sdl3_isMainThread,libsdl3-idris"
prim__isMainThread : PrimIO Bits32

||| Marks the current application entry point ready for SDL.
|||
export
%foreign "C:idris_sdl3_setMainReady,libsdl3-idris"
prim__setMainReady : PrimIO ()

||| Registers a main-thread resource scope.
|||
export
%foreign "C:idris_sdl3_enterScope,libsdl3-idris"
prim__enterScope : PrimIO ()

||| Unregisters a main-thread resource scope.
|||
export
%foreign "C:idris_sdl3_leaveScope,libsdl3-idris"
prim__leaveScope : PrimIO ()

||| Checks whether all tracked main-thread scopes are closed.
|||
export
%foreign "C:idris_sdl3_canShutdown,libsdl3-idris"
prim__canShutdown : PrimIO Bits32

||| Resolves a subsystem flag using the native headers.
|||
export
%foreign "C:idris_sdl3_initFlag,libsdl3-idris"
prim__initFlag : Bits32 -> PrimIO Bits32

||| Acquires references to the requested subsystems.
|||
export
%foreign "C:idris_sdl3_initSubSystem,libsdl3-idris"
prim__initSubSystem : Bits32 -> PrimIO Bits32

||| Releases references to the requested subsystems.
|||
export
%foreign "C:idris_sdl3_quitSubSystem,libsdl3-idris"
prim__quitSubSystem : Bits32 -> PrimIO ()

||| Queries the initialized subsystem bitmask.
|||
export
%foreign "C:idris_sdl3_wasInit,libsdl3-idris"
prim__wasInit : Bits32 -> PrimIO Bits32

||| Shuts down all SDL subsystems. Use only at process shutdown.
|||
export
%foreign "C:idris_sdl3_quit,libsdl3-idris"
prim__quit : PrimIO ()

||| Sets application metadata.
|||
export
%foreign "C:idris_sdl3_setMetadata,libsdl3-idris"
prim__setMetadata : String -> String -> String -> PrimIO Bits32

||| Sets one application metadata property.
|||
export
%foreign "C:idris_sdl3_setMetadataProperty,libsdl3-idris"
prim__setMetadataProperty : String -> String -> PrimIO Bits32

||| Copies an application metadata property if present.
|||
export
%foreign "C:idris_sdl3_getMetadataProperty,libsdl3-idris"
prim__getMetadataProperty : String -> PrimIO (Ptr String)

||| Sets a hint at normal priority.
|||
export
%foreign "C:idris_sdl3_setHint,libsdl3-idris"
prim__setHint : String -> String -> PrimIO Bits32

||| Sets a hint with explicit priority.
|||
export
%foreign "C:idris_sdl3_setHintPriority,libsdl3-idris"
prim__setHintPriority : String -> String -> Bits32 -> PrimIO Bits32

||| Copies a hint if present.
|||
export
%foreign "C:idris_sdl3_getHint,libsdl3-idris"
prim__getHint : String -> PrimIO (Ptr String)

||| Resets one hint.
|||
export
%foreign "C:idris_sdl3_resetHint,libsdl3-idris"
prim__resetHint : String -> PrimIO Bits32

||| Resets all hints.
|||
export
%foreign "C:idris_sdl3_resetHints,libsdl3-idris"
prim__resetHints : PrimIO ()

||| Resolves a log priority using the native headers.
|||
export
%foreign "C:idris_sdl3_logPriority,libsdl3-idris"
prim__logPriority : Bits32 -> PrimIO Bits32

||| Logs literal text with category and priority.
|||
export
%foreign "C:idris_sdl3_logMessage,libsdl3-idris"
prim__logMessage : Bits32 -> Bits32 -> String -> PrimIO ()

||| Sets a category log threshold.
|||
export
%foreign "C:idris_sdl3_setLogPriority,libsdl3-idris"
prim__setLogPriority : Bits32 -> Bits32 -> PrimIO ()

||| Gets the category log threshold.
|||
export
%foreign "C:idris_sdl3_getLogPriority,libsdl3-idris"
prim__getLogPriority : Bits32 -> PrimIO Bits32

||| Resets all log thresholds.
|||
export
%foreign "C:idris_sdl3_resetLogPriorities,libsdl3-idris"
prim__resetLogPriorities : PrimIO ()

||| Returns milliseconds since SDL initialization.
|||
export
%foreign "C:idris_sdl3_ticks,libsdl3-idris"
prim__ticks : PrimIO Bits64

||| Returns nanoseconds since SDL initialization.
|||
export
%foreign "C:idris_sdl3_ticksNS,libsdl3-idris"
prim__ticksNS : PrimIO Bits64

||| Reads the high-resolution counter.
|||
export
%foreign "C:idris_sdl3_performanceCounter,libsdl3-idris"
prim__performanceCounter : PrimIO Bits64

||| Reads the high-resolution counter frequency.
|||
export
%foreign "C:idris_sdl3_performanceFrequency,libsdl3-idris"
prim__performanceFrequency : PrimIO Bits64

||| Delays for at least the specified milliseconds.
|||
export
%foreign "C:idris_sdl3_delay,libsdl3-idris"
prim__delay : Bits32 -> PrimIO ()

||| Delays for at least the specified nanoseconds.
|||
export
%foreign "C:idris_sdl3_delayNS,libsdl3-idris"
prim__delayNS : Bits64 -> PrimIO ()

||| Creates an owned property group.
|||
export
%foreign "C:idris_sdl3_createProperties,libsdl3-idris"
prim__createProperties : PrimIO Bits32

||| Destroys an owned property group.
|||
export
%foreign "C:idris_sdl3_destroyProperties,libsdl3-idris"
prim__destroyProperties : Bits32 -> PrimIO ()

||| Tests whether a property exists.
|||
export
%foreign "C:idris_sdl3_hasProperty,libsdl3-idris"
prim__hasProperty : Bits32 -> String -> PrimIO Bits32

||| Removes a named property.
|||
export
%foreign "C:idris_sdl3_clearProperty,libsdl3-idris"
prim__clearProperty : Bits32 -> String -> PrimIO Bits32

||| Returns a normalized property type tag.
|||
export
%foreign "C:idris_sdl3_propertyType,libsdl3-idris"
prim__propertyType : Bits32 -> String -> PrimIO Bits32

||| Sets a string property.
|||
export
%foreign "C:idris_sdl3_setStringProperty,libsdl3-idris"
prim__setStringProperty : Bits32 -> String -> String -> PrimIO Bits32

||| Copies a string property while holding the property lock.
|||
export
%foreign "C:idris_sdl3_getStringProperty,libsdl3-idris"
prim__getStringProperty : Bits32 -> String -> PrimIO (Ptr String)

||| Sets a signed 64-bit property.
|||
export
%foreign "C:idris_sdl3_setNumberProperty,libsdl3-idris"
prim__setNumberProperty : Bits32 -> String -> Int64 -> PrimIO Bits32

||| Reads a signed 64-bit property or a default.
|||
export
%foreign "C:idris_sdl3_getNumberProperty,libsdl3-idris"
prim__getNumberProperty : Bits32 -> String -> Int64 -> PrimIO Int64

||| Sets a single-precision property from a double.
|||
export
%foreign "C:idris_sdl3_setFloatProperty,libsdl3-idris"
prim__setFloatProperty : Bits32 -> String -> Double -> PrimIO Bits32

||| Reads a floating property or a default.
|||
export
%foreign "C:idris_sdl3_getFloatProperty,libsdl3-idris"
prim__getFloatProperty : Bits32 -> String -> Double -> PrimIO Double

||| Sets a boolean property.
|||
export
%foreign "C:idris_sdl3_setBooleanProperty,libsdl3-idris"
prim__setBooleanProperty : Bits32 -> String -> Bits32 -> PrimIO Bits32

||| Reads a boolean property or a default.
|||
export
%foreign "C:idris_sdl3_getBooleanProperty,libsdl3-idris"
prim__getBooleanProperty : Bits32 -> String -> Bits32 -> PrimIO Bits32

||| Releases a string copy obtained from this shim.
|||
export
%foreign "C:idris_sdl3_freeString,libsdl3-idris"
prim__freeString : Ptr String -> PrimIO ()

||| Allocates zeroed bytes using SDL allocation.
|||
export
%foreign "C:idris_sdl3_alloc,libsdl3-idris"
prim__alloc : Bits64 -> PrimIO AnyPtr

||| Releases SDL-owned bytes.
|||
export
%foreign "C:idris_sdl3_free,libsdl3-idris"
prim__free : AnyPtr -> PrimIO ()

||| Tests an opaque pointer for null.
|||
export
%foreign "C:idris_sdl3_isNull,libsdl3-idris"
prim__isNull : AnyPtr -> PrimIO Bits32

||| Reads a byte at a caller-validated offset.
|||
export
%foreign "C:idris_sdl3_readByte,libsdl3-idris"
prim__readByte : AnyPtr -> Bits64 -> PrimIO Bits8

||| Writes a byte at a caller-validated offset.
|||
export
%foreign "C:idris_sdl3_writeByte,libsdl3-idris"
prim__writeByte : AnyPtr -> Bits64 -> Bits8 -> PrimIO ()

||| Reports the native size_t width.
|||
export
%foreign "C:idris_sdl3_sizeTBits,libsdl3-idris"
prim__sizeTBits : PrimIO Bits32

||| Round-trips a signed 64-bit FFI value.
|||
export
%foreign "C:idris_sdl3_echoSigned,libsdl3-idris"
prim__echoSigned : Int64 -> PrimIO Int64

||| Round-trips an unsigned 64-bit FFI value.
|||
export
%foreign "C:idris_sdl3_echoUnsigned,libsdl3-idris"
prim__echoUnsigned : Bits64 -> PrimIO Bits64

||| Round-trips an FFI double.
|||
export
%foreign "C:idris_sdl3_echoDouble,libsdl3-idris"
prim__echoDouble : Double -> PrimIO Double

||| Round-trips UTF-8 through an owned string copy.
|||
export
%foreign "C:idris_sdl3_echoString,libsdl3-idris"
prim__echoString : String -> PrimIO (Ptr String)

||| Counts compiled-in video drivers.
|||
export
%foreign "C:idris_sdl3_videoDriverCount,libsdl3-idris"
prim__videoDriverCount : PrimIO Int64

||| Copies the name of a compiled-in video driver.
|||
export
%foreign "C:idris_sdl3_videoDriver,libsdl3-idris"
prim__videoDriver : Int64 -> PrimIO (Ptr String)

||| Copies the active video driver name.
|||
export
%foreign "C:idris_sdl3_currentVideoDriver,libsdl3-idris"
prim__currentVideoDriver : PrimIO (Ptr String)

||| Calls SDL_EnableScreenSaver.
|||
export
%foreign "C:idris_sdl3_enableScreenSaver,libsdl3-idris"
prim__enableScreenSaver : PrimIO Bits32

||| Calls SDL_DisableScreenSaver.
|||
export
%foreign "C:idris_sdl3_disableScreenSaver,libsdl3-idris"
prim__disableScreenSaver : PrimIO Bits32

||| Calls SDL_ScreenSaverEnabled.
|||
export
%foreign "C:idris_sdl3_screenSaverEnabled,libsdl3-idris"
prim__screenSaverEnabled : PrimIO Bits32

||| Returns the native system theme tag.
|||
export
%foreign "C:idris_sdl3_systemTheme,libsdl3-idris"
prim__systemTheme : PrimIO Bits32

||| Returns an owned, zero-terminated display ID array.
|||
export
%foreign "C:idris_sdl3_displayList,libsdl3-idris"
prim__displayList : PrimIO AnyPtr

||| Counts the IDs in an owned SDL display array.
|||
export
%foreign "C:idris_sdl3_displayListCount,libsdl3-idris"
prim__displayListCount : AnyPtr -> PrimIO Bits32

||| Reads an ID at a validated array index.
|||
export
%foreign "C:idris_sdl3_displayListAt,libsdl3-idris"
prim__displayListAt : AnyPtr -> Bits32 -> PrimIO Bits32

||| Returns the primary display ID, or zero on failure.
|||
export
%foreign "C:idris_sdl3_primaryDisplay,libsdl3-idris"
prim__primaryDisplay : PrimIO Bits32

||| Copies a display name.
|||
export
%foreign "C:idris_sdl3_displayName,libsdl3-idris"
prim__displayName : Bits32 -> PrimIO (Ptr String)

||| Returns a display content scale, or zero on failure.
|||
export
%foreign "C:idris_sdl3_displayContentScale,libsdl3-idris"
prim__displayContentScale : Bits32 -> PrimIO Double

||| Returns the orientation tag from SDL_GetCurrentDisplayOrientation.
|||
export
%foreign "C:idris_sdl3_displayOrientation,libsdl3-idris"
prim__displayOrientation : Bits32 -> PrimIO Bits32

||| Returns the orientation tag from SDL_GetNaturalDisplayOrientation.
|||
export
%foreign "C:idris_sdl3_naturalDisplayOrientation,libsdl3-idris"
prim__naturalDisplayOrientation : Bits32 -> PrimIO Bits32

||| Copies rectangle coordinates from SDL_GetDisplayBounds.
|||
export
%foreign "C:idris_sdl3_displayBounds,libsdl3-idris"
prim__displayBounds : Bits32 -> PrimIO AnyPtr

||| Copies rectangle coordinates from SDL_GetDisplayUsableBounds.
|||
export
%foreign "C:idris_sdl3_displayUsableBounds,libsdl3-idris"
prim__displayUsableBounds : Bits32 -> PrimIO AnyPtr

||| Returns the display for a desktop point.
|||
export
%foreign "C:idris_sdl3_displayForPoint,libsdl3-idris"
prim__displayForPoint : Int64 -> Int64 -> PrimIO Bits32

||| Returns the display for a desktop rectangle.
|||
export
%foreign "C:idris_sdl3_displayForRect,libsdl3-idris"
prim__displayForRect : Int64 -> Int64 -> Int64 -> Int64 -> PrimIO Bits32

||| Reads a validated index of a native integer snapshot.
|||
export
%foreign "C:idris_sdl3_snapshotInt,libsdl3-idris"
prim__snapshotInt : AnyPtr -> Bits32 -> PrimIO Int64

||| Borrows a mode pointer from SDL_GetDesktopDisplayMode for immediate decoding.
|||
export
%foreign "C:idris_sdl3_desktopDisplayMode,libsdl3-idris"
prim__desktopDisplayMode : Bits32 -> PrimIO AnyPtr

||| Borrows a mode pointer from SDL_GetCurrentDisplayMode for immediate decoding.
|||
export
%foreign "C:idris_sdl3_currentDisplayMode,libsdl3-idris"
prim__currentDisplayMode : Bits32 -> PrimIO AnyPtr

||| Returns an owned, null-terminated array of borrowed display mode pointers.
|||
export
%foreign "C:idris_sdl3_fullscreenDisplayModes,libsdl3-idris"
prim__fullscreenDisplayModes : Bits32 -> PrimIO AnyPtr

||| Counts the modes in a native display mode array.
|||
export
%foreign "C:idris_sdl3_modeListCount,libsdl3-idris"
prim__modeListCount : AnyPtr -> PrimIO Bits32

||| Borrows one mode from an owned mode array at a validated index.
|||
export
%foreign "C:idris_sdl3_modeListAt,libsdl3-idris"
prim__modeListAt : AnyPtr -> Bits32 -> PrimIO AnyPtr

||| Allocates a copy of the closest supported fullscreen mode.
|||
export
%foreign "C:idris_sdl3_closestDisplayMode,libsdl3-idris"
prim__closestDisplayMode : Bits32 -> Int64 -> Int64 -> Double -> Bits32 -> PrimIO AnyPtr

||| Reads the displayID field of a native display mode.
|||
export
%foreign "C:idris_sdl3_modeDisplay,libsdl3-idris"
prim__modeDisplay : AnyPtr -> PrimIO Bits32

||| Reads the format field of a native display mode.
|||
export
%foreign "C:idris_sdl3_modeFormat,libsdl3-idris"
prim__modeFormat : AnyPtr -> PrimIO Bits32

||| Reads the w field of a native display mode.
|||
export
%foreign "C:idris_sdl3_modeWidth,libsdl3-idris"
prim__modeWidth : AnyPtr -> PrimIO Int64

||| Reads the h field of a native display mode.
|||
export
%foreign "C:idris_sdl3_modeHeight,libsdl3-idris"
prim__modeHeight : AnyPtr -> PrimIO Int64

||| Reads the pixel_density field of a native display mode.
|||
export
%foreign "C:idris_sdl3_modeDensity,libsdl3-idris"
prim__modeDensity : AnyPtr -> PrimIO Double

||| Reads the refresh_rate field of a native display mode.
|||
export
%foreign "C:idris_sdl3_modeRefresh,libsdl3-idris"
prim__modeRefresh : AnyPtr -> PrimIO Double

||| Reads the refresh_rate_numerator field of a native display mode.
|||
export
%foreign "C:idris_sdl3_modeRefreshNumerator,libsdl3-idris"
prim__modeRefreshNumerator : AnyPtr -> PrimIO Int64

||| Reads the refresh_rate_denominator field of a native display mode.
|||
export
%foreign "C:idris_sdl3_modeRefreshDenominator,libsdl3-idris"
prim__modeRefreshDenominator : AnyPtr -> PrimIO Int64

||| Resolves a window flag from the native headers.
|||
export
%foreign "C:idris_sdl3_windowFlag,libsdl3-idris"
prim__windowFlag : Bits32 -> PrimIO Bits64

||| Creates an owned SDL window.
|||
export
%foreign "C:idris_sdl3_createWindow,libsdl3-idris"
prim__createWindow : String -> Int64 -> Int64 -> Bits64 -> PrimIO AnyPtr

||| Destroys an owned SDL window.
|||
export
%foreign "C:idris_sdl3_destroyWindow,libsdl3-idris"
prim__destroyWindow : AnyPtr -> PrimIO ()

||| Returns an owned array of borrowed SDL window pointers.
|||
export
%foreign "C:idris_sdl3_windowList,libsdl3-idris"
prim__windowList : PrimIO AnyPtr

||| Counts the windows in a native window array.
|||
export
%foreign "C:idris_sdl3_windowListCount,libsdl3-idris"
prim__windowListCount : AnyPtr -> PrimIO Bits32

||| Returns a window ID at a validated array index.
|||
export
%foreign "C:idris_sdl3_windowListId,libsdl3-idris"
prim__windowListId : AnyPtr -> Bits32 -> PrimIO Bits32

||| Returns the ID of a live SDL window.
|||
export
%foreign "C:idris_sdl3_windowId,libsdl3-idris"
prim__windowId : AnyPtr -> PrimIO Bits32

||| Returns the display associated with a live window.
|||
export
%foreign "C:idris_sdl3_windowDisplay,libsdl3-idris"
prim__windowDisplay : AnyPtr -> PrimIO Bits32

||| Returns the native window state flags.
|||
export
%foreign "C:idris_sdl3_windowFlags,libsdl3-idris"
prim__windowFlags : AnyPtr -> PrimIO Bits64

||| Copies the window title.
|||
export
%foreign "C:idris_sdl3_windowTitle,libsdl3-idris"
prim__windowTitle : AnyPtr -> PrimIO (Ptr String)

||| Sets a window title.
|||
export
%foreign "C:idris_sdl3_setWindowTitle,libsdl3-idris"
prim__setWindowTitle : AnyPtr -> String -> PrimIO Bits32

||| Copies the two integer results of SDL_GetWindowSize.
|||
export
%foreign "C:idris_sdl3_windowSize,libsdl3-idris"
prim__windowSize : AnyPtr -> PrimIO AnyPtr

||| Copies the two integer results of SDL_GetWindowSizeInPixels.
|||
export
%foreign "C:idris_sdl3_windowPixelSize,libsdl3-idris"
prim__windowPixelSize : AnyPtr -> PrimIO AnyPtr

||| Copies the two integer results of SDL_GetWindowPosition.
|||
export
%foreign "C:idris_sdl3_windowPosition,libsdl3-idris"
prim__windowPosition : AnyPtr -> PrimIO AnyPtr

||| Copies the two integer results of SDL_GetWindowMinimumSize.
|||
export
%foreign "C:idris_sdl3_windowMinimumSize,libsdl3-idris"
prim__windowMinimumSize : AnyPtr -> PrimIO AnyPtr

||| Copies the two integer results of SDL_GetWindowMaximumSize.
|||
export
%foreign "C:idris_sdl3_windowMaximumSize,libsdl3-idris"
prim__windowMaximumSize : AnyPtr -> PrimIO AnyPtr

||| Requests a change using SDL_SetWindowSize.
|||
export
%foreign "C:idris_sdl3_setWindowSize,libsdl3-idris"
prim__setWindowSize : AnyPtr -> Int64 -> Int64 -> PrimIO Bits32

||| Requests a change using SDL_SetWindowPosition.
|||
export
%foreign "C:idris_sdl3_setWindowPosition,libsdl3-idris"
prim__setWindowPosition : AnyPtr -> Int64 -> Int64 -> PrimIO Bits32

||| Requests a change using SDL_SetWindowMinimumSize.
|||
export
%foreign "C:idris_sdl3_setWindowMinimumSize,libsdl3-idris"
prim__setWindowMinimumSize : AnyPtr -> Int64 -> Int64 -> PrimIO Bits32

||| Requests a change using SDL_SetWindowMaximumSize.
|||
export
%foreign "C:idris_sdl3_setWindowMaximumSize,libsdl3-idris"
prim__setWindowMaximumSize : AnyPtr -> Int64 -> Int64 -> PrimIO Bits32

||| Requests a centered window position.
|||
export
%foreign "C:idris_sdl3_centerWindow,libsdl3-idris"
prim__centerWindow : AnyPtr -> PrimIO Bits32

||| Copies the window border dimensions.
|||
export
%foreign "C:idris_sdl3_windowBorders,libsdl3-idris"
prim__windowBorders : AnyPtr -> PrimIO AnyPtr

||| Copies the window safe-area rectangle.
|||
export
%foreign "C:idris_sdl3_windowSafeArea,libsdl3-idris"
prim__windowSafeArea : AnyPtr -> PrimIO AnyPtr

||| Requests SDL_ShowWindow on a live window.
|||
export
%foreign "C:idris_sdl3_showWindow,libsdl3-idris"
prim__showWindow : AnyPtr -> PrimIO Bits32

||| Requests SDL_HideWindow on a live window.
|||
export
%foreign "C:idris_sdl3_hideWindow,libsdl3-idris"
prim__hideWindow : AnyPtr -> PrimIO Bits32

||| Requests SDL_RaiseWindow on a live window.
|||
export
%foreign "C:idris_sdl3_raiseWindow,libsdl3-idris"
prim__raiseWindow : AnyPtr -> PrimIO Bits32

||| Requests SDL_MinimizeWindow on a live window.
|||
export
%foreign "C:idris_sdl3_minimizeWindow,libsdl3-idris"
prim__minimizeWindow : AnyPtr -> PrimIO Bits32

||| Requests SDL_MaximizeWindow on a live window.
|||
export
%foreign "C:idris_sdl3_maximizeWindow,libsdl3-idris"
prim__maximizeWindow : AnyPtr -> PrimIO Bits32

||| Requests SDL_RestoreWindow on a live window.
|||
export
%foreign "C:idris_sdl3_restoreWindow,libsdl3-idris"
prim__restoreWindow : AnyPtr -> PrimIO Bits32

||| Requests SDL_SyncWindow on a live window.
|||
export
%foreign "C:idris_sdl3_syncWindow,libsdl3-idris"
prim__syncWindow : AnyPtr -> PrimIO Bits32

||| Changes a window setting using SDL_SetWindowFullscreen.
|||
export
%foreign "C:idris_sdl3_setWindowFullscreen,libsdl3-idris"
prim__setWindowFullscreen : AnyPtr -> Bits32 -> PrimIO Bits32

||| Changes a window setting using SDL_SetWindowResizable.
|||
export
%foreign "C:idris_sdl3_setWindowResizable,libsdl3-idris"
prim__setWindowResizable : AnyPtr -> Bits32 -> PrimIO Bits32

||| Changes a window setting using SDL_SetWindowBordered.
|||
export
%foreign "C:idris_sdl3_setWindowBordered,libsdl3-idris"
prim__setWindowBordered : AnyPtr -> Bits32 -> PrimIO Bits32

||| Changes a window setting using SDL_SetWindowAlwaysOnTop.
|||
export
%foreign "C:idris_sdl3_setWindowAlwaysOnTop,libsdl3-idris"
prim__setWindowAlwaysOnTop : AnyPtr -> Bits32 -> PrimIO Bits32

||| Changes a window setting using SDL_SetWindowFocusable.
|||
export
%foreign "C:idris_sdl3_setWindowFocusable,libsdl3-idris"
prim__setWindowFocusable : AnyPtr -> Bits32 -> PrimIO Bits32

||| Changes a window setting using SDL_SetWindowMouseGrab.
|||
export
%foreign "C:idris_sdl3_setWindowMouseGrab,libsdl3-idris"
prim__setWindowMouseGrab : AnyPtr -> Bits32 -> PrimIO Bits32

||| Changes a window setting using SDL_SetWindowKeyboardGrab.
|||
export
%foreign "C:idris_sdl3_setWindowKeyboardGrab,libsdl3-idris"
prim__setWindowKeyboardGrab : AnyPtr -> Bits32 -> PrimIO Bits32

||| Queries the boolean state via SDL_GetWindowMouseGrab.
|||
export
%foreign "C:idris_sdl3_windowMouseGrab,libsdl3-idris"
prim__windowMouseGrab : AnyPtr -> PrimIO Bits32

||| Queries the boolean state via SDL_GetWindowKeyboardGrab.
|||
export
%foreign "C:idris_sdl3_windowKeyboardGrab,libsdl3-idris"
prim__windowKeyboardGrab : AnyPtr -> PrimIO Bits32

||| Queries a floating-point window value via SDL_GetWindowPixelDensity.
|||
export
%foreign "C:idris_sdl3_windowPixelDensity,libsdl3-idris"
prim__windowPixelDensity : AnyPtr -> PrimIO Double

||| Queries a floating-point window value via SDL_GetWindowDisplayScale.
|||
export
%foreign "C:idris_sdl3_windowDisplayScale,libsdl3-idris"
prim__windowDisplayScale : AnyPtr -> PrimIO Double

||| Queries a floating-point window value via SDL_GetWindowOpacity.
|||
export
%foreign "C:idris_sdl3_windowOpacity,libsdl3-idris"
prim__windowOpacity : AnyPtr -> PrimIO Double

||| Sets the window opacity.
|||
export
%foreign "C:idris_sdl3_setWindowOpacity,libsdl3-idris"
prim__setWindowOpacity : AnyPtr -> Double -> PrimIO Bits32

||| Returns the window pixel format.
|||
export
%foreign "C:idris_sdl3_windowPixelFormat,libsdl3-idris"
prim__windowPixelFormat : AnyPtr -> PrimIO Bits32

||| Borrows the exclusive fullscreen mode or returns null for desktop mode.
|||
export
%foreign "C:idris_sdl3_windowFullscreenMode,libsdl3-idris"
prim__windowFullscreenMode : AnyPtr -> PrimIO AnyPtr

||| Selects desktop fullscreen without entering fullscreen.
|||
export
%foreign "C:idris_sdl3_setWindowDesktopMode,libsdl3-idris"
prim__setWindowDesktopMode : AnyPtr -> PrimIO Bits32

||| Resolves a fresh native mode and selects it for exclusive fullscreen.
|||
export
%foreign "C:idris_sdl3_setWindowClosestMode,libsdl3-idris"
prim__setWindowClosestMode : AnyPtr -> Bits32 -> Int64 -> Int64 -> Double -> Bits32 -> PrimIO Bits32

||| Requests minimum and maximum window aspect ratios.
|||
export
%foreign "C:idris_sdl3_setWindowAspectRatio,libsdl3-idris"
prim__setWindowAspectRatio : AnyPtr -> Double -> Double -> PrimIO Bits32

||| Copies the current minimum and maximum window aspect ratios.
|||
export
%foreign "C:idris_sdl3_windowAspectRatio,libsdl3-idris"
prim__windowAspectRatio : AnyPtr -> PrimIO AnyPtr

||| Reads an index from a floating-point snapshot.
|||
export
%foreign "C:idris_sdl3_snapshotDouble,libsdl3-idris"
prim__snapshotDouble : AnyPtr -> Bits32 -> PrimIO Double

||| Counts compiled-in rendering drivers.
|||
export
%foreign "C:idris_sdl3_renderDriverCount,libsdl3-idris"
prim__renderDriverCount : PrimIO Int64

||| Copies a rendering driver name.
|||
export
%foreign "C:idris_sdl3_renderDriver,libsdl3-idris"
prim__renderDriver : Int64 -> PrimIO (Ptr String)

||| Creates a renderer associated with the window.
|||
export
%foreign "C:idris_sdl3_createRenderer,libsdl3-idris"
prim__createRenderer : AnyPtr -> Bits32 -> String -> PrimIO AnyPtr

||| Destroys a renderer and its native children.
|||
export
%foreign "C:idris_sdl3_destroyRenderer,libsdl3-idris"
prim__destroyRenderer : AnyPtr -> PrimIO ()

||| Copies the renderer name.
|||
export
%foreign "C:idris_sdl3_rendererName,libsdl3-idris"
prim__rendererName : AnyPtr -> PrimIO (Ptr String)

||| Copies the output dimensions from SDL_GetRenderOutputSize.
|||
export
%foreign "C:idris_sdl3_renderOutputSize,libsdl3-idris"
prim__renderOutputSize : AnyPtr -> PrimIO AnyPtr

||| Copies the output dimensions from SDL_GetCurrentRenderOutputSize.
|||
export
%foreign "C:idris_sdl3_currentRenderOutputSize,libsdl3-idris"
prim__currentRenderOutputSize : AnyPtr -> PrimIO AnyPtr

||| Calls SDL_RenderClear.
|||
export
%foreign "C:idris_sdl3_renderClear,libsdl3-idris"
prim__renderClear : AnyPtr -> PrimIO Bits32

||| Calls SDL_RenderPresent.
|||
export
%foreign "C:idris_sdl3_renderPresent,libsdl3-idris"
prim__renderPresent : AnyPtr -> PrimIO Bits32

||| Calls SDL_FlushRenderer.
|||
export
%foreign "C:idris_sdl3_flushRenderer,libsdl3-idris"
prim__flushRenderer : AnyPtr -> PrimIO Bits32

||| Sets the draw color.
|||
export
%foreign "C:idris_sdl3_setRenderDrawColor,libsdl3-idris"
prim__setRenderDrawColor : AnyPtr -> Bits8 -> Bits8 -> Bits8 -> Bits8 -> PrimIO Bits32

||| Copies the current draw color.
|||
export
%foreign "C:idris_sdl3_renderDrawColor,libsdl3-idris"
prim__renderDrawColor : AnyPtr -> PrimIO AnyPtr

||| Draws using SDL_RenderPoint.
|||
export
%foreign "C:idris_sdl3_renderPoint,libsdl3-idris"
prim__renderPoint : AnyPtr -> Double -> Double -> PrimIO Bits32

||| Draws using SDL_RenderLine.
|||
export
%foreign "C:idris_sdl3_renderLine,libsdl3-idris"
prim__renderLine : AnyPtr -> Double -> Double -> Double -> Double -> PrimIO Bits32

||| Draws a rectangle using SDL_RenderRect.
|||
export
%foreign "C:idris_sdl3_renderRect,libsdl3-idris"
prim__renderRect : AnyPtr -> Bits32 -> Double -> Double -> Double -> Double -> PrimIO Bits32

||| Draws a rectangle using SDL_RenderFillRect.
|||
export
%foreign "C:idris_sdl3_renderFillRect,libsdl3-idris"
prim__renderFillRect : AnyPtr -> Bits32 -> Double -> Double -> Double -> Double -> PrimIO Bits32

||| Sets or resets a rectangle using SDL_SetRenderViewport.
|||
export
%foreign "C:idris_sdl3_setRenderViewport,libsdl3-idris"
prim__setRenderViewport : AnyPtr -> Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> PrimIO Bits32

||| Sets or resets a rectangle using SDL_SetRenderClipRect.
|||
export
%foreign "C:idris_sdl3_setRenderClipRect,libsdl3-idris"
prim__setRenderClipRect : AnyPtr -> Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> PrimIO Bits32

||| Copies the rectangle from SDL_GetRenderViewport.
|||
export
%foreign "C:idris_sdl3_renderViewport,libsdl3-idris"
prim__renderViewport : AnyPtr -> PrimIO AnyPtr

||| Copies the rectangle from SDL_GetRenderClipRect.
|||
export
%foreign "C:idris_sdl3_renderClipRect,libsdl3-idris"
prim__renderClipRect : AnyPtr -> PrimIO AnyPtr

||| Copies the rectangle from SDL_GetRenderSafeArea.
|||
export
%foreign "C:idris_sdl3_renderSafeArea,libsdl3-idris"
prim__renderSafeArea : AnyPtr -> PrimIO AnyPtr

||| Reports whether clipping is enabled.
|||
export
%foreign "C:idris_sdl3_renderClipEnabled,libsdl3-idris"
prim__renderClipEnabled : AnyPtr -> PrimIO Bits32

||| Sets coordinate scaling.
|||
export
%foreign "C:idris_sdl3_setRenderScale,libsdl3-idris"
prim__setRenderScale : AnyPtr -> Double -> Double -> PrimIO Bits32

||| Copies the coordinate scaling.
|||
export
%foreign "C:idris_sdl3_renderScale,libsdl3-idris"
prim__renderScale : AnyPtr -> PrimIO AnyPtr

||| Converts coordinates via SDL_RenderCoordinatesFromWindow.
|||
export
%foreign "C:idris_sdl3_renderCoordinatesFromWindow,libsdl3-idris"
prim__renderCoordinatesFromWindow : AnyPtr -> Double -> Double -> PrimIO AnyPtr

||| Converts coordinates via SDL_RenderCoordinatesToWindow.
|||
export
%foreign "C:idris_sdl3_renderCoordinatesToWindow,libsdl3-idris"
prim__renderCoordinatesToWindow : AnyPtr -> Double -> Double -> PrimIO AnyPtr

||| Sets the logical output resolution and presentation policy.
|||
export
%foreign "C:idris_sdl3_setRenderLogicalPresentation,libsdl3-idris"
prim__setRenderLogicalPresentation : AnyPtr -> Int64 -> Int64 -> Bits32 -> PrimIO Bits32

||| Copies the logical presentation state.
|||
export
%foreign "C:idris_sdl3_renderLogicalPresentation,libsdl3-idris"
prim__renderLogicalPresentation : AnyPtr -> PrimIO AnyPtr

||| Sets the vertical synchronization interval.
|||
export
%foreign "C:idris_sdl3_setRenderVSync,libsdl3-idris"
prim__setRenderVSync : AnyPtr -> Int64 -> PrimIO Bits32

||| Copies the vertical synchronization interval.
|||
export
%foreign "C:idris_sdl3_renderVSync,libsdl3-idris"
prim__renderVSync : AnyPtr -> PrimIO AnyPtr

||| Resolves a standard blend mode from native headers.
|||
export
%foreign "C:idris_sdl3_blendMode,libsdl3-idris"
prim__blendMode : Bits32 -> PrimIO Bits32

||| Sets a native blend mode.
|||
export
%foreign "C:idris_sdl3_setRenderDrawBlendMode,libsdl3-idris"
prim__setRenderDrawBlendMode : AnyPtr -> Bits32 -> PrimIO Bits32

||| Copies a native blend mode.
|||
export
%foreign "C:idris_sdl3_renderDrawBlendMode,libsdl3-idris"
prim__renderDrawBlendMode : AnyPtr -> PrimIO AnyPtr

||| Sets a native blend mode.
|||
export
%foreign "C:idris_sdl3_setTextureBlendMode,libsdl3-idris"
prim__setTextureBlendMode : AnyPtr -> Bits32 -> PrimIO Bits32

||| Copies a native blend mode.
|||
export
%foreign "C:idris_sdl3_textureBlendMode,libsdl3-idris"
prim__textureBlendMode : AnyPtr -> PrimIO AnyPtr

||| Resolves a packed byte-order pixel format.
|||
export
%foreign "C:idris_sdl3_packedPixelFormat,libsdl3-idris"
prim__packedPixelFormat : Bits32 -> PrimIO Bits32

||| Creates an owned texture for one renderer.
|||
export
%foreign "C:idris_sdl3_createTexture,libsdl3-idris"
prim__createTexture : AnyPtr -> Bits32 -> Bits32 -> Int64 -> Int64 -> PrimIO AnyPtr

||| Destroys an owned texture.
|||
export
%foreign "C:idris_sdl3_destroyTexture,libsdl3-idris"
prim__destroyTexture : AnyPtr -> PrimIO ()

||| Copies the native texture dimensions.
|||
export
%foreign "C:idris_sdl3_textureSize,libsdl3-idris"
prim__textureSize : AnyPtr -> PrimIO AnyPtr

||| Sets texture RGB modulation.
|||
export
%foreign "C:idris_sdl3_setTextureColorMod,libsdl3-idris"
prim__setTextureColorMod : AnyPtr -> Bits8 -> Bits8 -> Bits8 -> PrimIO Bits32

||| Copies texture RGB modulation.
|||
export
%foreign "C:idris_sdl3_textureColorMod,libsdl3-idris"
prim__textureColorMod : AnyPtr -> PrimIO AnyPtr

||| Sets texture alpha modulation.
|||
export
%foreign "C:idris_sdl3_setTextureAlphaMod,libsdl3-idris"
prim__setTextureAlphaMod : AnyPtr -> Bits8 -> PrimIO Bits32

||| Copies texture alpha modulation.
|||
export
%foreign "C:idris_sdl3_textureAlphaMod,libsdl3-idris"
prim__textureAlphaMod : AnyPtr -> PrimIO AnyPtr

||| Sets nearest or linear filtering.
|||
export
%foreign "C:idris_sdl3_setTextureScaleMode,libsdl3-idris"
prim__setTextureScaleMode : AnyPtr -> Bits32 -> PrimIO Bits32

||| Copies a normalized texture scale mode.
|||
export
%foreign "C:idris_sdl3_textureScaleMode,libsdl3-idris"
prim__textureScaleMode : AnyPtr -> PrimIO AnyPtr

||| Uploads checked packed rows through update or a synchronous lock and unlock.
|||
export
%foreign "C:idris_sdl3_uploadTexture,libsdl3-idris"
prim__uploadTexture : AnyPtr -> Int64 -> Int64 -> Int64 -> Int64 -> AnyPtr -> Bits64 -> Int64 -> Bits32 -> PrimIO Bits32

||| Checks renderer ownership.
|||
export
%foreign "C:idris_sdl3_textureBelongsTo,libsdl3-idris"
prim__textureBelongsTo : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Borrows the current target or returns null for the window.
|||
export
%foreign "C:idris_sdl3_renderTarget,libsdl3-idris"
prim__renderTarget : AnyPtr -> PrimIO AnyPtr

||| Selects a texture or the window for rendering.
|||
export
%foreign "C:idris_sdl3_setRenderTarget,libsdl3-idris"
prim__setRenderTarget : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Selects the default window target.
|||
export
%foreign "C:idris_sdl3_setWindowRenderTarget,libsdl3-idris"
prim__setWindowRenderTarget : AnyPtr -> PrimIO Bits32

||| Copies a texture or subrectangle.
|||
export
%foreign "C:idris_sdl3_renderTexture,libsdl3-idris"
prim__renderTexture : AnyPtr -> AnyPtr -> Bits32 -> Double -> Double -> Double -> Double -> Bits32 -> Double -> Double -> Double -> Double -> PrimIO Bits32

||| Copies a rotated or flipped texture.
|||
export
%foreign "C:idris_sdl3_renderTextureRotated,libsdl3-idris"
prim__renderTextureRotated : AnyPtr -> AnyPtr -> Bits32 -> Double -> Double -> Double -> Double -> Bits32 -> Double -> Double -> Double -> Double -> Double -> Bits32 -> Double -> Double -> Bits32 -> PrimIO Bits32

||| Reads one actual render pixel into a copied RGBA snapshot.
|||
export
%foreign "C:idris_sdl3_readRenderPixel,libsdl3-idris"
prim__readRenderPixel : AnyPtr -> Int64 -> Int64 -> PrimIO AnyPtr

||| Allocates an owned native vertex array.
|||
export
%foreign "C:idris_sdl3_allocateVertices,libsdl3-idris"
prim__allocateVertices : Bits64 -> PrimIO AnyPtr

||| Writes a native vertex at a caller-validated index.
|||
export
%foreign "C:idris_sdl3_setVertex,libsdl3-idris"
prim__setVertex : AnyPtr -> Bits32 -> Double -> Double -> Bits8 -> Bits8 -> Bits8 -> Bits8 -> Double -> Double -> PrimIO Bits32

||| Draws unindexed colored triangles.
|||
export
%foreign "C:idris_sdl3_renderGeometry,libsdl3-idris"
prim__renderGeometry : AnyPtr -> AnyPtr -> Int64 -> PrimIO Bits32

||| Draws unindexed textured triangles.
|||
export
%foreign "C:idris_sdl3_renderTexturedGeometry,libsdl3-idris"
prim__renderTexturedGeometry : AnyPtr -> AnyPtr -> AnyPtr -> Int64 -> PrimIO Bits32

||| Allocates a native array of SDL_FPoint.
|||
export
%foreign "C:idris_sdl3_allocatePoints,libsdl3-idris"
prim__allocatePoints : Bits64 -> PrimIO AnyPtr

||| Writes one SDL_FPoint at a caller-validated index.
|||
export
%foreign "C:idris_sdl3_writePoint,libsdl3-idris"
prim__writePoint : AnyPtr -> Bits32 -> Double -> Double -> PrimIO Bits32

||| Allocates a native array of SDL_FRect.
|||
export
%foreign "C:idris_sdl3_allocateRects,libsdl3-idris"
prim__allocateRects : Bits64 -> PrimIO AnyPtr

||| Writes one SDL_FRect at a caller-validated index.
|||
export
%foreign "C:idris_sdl3_writeRect,libsdl3-idris"
prim__writeRect : AnyPtr -> Bits32 -> Double -> Double -> Double -> Double -> PrimIO Bits32

||| Draws a native array using SDL_RenderPoints.
|||
export
%foreign "C:idris_sdl3_renderPoints,libsdl3-idris"
prim__renderPoints : AnyPtr -> AnyPtr -> Int64 -> PrimIO Bits32

||| Draws a native array using SDL_RenderLines.
|||
export
%foreign "C:idris_sdl3_renderLines,libsdl3-idris"
prim__renderLines : AnyPtr -> AnyPtr -> Int64 -> PrimIO Bits32

||| Draws a native array using SDL_RenderRects.
|||
export
%foreign "C:idris_sdl3_renderRects,libsdl3-idris"
prim__renderRects : AnyPtr -> AnyPtr -> Int64 -> PrimIO Bits32

||| Draws a native array using SDL_RenderFillRects.
|||
export
%foreign "C:idris_sdl3_renderFillRects,libsdl3-idris"
prim__renderFillRects : AnyPtr -> AnyPtr -> Int64 -> PrimIO Bits32

||| Resolves a native surface format.
|||
export
%foreign "C:idris_sdl3_surfaceFormat,libsdl3-idris"
prim__surfaceFormat : Bits32 -> PrimIO Bits32

||| Copies the native pixel format name.
|||
export
%foreign "C:idris_sdl3_pixelFormatName,libsdl3-idris"
prim__pixelFormatName : Bits32 -> PrimIO (Ptr String)

||| Copies pixel format metadata without exposing cached pointers.
|||
export
%foreign "C:idris_sdl3_pixelFormatInfo,libsdl3-idris"
prim__pixelFormatInfo : Bits32 -> PrimIO AnyPtr

||| Maps RGBA to a packed native pixel value.
|||
export
%foreign "C:idris_sdl3_mapPixelRGBA,libsdl3-idris"
prim__mapPixelRGBA : Bits32 -> Bits8 -> Bits8 -> Bits8 -> Bits8 -> PrimIO AnyPtr

||| Decodes a packed native pixel value.
|||
export
%foreign "C:idris_sdl3_unmapPixelRGBA,libsdl3-idris"
prim__unmapPixelRGBA : Bits32 -> Bits32 -> PrimIO AnyPtr

||| Creates an owned CPU surface.
|||
export
%foreign "C:idris_sdl3_createSurface,libsdl3-idris"
prim__createSurface : Int64 -> Int64 -> Bits32 -> PrimIO AnyPtr

||| Destroys an owned surface.
|||
export
%foreign "C:idris_sdl3_destroySurface,libsdl3-idris"
prim__destroySurface : AnyPtr -> PrimIO ()

||| Copies surface dimensions, pitch and native format.
|||
export
%foreign "C:idris_sdl3_surfaceInfo,libsdl3-idris"
prim__surfaceInfo : AnyPtr -> PrimIO AnyPtr

||| Creates a duplicate surface.
|||
export
%foreign "C:idris_sdl3_duplicateSurface,libsdl3-idris"
prim__duplicateSurface : AnyPtr -> PrimIO AnyPtr

||| Converts a surface into a new owned surface.
|||
export
%foreign "C:idris_sdl3_convertSurface,libsdl3-idris"
prim__convertSurface : AnyPtr -> Bits32 -> PrimIO AnyPtr

||| Creates a scaled surface.
|||
export
%foreign "C:idris_sdl3_scaleSurface,libsdl3-idris"
prim__scaleSurface : AnyPtr -> Int64 -> Int64 -> Bits32 -> PrimIO AnyPtr

||| Loads a BMP into an owned surface.
|||
export
%foreign "C:idris_sdl3_loadSurfaceBMP,libsdl3-idris"
prim__loadSurfaceBMP : String -> PrimIO AnyPtr

||| Saves a surface to a BMP file.
|||
export
%foreign "C:idris_sdl3_saveSurfaceBMP,libsdl3-idris"
prim__saveSurfaceBMP : AnyPtr -> String -> PrimIO Bits32

||| Reads one surface pixel as RGBA.
|||
export
%foreign "C:idris_sdl3_readSurfacePixel,libsdl3-idris"
prim__readSurfacePixel : AnyPtr -> Int64 -> Int64 -> PrimIO AnyPtr

||| Writes one surface pixel as RGBA.
|||
export
%foreign "C:idris_sdl3_writeSurfacePixel,libsdl3-idris"
prim__writeSurfacePixel : AnyPtr -> Int64 -> Int64 -> Bits8 -> Bits8 -> Bits8 -> Bits8 -> PrimIO Bits32

||| Maps a color using the live surface format and palette.
|||
export
%foreign "C:idris_sdl3_mapSurfaceRGBA,libsdl3-idris"
prim__mapSurfaceRGBA : AnyPtr -> Bits8 -> Bits8 -> Bits8 -> Bits8 -> PrimIO AnyPtr

||| Fills a surface rectangle with a mapped pixel.
|||
export
%foreign "C:idris_sdl3_fillSurfaceRect,libsdl3-idris"
prim__fillSurfaceRect : AnyPtr -> Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> Bits32 -> PrimIO Bits32

||| Copies the current clipping rectangle.
|||
export
%foreign "C:idris_sdl3_surfaceClipRect,libsdl3-idris"
prim__surfaceClipRect : AnyPtr -> PrimIO AnyPtr

||| Returns whether the clipping rectangle intersects the surface.
|||
export
%foreign "C:idris_sdl3_setSurfaceClipRect,libsdl3-idris"
prim__setSurfaceClipRect : AnyPtr -> Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> PrimIO Bits32

||| Blits into a destination point with native clipping.
|||
export
%foreign "C:idris_sdl3_blitSurface,libsdl3-idris"
prim__blitSurface : AnyPtr -> AnyPtr -> Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> PrimIO Bits32

||| Blits and scales with native clipping.
|||
export
%foreign "C:idris_sdl3_blitSurfaceScaled,libsdl3-idris"
prim__blitSurfaceScaled : AnyPtr -> AnyPtr -> Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> Bits32 -> PrimIO Bits32

||| Flips surface pixels in place.
|||
export
%foreign "C:idris_sdl3_flipSurface,libsdl3-idris"
prim__flipSurface : AnyPtr -> Bits32 -> PrimIO Bits32

||| Sets the RLE acceleration hint.
|||
export
%foreign "C:idris_sdl3_setSurfaceRLE,libsdl3-idris"
prim__setSurfaceRLE : AnyPtr -> Bits32 -> PrimIO Bits32

||| Checks the RLE acceleration hint.
|||
export
%foreign "C:idris_sdl3_surfaceHasRLE,libsdl3-idris"
prim__surfaceHasRLE : AnyPtr -> PrimIO Bits32

||| Sets the surface blend mode.
|||
export
%foreign "C:idris_sdl3_setSurfaceBlendMode,libsdl3-idris"
prim__setSurfaceBlendMode : AnyPtr -> Bits32 -> PrimIO Bits32

||| Copies the surface blend mode.
|||
export
%foreign "C:idris_sdl3_surfaceBlendMode,libsdl3-idris"
prim__surfaceBlendMode : AnyPtr -> PrimIO AnyPtr

||| Sets the RGB modulation.
|||
export
%foreign "C:idris_sdl3_setSurfaceColorMod,libsdl3-idris"
prim__setSurfaceColorMod : AnyPtr -> Bits8 -> Bits8 -> Bits8 -> PrimIO Bits32

||| Copies the RGB modulation.
|||
export
%foreign "C:idris_sdl3_surfaceColorMod,libsdl3-idris"
prim__surfaceColorMod : AnyPtr -> PrimIO AnyPtr

||| Sets the alpha modulation.
|||
export
%foreign "C:idris_sdl3_setSurfaceAlphaMod,libsdl3-idris"
prim__setSurfaceAlphaMod : AnyPtr -> Bits8 -> PrimIO Bits32

||| Copies the alpha modulation.
|||
export
%foreign "C:idris_sdl3_surfaceAlphaMod,libsdl3-idris"
prim__surfaceAlphaMod : AnyPtr -> PrimIO AnyPtr

||| Sets or disables a mapped color key.
|||
export
%foreign "C:idris_sdl3_setSurfaceColorKey,libsdl3-idris"
prim__setSurfaceColorKey : AnyPtr -> Bits32 -> Bits32 -> PrimIO Bits32

||| Snapshots the optional color key.
|||
export
%foreign "C:idris_sdl3_surfaceColorKey,libsdl3-idris"
prim__surfaceColorKey : AnyPtr -> PrimIO AnyPtr

||| Queries the native surface colorspace.
|||
export
%foreign "C:idris_sdl3_surfaceColorspace,libsdl3-idris"
prim__surfaceColorspace : AnyPtr -> PrimIO Bits32

||| Sets colorspace metadata without converting pixels.
|||
export
%foreign "C:idris_sdl3_setSurfaceColorspace,libsdl3-idris"
prim__setSurfaceColorspace : AnyPtr -> Bits32 -> PrimIO Bits32

||| Creates an owned palette reference.
|||
export
%foreign "C:idris_sdl3_createPalette,libsdl3-idris"
prim__createPalette : Int64 -> PrimIO AnyPtr

||| Releases an owned palette reference.
|||
export
%foreign "C:idris_sdl3_destroyPalette,libsdl3-idris"
prim__destroyPalette : AnyPtr -> PrimIO ()

||| Queries palette size.
|||
export
%foreign "C:idris_sdl3_paletteCount,libsdl3-idris"
prim__paletteCount : AnyPtr -> PrimIO Int64

||| Copies one palette entry.
|||
export
%foreign "C:idris_sdl3_paletteColor,libsdl3-idris"
prim__paletteColor : AnyPtr -> Int64 -> PrimIO AnyPtr

||| Sets one palette entry.
|||
export
%foreign "C:idris_sdl3_setPaletteColor,libsdl3-idris"
prim__setPaletteColor : AnyPtr -> Int64 -> Bits8 -> Bits8 -> Bits8 -> Bits8 -> PrimIO Bits32

||| Attaches a reference-counted palette to a surface.
|||
export
%foreign "C:idris_sdl3_setSurfacePalette,libsdl3-idris"
prim__setSurfacePalette : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Queries the attached palette length or zero.
|||
export
%foreign "C:idris_sdl3_surfacePaletteCount,libsdl3-idris"
prim__surfacePaletteCount : AnyPtr -> PrimIO Int64

||| Copies a surface palette entry.
|||
export
%foreign "C:idris_sdl3_surfacePaletteColor,libsdl3-idris"
prim__surfacePaletteColor : AnyPtr -> Int64 -> PrimIO AnyPtr

||| Copies whole byte-addressable surface rows under a synchronous lock.
|||
export
%foreign "C:idris_sdl3_surfaceCopyRows,libsdl3-idris"
prim__surfaceCopyRows : AnyPtr -> AnyPtr -> Bits64 -> Int64 -> Bits32 -> PrimIO Bits32

||| Creates an independent static texture from a live surface.
|||
export
%foreign "C:idris_sdl3_createTextureFromSurface,libsdl3-idris"
prim__createTextureFromSurface : AnyPtr -> AnyPtr -> PrimIO AnyPtr

||| Reads the current rendering target into an owned surface.
|||
export
%foreign "C:idris_sdl3_renderReadSurface,libsdl3-idris"
prim__renderReadSurface : AnyPtr -> Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> PrimIO AnyPtr

||| Converts checked nonoverlapping packed pixel buffers.
|||
export
%foreign "C:idris_sdl3_convertPixelBuffer,libsdl3-idris"
prim__convertPixelBuffer : Int64 -> Int64 -> Bits32 -> AnyPtr -> Bits64 -> Int64 -> Bits32 -> AnyPtr -> Bits64 -> Int64 -> PrimIO Bits32

||| Premultiplies surface alpha in place.
|||
export
%foreign "C:idris_sdl3_premultiplySurfaceAlpha,libsdl3-idris"
prim__premultiplySurfaceAlpha : AnyPtr -> Bits32 -> PrimIO Bits32

||| Creates a format and colorspace converted surface.
|||
export
%foreign "C:idris_sdl3_convertSurfaceColorspace,libsdl3-idris"
prim__convertSurfaceColorspace : AnyPtr -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Queries the actual native texture format.
|||
export
%foreign "C:idris_sdl3_texturePixelFormat,libsdl3-idris"
prim__texturePixelFormat : AnyPtr -> PrimIO Bits32

||| Resolves named native colorspaces.
|||
export
%foreign "C:idris_sdl3_namedColorspace,libsdl3-idris"
prim__namedColorspace : Bits32 -> PrimIO Bits32

||| Resolves the exact native event type for a supported kind.
|||
export
%foreign "C:idris_sdl3_eventKindCode,libsdl3-idris"
prim__eventKindCode : Bits32 -> PrimIO Bits32

||| Returns the lowest native event type.
|||
export
%foreign "C:idris_sdl3_eventFirst,libsdl3-idris"
prim__eventFirst : PrimIO Bits32

||| Returns the highest native event type.
|||
export
%foreign "C:idris_sdl3_eventLast,libsdl3-idris"
prim__eventLast : PrimIO Bits32

||| Retrieves an owned normalized event snapshot, or an empty snapshot.
|||
export
%foreign "C:idris_sdl3_retrieveEvent,libsdl3-idris"
prim__retrieveEvent : Bits32 -> Int64 -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Releases copied event strings and snapshot storage.
|||
export
%foreign "C:idris_sdl3_destroyEventSnapshot,libsdl3-idris"
prim__destroyEventSnapshot : AnyPtr -> PrimIO ()

||| Reads event snapshot metadata.
|||
export
%foreign "C:idris_sdl3_eventSnapshotStatus,libsdl3-idris"
prim__eventSnapshotStatus : AnyPtr -> PrimIO Bits32

||| Reads event snapshot metadata.
|||
export
%foreign "C:idris_sdl3_eventSnapshotType,libsdl3-idris"
prim__eventSnapshotType : AnyPtr -> PrimIO Bits32

||| Reads event snapshot metadata.
|||
export
%foreign "C:idris_sdl3_eventSnapshotTag,libsdl3-idris"
prim__eventSnapshotTag : AnyPtr -> PrimIO Bits32

||| Reads event snapshot metadata.
|||
export
%foreign "C:idris_sdl3_eventSnapshotFamily,libsdl3-idris"
prim__eventSnapshotFamily : AnyPtr -> PrimIO Bits32

||| Reads event snapshot metadata.
|||
export
%foreign "C:idris_sdl3_eventSnapshotListCount,libsdl3-idris"
prim__eventSnapshotListCount : AnyPtr -> PrimIO Bits32

||| Reads the event timestamp in nanoseconds.
|||
export
%foreign "C:idris_sdl3_eventSnapshotTimestamp,libsdl3-idris"
prim__eventSnapshotTimestamp : AnyPtr -> PrimIO Bits64

||| Reads an integer event field.
|||
export
%foreign "C:idris_sdl3_eventSnapshotInt,libsdl3-idris"
prim__eventSnapshotInt : AnyPtr -> Bits32 -> PrimIO Bits64

||| Reads a floating event field.
|||
export
%foreign "C:idris_sdl3_eventSnapshotFloat,libsdl3-idris"
prim__eventSnapshotFloat : AnyPtr -> Bits32 -> PrimIO Double

||| Borrows a string from the owned event snapshot.
|||
export
%foreign "C:idris_sdl3_eventSnapshotText,libsdl3-idris"
prim__eventSnapshotText : AnyPtr -> Bits32 -> PrimIO (Ptr String)

||| Borrows a list entry from the owned event snapshot.
|||
export
%foreign "C:idris_sdl3_eventSnapshotListText,libsdl3-idris"
prim__eventSnapshotListText : AnyPtr -> Bits32 -> PrimIO (Ptr String)

||| Pumps pending system events on the main thread.
|||
export
%foreign "C:idris_sdl3_pumpEvents,libsdl3-idris"
prim__pumpEvents : PrimIO ()

||| Counts queued events in an inclusive range without pumping.
|||
export
%foreign "C:idris_sdl3_countEvents,libsdl3-idris"
prim__countEvents : Bits32 -> Bits32 -> PrimIO Int64

||| Checks for queued events in an inclusive range.
|||
export
%foreign "C:idris_sdl3_hasEvents,libsdl3-idris"
prim__hasEvents : Bits32 -> Bits32 -> PrimIO Bits32

||| Flushes queued events in an inclusive range.
|||
export
%foreign "C:idris_sdl3_flushEvents,libsdl3-idris"
prim__flushEvents : Bits32 -> Bits32 -> PrimIO ()

||| Sets native event generation state.
|||
export
%foreign "C:idris_sdl3_setEventEnabled,libsdl3-idris"
prim__setEventEnabled : Bits32 -> Bits32 -> PrimIO ()

||| Queries native event generation state.
|||
export
%foreign "C:idris_sdl3_eventEnabled,libsdl3-idris"
prim__eventEnabled : Bits32 -> PrimIO Bits32

||| Allocates one application-specific event type.
|||
export
%foreign "C:idris_sdl3_registerUserEvent,libsdl3-idris"
prim__registerUserEvent : PrimIO Bits32

||| Pushes a pointer-free registered user event.
|||
export
%foreign "C:idris_sdl3_pushUserEvent,libsdl3-idris"
prim__pushUserEvent : Bits32 -> Bits32 -> Int64 -> PrimIO Bits32

||| Pushes a synthetic quit request.
|||
export
%foreign "C:idris_sdl3_pushQuitEvent,libsdl3-idris"
prim__pushQuitEvent : PrimIO Bits32

||| Copies a keycode name.
|||
export
%foreign "C:idris_sdl3_keyName,libsdl3-idris"
prim__keyName : Bits32 -> PrimIO (Ptr String)

||| Copies a physical scancode name.
|||
export
%foreign "C:idris_sdl3_scancodeName,libsdl3-idris"
prim__scancodeName : Bits32 -> PrimIO (Ptr String)

||| Resolves a keycode by name or zero for unknown.
|||
export
%foreign "C:idris_sdl3_keyFromName,libsdl3-idris"
prim__keyFromName : String -> PrimIO Bits32

||| Resolves a physical scancode by name or zero for unknown.
|||
export
%foreign "C:idris_sdl3_scancodeFromName,libsdl3-idris"
prim__scancodeFromName : String -> PrimIO Bits32

||| Queries current native key modifier bits.
|||
export
%foreign "C:idris_sdl3_modifierState,libsdl3-idris"
prim__modifierState : PrimIO Bits32

||| Resolves a native key modifier mask.
|||
export
%foreign "C:idris_sdl3_modifierMask,libsdl3-idris"
prim__modifierMask : Bits32 -> PrimIO Bits32

||| Reads a bounded keyboard-state entry.
|||
export
%foreign "C:idris_sdl3_keyPressed,libsdl3-idris"
prim__keyPressed : Bits32 -> PrimIO Int64

||| Copies mouse coordinates or consumed relative deltas and button state.
|||
export
%foreign "C:idris_sdl3_mouseState,libsdl3-idris"
prim__mouseState : Bits32 -> PrimIO AnyPtr

||| Invokes SDL_StartTextInput for a live window.
|||
export
%foreign "C:idris_sdl3_startTextInput,libsdl3-idris"
prim__startTextInput : AnyPtr -> PrimIO Bits32

||| Invokes SDL_StopTextInput for a live window.
|||
export
%foreign "C:idris_sdl3_stopTextInput,libsdl3-idris"
prim__stopTextInput : AnyPtr -> PrimIO Bits32

||| Invokes SDL_ClearComposition for a live window.
|||
export
%foreign "C:idris_sdl3_clearComposition,libsdl3-idris"
prim__clearComposition : AnyPtr -> PrimIO Bits32

||| Invokes SDL_TextInputActive for a live window.
|||
export
%foreign "C:idris_sdl3_textInputActive,libsdl3-idris"
prim__textInputActive : AnyPtr -> PrimIO Bits32

||| Sets the IME text input area and cursor offset.
|||
export
%foreign "C:idris_sdl3_setTextInputArea,libsdl3-idris"
prim__setTextInputArea : AnyPtr -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> PrimIO Bits32

||| Gets an owned SDL joystick identifier array.
|||
export
%foreign "C:idris_sdl3_joystickDeviceList,libsdl3-idris"
prim__joystickDeviceList : PrimIO AnyPtr

||| Counts the joystick identifiers.
|||
export
%foreign "C:idris_sdl3_joystickDeviceCount,libsdl3-idris"
prim__joystickDeviceCount : AnyPtr -> PrimIO Bits32

||| Reads one joystick identifier from a live array.
|||
export
%foreign "C:idris_sdl3_joystickDeviceAt,libsdl3-idris"
prim__joystickDeviceAt : AnyPtr -> Bits32 -> PrimIO Bits64

||| Gets an owned SDL gamepad identifier array.
|||
export
%foreign "C:idris_sdl3_gamepadDeviceList,libsdl3-idris"
prim__gamepadDeviceList : PrimIO AnyPtr

||| Counts the gamepad identifiers.
|||
export
%foreign "C:idris_sdl3_gamepadDeviceCount,libsdl3-idris"
prim__gamepadDeviceCount : AnyPtr -> PrimIO Bits32

||| Reads one gamepad identifier from a live array.
|||
export
%foreign "C:idris_sdl3_gamepadDeviceAt,libsdl3-idris"
prim__gamepadDeviceAt : AnyPtr -> Bits32 -> PrimIO Bits64

||| Gets an owned SDL haptic identifier array.
|||
export
%foreign "C:idris_sdl3_hapticDeviceList,libsdl3-idris"
prim__hapticDeviceList : PrimIO AnyPtr

||| Counts the haptic identifiers.
|||
export
%foreign "C:idris_sdl3_hapticDeviceCount,libsdl3-idris"
prim__hapticDeviceCount : AnyPtr -> PrimIO Bits32

||| Reads one haptic identifier from a live array.
|||
export
%foreign "C:idris_sdl3_hapticDeviceAt,libsdl3-idris"
prim__hapticDeviceAt : AnyPtr -> Bits32 -> PrimIO Bits64

||| Gets an owned SDL sensor identifier array.
|||
export
%foreign "C:idris_sdl3_sensorDeviceList,libsdl3-idris"
prim__sensorDeviceList : PrimIO AnyPtr

||| Counts the sensor identifiers.
|||
export
%foreign "C:idris_sdl3_sensorDeviceCount,libsdl3-idris"
prim__sensorDeviceCount : AnyPtr -> PrimIO Bits32

||| Reads one sensor identifier from a live array.
|||
export
%foreign "C:idris_sdl3_sensorDeviceAt,libsdl3-idris"
prim__sensorDeviceAt : AnyPtr -> Bits32 -> PrimIO Bits64

||| Gets an owned SDL touch identifier array.
|||
export
%foreign "C:idris_sdl3_touchDeviceList,libsdl3-idris"
prim__touchDeviceList : PrimIO AnyPtr

||| Counts the touch identifiers.
|||
export
%foreign "C:idris_sdl3_touchDeviceCount,libsdl3-idris"
prim__touchDeviceCount : AnyPtr -> PrimIO Bits32

||| Reads one touch identifier from a live array.
|||
export
%foreign "C:idris_sdl3_touchDeviceAt,libsdl3-idris"
prim__touchDeviceAt : AnyPtr -> Bits32 -> PrimIO Bits64

||| Opens an owned joystick.
|||
export
%foreign "C:idris_sdl3_openJoystick,libsdl3-idris"
prim__openJoystick : Bits32 -> PrimIO AnyPtr

||| Closes an owned joystick.
|||
export
%foreign "C:idris_sdl3_closeJoystick,libsdl3-idris"
prim__closeJoystick : AnyPtr -> PrimIO ()

||| Gets the joystick instance identifier.
|||
export
%foreign "C:idris_sdl3_joystickID,libsdl3-idris"
prim__joystickID : AnyPtr -> PrimIO Bits32

||| Copies the joystick name.
|||
export
%foreign "C:idris_sdl3_joystickName,libsdl3-idris"
prim__joystickName : AnyPtr -> PrimIO (Ptr String)

||| Copies the joystick name before opening.
|||
export
%foreign "C:idris_sdl3_joystickNameForID,libsdl3-idris"
prim__joystickNameForID : Bits32 -> PrimIO (Ptr String)

||| Opens an owned gamepad.
|||
export
%foreign "C:idris_sdl3_openGamepad,libsdl3-idris"
prim__openGamepad : Bits32 -> PrimIO AnyPtr

||| Closes an owned gamepad.
|||
export
%foreign "C:idris_sdl3_closeGamepad,libsdl3-idris"
prim__closeGamepad : AnyPtr -> PrimIO ()

||| Gets the gamepad instance identifier.
|||
export
%foreign "C:idris_sdl3_gamepadID,libsdl3-idris"
prim__gamepadID : AnyPtr -> PrimIO Bits32

||| Copies the gamepad name.
|||
export
%foreign "C:idris_sdl3_gamepadName,libsdl3-idris"
prim__gamepadName : AnyPtr -> PrimIO (Ptr String)

||| Copies the gamepad name before opening.
|||
export
%foreign "C:idris_sdl3_gamepadNameForID,libsdl3-idris"
prim__gamepadNameForID : Bits32 -> PrimIO (Ptr String)

||| Opens an owned sensor.
|||
export
%foreign "C:idris_sdl3_openSensor,libsdl3-idris"
prim__openSensor : Bits32 -> PrimIO AnyPtr

||| Closes an owned sensor.
|||
export
%foreign "C:idris_sdl3_closeSensor,libsdl3-idris"
prim__closeSensor : AnyPtr -> PrimIO ()

||| Gets the sensor instance identifier.
|||
export
%foreign "C:idris_sdl3_sensorID,libsdl3-idris"
prim__sensorID : AnyPtr -> PrimIO Bits32

||| Copies the sensor name.
|||
export
%foreign "C:idris_sdl3_sensorName,libsdl3-idris"
prim__sensorName : AnyPtr -> PrimIO (Ptr String)

||| Copies the sensor name before opening.
|||
export
%foreign "C:idris_sdl3_sensorNameForID,libsdl3-idris"
prim__sensorNameForID : Bits32 -> PrimIO (Ptr String)

||| Opens an owned haptic.
|||
export
%foreign "C:idris_sdl3_openHaptic,libsdl3-idris"
prim__openHaptic : Bits32 -> PrimIO AnyPtr

||| Closes an owned haptic.
|||
export
%foreign "C:idris_sdl3_closeHaptic,libsdl3-idris"
prim__closeHaptic : AnyPtr -> PrimIO ()

||| Gets the haptic instance identifier.
|||
export
%foreign "C:idris_sdl3_hapticID,libsdl3-idris"
prim__hapticID : AnyPtr -> PrimIO Bits32

||| Copies the haptic name.
|||
export
%foreign "C:idris_sdl3_hapticName,libsdl3-idris"
prim__hapticName : AnyPtr -> PrimIO (Ptr String)

||| Copies the haptic name before opening.
|||
export
%foreign "C:idris_sdl3_hapticNameForID,libsdl3-idris"
prim__hapticNameForID : Bits32 -> PrimIO (Ptr String)

||| Copies the joystick path when available.
|||
export
%foreign "C:idris_sdl3_joystickPath,libsdl3-idris"
prim__joystickPath : AnyPtr -> PrimIO (Ptr String)

||| Copies the joystick serial when available.
|||
export
%foreign "C:idris_sdl3_joystickSerial,libsdl3-idris"
prim__joystickSerial : AnyPtr -> PrimIO (Ptr String)

||| Reads joystick vendor, zero means unavailable.
|||
export
%foreign "C:idris_sdl3_joystickVendor,libsdl3-idris"
prim__joystickVendor : AnyPtr -> PrimIO Bits32

||| Reads joystick product, zero means unavailable.
|||
export
%foreign "C:idris_sdl3_joystickProduct,libsdl3-idris"
prim__joystickProduct : AnyPtr -> PrimIO Bits32

||| Reads joystick productversion, zero means unavailable.
|||
export
%foreign "C:idris_sdl3_joystickProductVersion,libsdl3-idris"
prim__joystickProductVersion : AnyPtr -> PrimIO Bits32

||| Reads joystick firmwareversion, zero means unavailable.
|||
export
%foreign "C:idris_sdl3_joystickFirmwareVersion,libsdl3-idris"
prim__joystickFirmwareVersion : AnyPtr -> PrimIO Bits32

||| Reads the native joystick type.
|||
export
%foreign "C:idris_sdl3_joystickType,libsdl3-idris"
prim__joystickType : AnyPtr -> PrimIO Int64

||| Checks whether the joystick is connected.
|||
export
%foreign "C:idris_sdl3_joystickConnected,libsdl3-idris"
prim__joystickConnected : AnyPtr -> PrimIO Bits32

||| Reads the player index or -1.
|||
export
%foreign "C:idris_sdl3_joystickPlayerIndex,libsdl3-idris"
prim__joystickPlayerIndex : AnyPtr -> PrimIO Int64

||| Sets the player index or clears it with -1.
|||
export
%foreign "C:idris_sdl3_setJoystickPlayerIndex,libsdl3-idris"
prim__setJoystickPlayerIndex : AnyPtr -> Int64 -> PrimIO Bits32

||| Copies power state and battery percentage.
|||
export
%foreign "C:idris_sdl3_joystickPower,libsdl3-idris"
prim__joystickPower : AnyPtr -> PrimIO AnyPtr

||| Copies the supported LED and rumble capability bits.
|||
export
%foreign "C:idris_sdl3_joystickCapabilities,libsdl3-idris"
prim__joystickCapabilities : AnyPtr -> PrimIO Int64

||| Starts or stops controller rumble.
|||
export
%foreign "C:idris_sdl3_joystickRumble,libsdl3-idris"
prim__joystickRumble : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Starts or stops controller rumble.
|||
export
%foreign "C:idris_sdl3_joystickRumbleTriggers,libsdl3-idris"
prim__joystickRumbleTriggers : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Sets a controller LED color.
|||
export
%foreign "C:idris_sdl3_joystickLED,libsdl3-idris"
prim__joystickLED : AnyPtr -> Bits8 -> Bits8 -> Bits8 -> PrimIO Bits32

||| Queries device event generation.
|||
export
%foreign "C:idris_sdl3_joystickEventsEnabled,libsdl3-idris"
prim__joystickEventsEnabled : PrimIO Bits32

||| Controls device event generation.
|||
export
%foreign "C:idris_sdl3_setJoystickEventsEnabled,libsdl3-idris"
prim__setJoystickEventsEnabled : Bits32 -> PrimIO ()

||| Updates cached device state.
|||
export
%foreign "C:idris_sdl3_updateJoysticks,libsdl3-idris"
prim__updateJoysticks : PrimIO ()

||| Copies the gamepad path when available.
|||
export
%foreign "C:idris_sdl3_gamepadPath,libsdl3-idris"
prim__gamepadPath : AnyPtr -> PrimIO (Ptr String)

||| Copies the gamepad serial when available.
|||
export
%foreign "C:idris_sdl3_gamepadSerial,libsdl3-idris"
prim__gamepadSerial : AnyPtr -> PrimIO (Ptr String)

||| Reads gamepad vendor, zero means unavailable.
|||
export
%foreign "C:idris_sdl3_gamepadVendor,libsdl3-idris"
prim__gamepadVendor : AnyPtr -> PrimIO Bits32

||| Reads gamepad product, zero means unavailable.
|||
export
%foreign "C:idris_sdl3_gamepadProduct,libsdl3-idris"
prim__gamepadProduct : AnyPtr -> PrimIO Bits32

||| Reads gamepad productversion, zero means unavailable.
|||
export
%foreign "C:idris_sdl3_gamepadProductVersion,libsdl3-idris"
prim__gamepadProductVersion : AnyPtr -> PrimIO Bits32

||| Reads gamepad firmwareversion, zero means unavailable.
|||
export
%foreign "C:idris_sdl3_gamepadFirmwareVersion,libsdl3-idris"
prim__gamepadFirmwareVersion : AnyPtr -> PrimIO Bits32

||| Reads the native gamepad type.
|||
export
%foreign "C:idris_sdl3_gamepadType,libsdl3-idris"
prim__gamepadType : AnyPtr -> PrimIO Int64

||| Checks whether the gamepad is connected.
|||
export
%foreign "C:idris_sdl3_gamepadConnected,libsdl3-idris"
prim__gamepadConnected : AnyPtr -> PrimIO Bits32

||| Reads the player index or -1.
|||
export
%foreign "C:idris_sdl3_gamepadPlayerIndex,libsdl3-idris"
prim__gamepadPlayerIndex : AnyPtr -> PrimIO Int64

||| Sets the player index or clears it with -1.
|||
export
%foreign "C:idris_sdl3_setGamepadPlayerIndex,libsdl3-idris"
prim__setGamepadPlayerIndex : AnyPtr -> Int64 -> PrimIO Bits32

||| Copies power state and battery percentage.
|||
export
%foreign "C:idris_sdl3_gamepadPower,libsdl3-idris"
prim__gamepadPower : AnyPtr -> PrimIO AnyPtr

||| Copies the supported LED and rumble capability bits.
|||
export
%foreign "C:idris_sdl3_gamepadCapabilities,libsdl3-idris"
prim__gamepadCapabilities : AnyPtr -> PrimIO Int64

||| Starts or stops controller rumble.
|||
export
%foreign "C:idris_sdl3_gamepadRumble,libsdl3-idris"
prim__gamepadRumble : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Starts or stops controller rumble.
|||
export
%foreign "C:idris_sdl3_gamepadRumbleTriggers,libsdl3-idris"
prim__gamepadRumbleTriggers : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Sets a controller LED color.
|||
export
%foreign "C:idris_sdl3_gamepadLED,libsdl3-idris"
prim__gamepadLED : AnyPtr -> Bits8 -> Bits8 -> Bits8 -> PrimIO Bits32

||| Queries device event generation.
|||
export
%foreign "C:idris_sdl3_gamepadEventsEnabled,libsdl3-idris"
prim__gamepadEventsEnabled : PrimIO Bits32

||| Controls device event generation.
|||
export
%foreign "C:idris_sdl3_setGamepadEventsEnabled,libsdl3-idris"
prim__setGamepadEventsEnabled : Bits32 -> PrimIO ()

||| Updates cached device state.
|||
export
%foreign "C:idris_sdl3_updateGamepads,libsdl3-idris"
prim__updateGamepads : PrimIO ()

||| Checks the number of joystick axes.
|||
export
%foreign "C:idris_sdl3_joystickNumAxes,libsdl3-idris"
prim__joystickNumAxes : AnyPtr -> PrimIO Int64

||| Checks the number of joystick buttons.
|||
export
%foreign "C:idris_sdl3_joystickNumButtons,libsdl3-idris"
prim__joystickNumButtons : AnyPtr -> PrimIO Int64

||| Checks the number of joystick hats.
|||
export
%foreign "C:idris_sdl3_joystickNumHats,libsdl3-idris"
prim__joystickNumHats : AnyPtr -> PrimIO Int64

||| Checks the number of joystick balls.
|||
export
%foreign "C:idris_sdl3_joystickNumBalls,libsdl3-idris"
prim__joystickNumBalls : AnyPtr -> PrimIO Int64

||| Reads one validated joystick axis.
|||
export
%foreign "C:idris_sdl3_joystickAxis,libsdl3-idris"
prim__joystickAxis : AnyPtr -> Bits32 -> PrimIO Int64

||| Reads one validated joystick button.
|||
export
%foreign "C:idris_sdl3_joystickButton,libsdl3-idris"
prim__joystickButton : AnyPtr -> Bits32 -> PrimIO Int64

||| Reads one validated joystick hat.
|||
export
%foreign "C:idris_sdl3_joystickHat,libsdl3-idris"
prim__joystickHat : AnyPtr -> Bits32 -> PrimIO Int64

||| Copies and consumes relative trackball motion.
|||
export
%foreign "C:idris_sdl3_joystickBall,libsdl3-idris"
prim__joystickBall : AnyPtr -> Bits32 -> PrimIO AnyPtr

||| Resolves a native directional hat state.
|||
export
%foreign "C:idris_sdl3_hatStateCode,libsdl3-idris"
prim__hatStateCode : Bits32 -> PrimIO Bits8

||| Copies a joystick GUID as a hexadecimal string.
|||
export
%foreign "C:idris_sdl3_joystickGUID,libsdl3-idris"
prim__joystickGUID : AnyPtr -> PrimIO (Ptr String)

||| Tests whether a joystick is virtual.
|||
export
%foreign "C:idris_sdl3_isJoystickVirtual,libsdl3-idris"
prim__isJoystickVirtual : Bits32 -> PrimIO Bits32

||| Tests whether an instance has a gamepad mapping.
|||
export
%foreign "C:idris_sdl3_isGamepad,libsdl3-idris"
prim__isGamepad : Bits32 -> PrimIO Bits32

||| Resolves a standardized gamepad axis.
|||
export
%foreign "C:idris_sdl3_gamepadAxisCode,libsdl3-idris"
prim__gamepadAxisCode : Bits32 -> PrimIO Int64

||| Checks availability of a standardized axis.
|||
export
%foreign "C:idris_sdl3_gamepadHasAxis,libsdl3-idris"
prim__gamepadHasAxis : AnyPtr -> Int64 -> PrimIO Bits32

||| Reads a mapped axis with availability checks.
|||
export
%foreign "C:idris_sdl3_gamepadAxis,libsdl3-idris"
prim__gamepadAxis : AnyPtr -> Int64 -> PrimIO Int64

||| Resolves a standardized gamepad button.
|||
export
%foreign "C:idris_sdl3_gamepadButtonCode,libsdl3-idris"
prim__gamepadButtonCode : Bits32 -> PrimIO Int64

||| Checks availability of a standardized button.
|||
export
%foreign "C:idris_sdl3_gamepadHasButton,libsdl3-idris"
prim__gamepadHasButton : AnyPtr -> Int64 -> PrimIO Bits32

||| Reads a mapped button with availability checks.
|||
export
%foreign "C:idris_sdl3_gamepadButton,libsdl3-idris"
prim__gamepadButton : AnyPtr -> Int64 -> PrimIO Int64

||| Returns the allocated mapping string.
|||
export
%foreign "C:idris_sdl3_gamepadMapping,libsdl3-idris"
prim__gamepadMapping : AnyPtr -> PrimIO (Ptr String)

||| Adds or replaces a gamepad mapping.
|||
export
%foreign "C:idris_sdl3_addGamepadMapping,libsdl3-idris"
prim__addGamepadMapping : String -> PrimIO Int64

||| Sets an instance-specific gamepad mapping.
|||
export
%foreign "C:idris_sdl3_setGamepadMapping,libsdl3-idris"
prim__setGamepadMapping : Bits32 -> String -> PrimIO Bits32

||| Returns the number of gamepad touchpads.
|||
export
%foreign "C:idris_sdl3_gamepadNumTouchpads,libsdl3-idris"
prim__gamepadNumTouchpads : AnyPtr -> PrimIO Int64

||| Returns the number of finger slots.
|||
export
%foreign "C:idris_sdl3_gamepadNumTouchpadFingers,libsdl3-idris"
prim__gamepadNumTouchpadFingers : AnyPtr -> Bits32 -> PrimIO Int64

||| Copies a gamepad touchpad finger state.
|||
export
%foreign "C:idris_sdl3_gamepadTouchpadFinger,libsdl3-idris"
prim__gamepadTouchpadFinger : AnyPtr -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Resolves a portable sensor kind.
|||
export
%foreign "C:idris_sdl3_sensorTypeCode,libsdl3-idris"
prim__sensorTypeCode : Bits32 -> PrimIO Int64

||| Reads the native sensor type.
|||
export
%foreign "C:idris_sdl3_sensorType,libsdl3-idris"
prim__sensorType : AnyPtr -> PrimIO Int64

||| Reads the platform-specific sensor type.
|||
export
%foreign "C:idris_sdl3_sensorNonPortableType,libsdl3-idris"
prim__sensorNonPortableType : AnyPtr -> PrimIO Int64

||| Updates cached sensor samples.
|||
export
%foreign "C:idris_sdl3_updateSensors,libsdl3-idris"
prim__updateSensors : PrimIO ()

||| Queries or configures a gamepad sensor.
|||
export
%foreign "C:idris_sdl3_gamepadHasSensor,libsdl3-idris"
prim__gamepadHasSensor : AnyPtr -> Int64 -> PrimIO Bits32

||| Queries or configures a gamepad sensor.
|||
export
%foreign "C:idris_sdl3_gamepadSensorEnabled,libsdl3-idris"
prim__gamepadSensorEnabled : AnyPtr -> Int64 -> PrimIO Bits32

||| Queries or configures a gamepad sensor.
|||
export
%foreign "C:idris_sdl3_gamepadSetSensorEnabled,libsdl3-idris"
prim__gamepadSetSensorEnabled : AnyPtr -> Int64 -> Bits32 -> PrimIO Bits32

||| Queries or configures a gamepad sensor.
|||
export
%foreign "C:idris_sdl3_gamepadSensorRate,libsdl3-idris"
prim__gamepadSensorRate : AnyPtr -> Int64 -> PrimIO Double

||| Copies bounded sensor data as doubles.
|||
export
%foreign "C:idris_sdl3_sensorSample,libsdl3-idris"
prim__sensorSample : AnyPtr -> Bits32 -> PrimIO AnyPtr

||| Copies bounded sensor data as doubles.
|||
export
%foreign "C:idris_sdl3_gamepadSensorSample,libsdl3-idris"
prim__gamepadSensorSample : AnyPtr -> Int64 -> Bits32 -> PrimIO AnyPtr

||| Copies a touch device name.
|||
export
%foreign "C:idris_sdl3_touchDeviceName,libsdl3-idris"
prim__touchDeviceName : Bits64 -> PrimIO (Ptr String)

||| Returns the native touch device type.
|||
export
%foreign "C:idris_sdl3_touchDeviceType,libsdl3-idris"
prim__touchDeviceType : Bits64 -> PrimIO Int64

||| Gets one owned snapshot of active touch fingers.
|||
export
%foreign "C:idris_sdl3_touchFingers,libsdl3-idris"
prim__touchFingers : Bits64 -> PrimIO AnyPtr

||| Counts active fingers.
|||
export
%foreign "C:idris_sdl3_touchFingerCount,libsdl3-idris"
prim__touchFingerCount : AnyPtr -> PrimIO Bits32

||| Reads the finger identifier.
|||
export
%foreign "C:idris_sdl3_touchFingerID,libsdl3-idris"
prim__touchFingerID : AnyPtr -> Bits32 -> PrimIO Bits64

||| Reads finger coordinates or pressure.
|||
export
%foreign "C:idris_sdl3_touchFingerValue,libsdl3-idris"
prim__touchFingerValue : AnyPtr -> Bits32 -> Bits32 -> PrimIO Double

||| Queries the pen device type introduced in SDL 3.4.
|||
export
%foreign "C:idris_sdl3_penDeviceType,libsdl3-idris"
prim__penDeviceType : Bits32 -> PrimIO Int64

||| Resolves a portable pen axis.
|||
export
%foreign "C:idris_sdl3_penAxisCode,libsdl3-idris"
prim__penAxisCode : Bits32 -> PrimIO Int64

||| Gets the simulated touch mouse ID.
|||
export
%foreign "C:idris_sdl3_touchMouseID,libsdl3-idris"
prim__touchMouseID : PrimIO Bits32

||| Gets the simulated pen mouse ID.
|||
export
%foreign "C:idris_sdl3_penMouseID,libsdl3-idris"
prim__penMouseID : PrimIO Bits32

||| Gets the simulated mouse touch ID.
|||
export
%foreign "C:idris_sdl3_mouseTouchID,libsdl3-idris"
prim__mouseTouchID : PrimIO Bits64

||| Gets the simulated pen touch ID.
|||
export
%foreign "C:idris_sdl3_penTouchID,libsdl3-idris"
prim__penTouchID : PrimIO Bits64

||| Attaches a native virtual joystick or standardized gamepad.
|||
export
%foreign "C:idris_sdl3_attachVirtualJoystick,libsdl3-idris"
prim__attachVirtualJoystick : String -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Detaches a virtual joystick instance.
|||
export
%foreign "C:idris_sdl3_detachVirtualJoystick,libsdl3-idris"
prim__detachVirtualJoystick : Bits32 -> PrimIO Bits32

||| Sets virtual joystick axis state.
|||
export
%foreign "C:idris_sdl3_virtualJoystickAxis,libsdl3-idris"
prim__virtualJoystickAxis : AnyPtr -> Bits32 -> Int64 -> PrimIO Bits32

||| Sets virtual joystick button state.
|||
export
%foreign "C:idris_sdl3_virtualJoystickButton,libsdl3-idris"
prim__virtualJoystickButton : AnyPtr -> Bits32 -> Bits32 -> PrimIO Bits32

||| Sets virtual joystick hat state.
|||
export
%foreign "C:idris_sdl3_virtualJoystickHat,libsdl3-idris"
prim__virtualJoystickHat : AnyPtr -> Bits32 -> Bits8 -> PrimIO Bits32

||| Sets virtual joystick ball state.
|||
export
%foreign "C:idris_sdl3_virtualJoystickBall,libsdl3-idris"
prim__virtualJoystickBall : AnyPtr -> Bits32 -> Int64 -> Int64 -> PrimIO Bits32

||| Sets a normalized virtual touchpad contact.
|||
export
%foreign "C:idris_sdl3_virtualJoystickTouchpad,libsdl3-idris"
prim__virtualJoystickTouchpad : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Double -> Double -> Double -> PrimIO Bits32

||| Sends a three-axis sample to a virtual sensor.
|||
export
%foreign "C:idris_sdl3_virtualJoystickSensor,libsdl3-idris"
prim__virtualJoystickSensor : AnyPtr -> Int64 -> Bits64 -> Double -> Double -> Double -> PrimIO Bits32

||| Opens haptic feedback from a live joystick.
|||
export
%foreign "C:idris_sdl3_openHapticFromJoystick,libsdl3-idris"
prim__openHapticFromJoystick : AnyPtr -> PrimIO AnyPtr

||| Tests whether a joystick supports haptics.
|||
export
%foreign "C:idris_sdl3_isJoystickHaptic,libsdl3-idris"
prim__isJoystickHaptic : AnyPtr -> PrimIO Bits32

||| Queries haptic capacity.
|||
export
%foreign "C:idris_sdl3_hapticAxes,libsdl3-idris"
prim__hapticAxes : AnyPtr -> PrimIO Int64

||| Queries haptic capacity.
|||
export
%foreign "C:idris_sdl3_hapticMaxEffects,libsdl3-idris"
prim__hapticMaxEffects : AnyPtr -> PrimIO Int64

||| Queries haptic capacity.
|||
export
%foreign "C:idris_sdl3_hapticMaxPlaying,libsdl3-idris"
prim__hapticMaxPlaying : AnyPtr -> PrimIO Int64

||| Queries native haptic feature mask.
|||
export
%foreign "C:idris_sdl3_hapticFeatures,libsdl3-idris"
prim__hapticFeatures : AnyPtr -> PrimIO Bits32

||| Resolves one native haptic feature bit.
|||
export
%foreign "C:idris_sdl3_hapticFeatureCode,libsdl3-idris"
prim__hapticFeatureCode : Bits32 -> PrimIO Bits32

||| Invokes SDL_HapticRumbleSupported on an open device.
|||
export
%foreign "C:idris_sdl3_hapticRumbleSupported,libsdl3-idris"
prim__hapticRumbleSupported : AnyPtr -> PrimIO Bits32

||| Invokes SDL_InitHapticRumble on an open device.
|||
export
%foreign "C:idris_sdl3_hapticInitRumble,libsdl3-idris"
prim__hapticInitRumble : AnyPtr -> PrimIO Bits32

||| Invokes SDL_StopHapticRumble on an open device.
|||
export
%foreign "C:idris_sdl3_hapticStopRumble,libsdl3-idris"
prim__hapticStopRumble : AnyPtr -> PrimIO Bits32

||| Invokes SDL_PauseHaptic on an open device.
|||
export
%foreign "C:idris_sdl3_hapticPause,libsdl3-idris"
prim__hapticPause : AnyPtr -> PrimIO Bits32

||| Invokes SDL_ResumeHaptic on an open device.
|||
export
%foreign "C:idris_sdl3_hapticResume,libsdl3-idris"
prim__hapticResume : AnyPtr -> PrimIO Bits32

||| Invokes SDL_StopHapticEffects on an open device.
|||
export
%foreign "C:idris_sdl3_hapticStopEffects,libsdl3-idris"
prim__hapticStopEffects : AnyPtr -> PrimIO Bits32

||| Plays simple haptic rumble.
|||
export
%foreign "C:idris_sdl3_hapticPlayRumble,libsdl3-idris"
prim__hapticPlayRumble : AnyPtr -> Double -> Bits32 -> PrimIO Bits32

||| Sets a validated haptic percentage.
|||
export
%foreign "C:idris_sdl3_hapticSetGain,libsdl3-idris"
prim__hapticSetGain : AnyPtr -> Bits32 -> PrimIO Bits32

||| Sets a validated haptic percentage.
|||
export
%foreign "C:idris_sdl3_hapticSetAutocenter,libsdl3-idris"
prim__hapticSetAutocenter : AnyPtr -> Bits32 -> PrimIO Bits32

||| Creates, checks or updates a normalized haptic effect.
|||
export
%foreign "C:idris_sdl3_hapticCreateEffect,libsdl3-idris"
prim__hapticCreateEffect : AnyPtr -> Bits32 -> Bits32 -> Int64 -> Int64 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Int64

||| Creates, checks or updates a normalized haptic effect.
|||
export
%foreign "C:idris_sdl3_hapticEffectSupported,libsdl3-idris"
prim__hapticEffectSupported : AnyPtr -> Bits32 -> Bits32 -> Int64 -> Int64 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Creates, checks or updates a normalized haptic effect.
|||
export
%foreign "C:idris_sdl3_hapticUpdateEffect,libsdl3-idris"
prim__hapticUpdateEffect : AnyPtr -> Int64 -> Bits32 -> Bits32 -> Int64 -> Int64 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Runs a live native haptic effect.
|||
export
%foreign "C:idris_sdl3_hapticRunEffect,libsdl3-idris"
prim__hapticRunEffect : AnyPtr -> Int64 -> Bits32 -> PrimIO Bits32

||| Stops a live native haptic effect.
|||
export
%foreign "C:idris_sdl3_hapticStopEffect,libsdl3-idris"
prim__hapticStopEffect : AnyPtr -> Int64 -> PrimIO Bits32

||| Statuss a live native haptic effect.
|||
export
%foreign "C:idris_sdl3_hapticStatusEffect,libsdl3-idris"
prim__hapticStatusEffect : AnyPtr -> Int64 -> PrimIO Bits32

||| Destroys a live native haptic effect.
|||
export
%foreign "C:idris_sdl3_hapticDestroyEffect,libsdl3-idris"
prim__hapticDestroyEffect : AnyPtr -> Int64 -> PrimIO ()

||| Resolves a PCM format using the native headers.
|||
export
%foreign "C:idris_sdl3_audioFormat,libsdl3-idris"
prim__audioFormat : Bits32 -> PrimIO Bits32

||| Returns bytes per supported PCM sample or zero for an unknown format.
|||
export
%foreign "C:idris_sdl3_audioFormatBytes,libsdl3-idris"
prim__audioFormatBytes : Bits32 -> PrimIO Bits32

||| Counts compiled audio drivers.
|||
export
%foreign "C:idris_sdl3_audioDriverCount,libsdl3-idris"
prim__audioDriverCount : PrimIO Int64

||| Copies an audio driver name.
|||
export
%foreign "C:idris_sdl3_audioDriverName,libsdl3-idris"
prim__audioDriverName : Bits32 -> PrimIO (Ptr String)

||| Copies the active audio driver name.
|||
export
%foreign "C:idris_sdl3_currentAudioDriver,libsdl3-idris"
prim__currentAudioDriver : PrimIO (Ptr String)

||| Returns an owned zero-terminated physical audio device list.
|||
export
%foreign "C:idris_sdl3_audioDeviceList,libsdl3-idris"
prim__audioDeviceList : Bits32 -> PrimIO AnyPtr

||| Counts audio device identifiers.
|||
export
%foreign "C:idris_sdl3_audioDeviceCount,libsdl3-idris"
prim__audioDeviceCount : AnyPtr -> PrimIO Bits32

||| Reads a validated audio device list index.
|||
export
%foreign "C:idris_sdl3_audioDeviceAt,libsdl3-idris"
prim__audioDeviceAt : AnyPtr -> Bits32 -> PrimIO Bits64

||| Copies an audio device name.
|||
export
%foreign "C:idris_sdl3_audioDeviceName,libsdl3-idris"
prim__audioDeviceName : Bits32 -> PrimIO (Ptr String)

||| Resolves the native default device selector.
|||
export
%foreign "C:idris_sdl3_defaultAudioDevice,libsdl3-idris"
prim__defaultAudioDevice : Bits32 -> PrimIO Bits32

||| Copies device PCM format and buffer frame count.
|||
export
%foreign "C:idris_sdl3_audioDeviceFormat,libsdl3-idris"
prim__audioDeviceFormat : Bits32 -> PrimIO AnyPtr

||| Opens a logical device using native defaults.
|||
export
%foreign "C:idris_sdl3_openAudioDevice,libsdl3-idris"
prim__openAudioDevice : Bits32 -> PrimIO Bits32

||| Closes a logical audio device.
|||
export
%foreign "C:idris_sdl3_closeAudioDevice,libsdl3-idris"
prim__closeAudioDevice : Bits32 -> PrimIO ()

||| Pauses audio processing on a logical device.
|||
export
%foreign "C:idris_sdl3_pauseAudioDevice,libsdl3-idris"
prim__pauseAudioDevice : Bits32 -> PrimIO Bits32

||| Resumes audio processing on a logical device.
|||
export
%foreign "C:idris_sdl3_resumeAudioDevice,libsdl3-idris"
prim__resumeAudioDevice : Bits32 -> PrimIO Bits32

||| Queries logical device pause state.
|||
export
%foreign "C:idris_sdl3_audioDevicePaused,libsdl3-idris"
prim__audioDevicePaused : Bits32 -> PrimIO Int64

||| Reads logical device gain.
|||
export
%foreign "C:idris_sdl3_audioDeviceGain,libsdl3-idris"
prim__audioDeviceGain : Bits32 -> PrimIO Double

||| Sets logical device gain.
|||
export
%foreign "C:idris_sdl3_setAudioDeviceGain,libsdl3-idris"
prim__setAudioDeviceGain : Bits32 -> Double -> PrimIO Bits32

||| Creates an unbound PCM conversion stream.
|||
export
%foreign "C:idris_sdl3_createAudioStream,libsdl3-idris"
prim__createAudioStream : Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Creates a paused device-owned stream without a callback.
|||
export
%foreign "C:idris_sdl3_openAudioDeviceStream,libsdl3-idris"
prim__openAudioDeviceStream : Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Destroys a stream and any device it owns.
|||
export
%foreign "C:idris_sdl3_destroyAudioStream,libsdl3-idris"
prim__destroyAudioStream : AnyPtr -> PrimIO ()

||| Binds a stream to a logical device.
|||
export
%foreign "C:idris_sdl3_bindAudioStream,libsdl3-idris"
prim__bindAudioStream : Bits32 -> AnyPtr -> PrimIO Bits32

||| Returns the logical device bound to a stream.
|||
export
%foreign "C:idris_sdl3_audioStreamDevice,libsdl3-idris"
prim__audioStreamDevice : AnyPtr -> PrimIO Bits32

||| Copies both current PCM stream specifications.
|||
export
%foreign "C:idris_sdl3_audioStreamFormats,libsdl3-idris"
prim__audioStreamFormats : AnyPtr -> PrimIO AnyPtr

||| Changes PCM stream specifications.
|||
export
%foreign "C:idris_sdl3_setAudioStreamFormats,libsdl3-idris"
prim__setAudioStreamFormats : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Queries queued audio bytes.
|||
export
%foreign "C:idris_sdl3_audioStreamQueued,libsdl3-idris"
prim__audioStreamQueued : AnyPtr -> PrimIO Int64

||| Queries available audio bytes.
|||
export
%foreign "C:idris_sdl3_audioStreamAvailable,libsdl3-idris"
prim__audioStreamAvailable : AnyPtr -> PrimIO Int64

||| Flushs audio stream data.
|||
export
%foreign "C:idris_sdl3_flushAudioStream,libsdl3-idris"
prim__flushAudioStream : AnyPtr -> PrimIO Bits32

||| Clears audio stream data.
|||
export
%foreign "C:idris_sdl3_clearAudioStream,libsdl3-idris"
prim__clearAudioStream : AnyPtr -> PrimIO Bits32

||| Copies whole PCM frames into a stream.
|||
export
%foreign "C:idris_sdl3_putAudioStreamData,libsdl3-idris"
prim__putAudioStreamData : AnyPtr -> AnyPtr -> Bits32 -> PrimIO Bits32

||| Copies available output into a caller-owned buffer.
|||
export
%foreign "C:idris_sdl3_getAudioStreamData,libsdl3-idris"
prim__getAudioStreamData : AnyPtr -> AnyPtr -> Bits32 -> PrimIO Int64

||| Reads stream gain.
|||
export
%foreign "C:idris_sdl3_audioStreamGain,libsdl3-idris"
prim__audioStreamGain : AnyPtr -> PrimIO Double

||| Sets stream gain.
|||
export
%foreign "C:idris_sdl3_setAudioStreamGain,libsdl3-idris"
prim__setAudioStreamGain : AnyPtr -> Double -> PrimIO Bits32

||| Reads stream frequencyratio.
|||
export
%foreign "C:idris_sdl3_audioStreamFrequencyRatio,libsdl3-idris"
prim__audioStreamFrequencyRatio : AnyPtr -> PrimIO Double

||| Sets stream frequencyratio.
|||
export
%foreign "C:idris_sdl3_setAudioStreamFrequencyRatio,libsdl3-idris"
prim__setAudioStreamFrequencyRatio : AnyPtr -> Double -> PrimIO Bits32

||| Loads an owned WAV PCM buffer and its specification.
|||
export
%foreign "C:idris_sdl3_loadWAV,libsdl3-idris"
prim__loadWAV : String -> PrimIO AnyPtr

||| Releases a WAV buffer and its metadata.
|||
export
%foreign "C:idris_sdl3_destroyWAV,libsdl3-idris"
prim__destroyWAV : AnyPtr -> PrimIO ()

||| Copies WAV metadata and byte length.
|||
export
%foreign "C:idris_sdl3_wavInfo,libsdl3-idris"
prim__wavInfo : AnyPtr -> PrimIO AnyPtr

||| Copies WAV bytes into a sufficiently large caller-owned buffer.
|||
export
%foreign "C:idris_sdl3_copyWAV,libsdl3-idris"
prim__copyWAV : AnyPtr -> AnyPtr -> Bits64 -> PrimIO Bits32

||| Queues WAV data only when the PCM input format matches.
|||
export
%foreign "C:idris_sdl3_putWAV,libsdl3-idris"
prim__putWAV : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuShaderFormat,libsdl3-idris"
prim__gpuShaderFormat : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuTextureFormat,libsdl3-idris"
prim__gpuTextureFormat : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuTextureType,libsdl3-idris"
prim__gpuTextureType : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuTextureUsage,libsdl3-idris"
prim__gpuTextureUsage : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuSampleCount,libsdl3-idris"
prim__gpuSampleCount : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuPresentMode,libsdl3-idris"
prim__gpuPresentMode : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuSwapchainComposition,libsdl3-idris"
prim__gpuSwapchainComposition : Bits32 -> PrimIO Bits32

||| Counts compiled GPU backends.
|||
export
%foreign "C:idris_sdl3_gpuDriverCount,libsdl3-idris"
prim__gpuDriverCount : PrimIO Int64

||| Copies a compiled GPU backend name.
|||
export
%foreign "C:idris_sdl3_gpuDriverName,libsdl3-idris"
prim__gpuDriverName : Bits32 -> PrimIO (Ptr String)

||| Probes runtime GPU shader-format support.
|||
export
%foreign "C:idris_sdl3_gpuSupportsShaderFormats,libsdl3-idris"
prim__gpuSupportsShaderFormats : Bits32 -> Bits32 -> String -> PrimIO Bits32

||| Creates an owned configuration property group for a GPU device.
|||
export
%foreign "C:idris_sdl3_gpuCreateConfigProperties,libsdl3-idris"
prim__gpuCreateConfigProperties : Bits32 -> Bits32 -> String -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Probes runtime GPU support for the configuration.
|||
export
%foreign "C:idris_sdl3_gpuSupportsProperties,libsdl3-idris"
prim__gpuSupportsProperties : Bits32 -> PrimIO Bits32

||| Creates a GPU device using basic configuration.
|||
export
%foreign "C:idris_sdl3_createGPUDevice,libsdl3-idris"
prim__createGPUDevice : Bits32 -> Bits32 -> Bits32 -> String -> PrimIO AnyPtr

||| Creates a GPU device using a configuration property group.
|||
export
%foreign "C:idris_sdl3_createGPUDeviceWithProperties,libsdl3-idris"
prim__createGPUDeviceWithProperties : Bits32 -> PrimIO AnyPtr

||| Destroys the GPU context.
|||
export
%foreign "C:idris_sdl3_destroyGPUDevice,libsdl3-idris"
prim__destroyGPUDevice : AnyPtr -> PrimIO ()

||| Copies the selected SDL GPU backend name.
|||
export
%foreign "C:idris_sdl3_gpuDeviceDriver,libsdl3-idris"
prim__gpuDeviceDriver : AnyPtr -> PrimIO (Ptr String)

||| Returns supported native shader-format flags.
|||
export
%foreign "C:idris_sdl3_gpuDeviceShaderFormats,libsdl3-idris"
prim__gpuDeviceShaderFormats : AnyPtr -> PrimIO Bits32

||| Returns borrowed GPU device properties.
|||
export
%foreign "C:idris_sdl3_gpuDeviceProperties,libsdl3-idris"
prim__gpuDeviceProperties : AnyPtr -> PrimIO Bits32

||| Copies the native key of an optional GPU device information property.
|||
export
%foreign "C:idris_sdl3_gpuDevicePropertyKey,libsdl3-idris"
prim__gpuDevicePropertyKey : Bits32 -> PrimIO (Ptr String)

||| Queries supported texture format and usage.
|||
export
%foreign "C:idris_sdl3_gpuTextureSupportsFormat,libsdl3-idris"
prim__gpuTextureSupportsFormat : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Queries multisample support for a format.
|||
export
%foreign "C:idris_sdl3_gpuTextureSupportsSampleCount,libsdl3-idris"
prim__gpuTextureSupportsSampleCount : AnyPtr -> Bits32 -> Bits32 -> PrimIO Bits32

||| Queries the bytes per texel or compressed texel block.
|||
export
%foreign "C:idris_sdl3_gpuTextureTexelBlockSize,libsdl3-idris"
prim__gpuTextureTexelBlockSize : Bits32 -> PrimIO Bits32

||| Maps a CPU pixel format to its corresponding GPU texture format.
|||
export
%foreign "C:idris_sdl3_gpuTextureFormatFromPixelFormat,libsdl3-idris"
prim__gpuTextureFormatFromPixelFormat : Bits32 -> PrimIO Bits32

||| Maps a GPU texture format to its corresponding CPU pixel format.
|||
export
%foreign "C:idris_sdl3_pixelFormatFromGPUTextureFormat,libsdl3-idris"
prim__pixelFormatFromGPUTextureFormat : Bits32 -> PrimIO Bits32

||| Claims a window exclusively for a GPU device.
|||
export
%foreign "C:idris_sdl3_claimGPUWindow,libsdl3-idris"
prim__claimGPUWindow : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Releases a window claim owned by the specified device.
|||
export
%foreign "C:idris_sdl3_releaseGPUWindow,libsdl3-idris"
prim__releaseGPUWindow : AnyPtr -> AnyPtr -> PrimIO ()

||| Queries support for a claimed window presentation mode.
|||
export
%foreign "C:idris_sdl3_gpuWindowSupportsPresentMode,libsdl3-idris"
prim__gpuWindowSupportsPresentMode : AnyPtr -> AnyPtr -> Bits32 -> PrimIO Bits32

||| Queries support for a claimed window swapchain composition.
|||
export
%foreign "C:idris_sdl3_gpuWindowSupportsComposition,libsdl3-idris"
prim__gpuWindowSupportsComposition : AnyPtr -> AnyPtr -> Bits32 -> PrimIO Bits32

||| Changes swapchain composition and presentation mode.
|||
export
%foreign "C:idris_sdl3_setGPUSwapchainParameters,libsdl3-idris"
prim__setGPUSwapchainParameters : AnyPtr -> AnyPtr -> Bits32 -> Bits32 -> PrimIO Bits32

||| Returns the current swapchain texture format.
|||
export
%foreign "C:idris_sdl3_gpuSwapchainTextureFormat,libsdl3-idris"
prim__gpuSwapchainTextureFormat : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Sets the device-wide limit on frames in flight.
|||
export
%foreign "C:idris_sdl3_setGPUAllowedFramesInFlight,libsdl3-idris"
prim__setGPUAllowedFramesInFlight : AnyPtr -> Bits32 -> PrimIO Bits32

||| Waits until GPU work is idle.
|||
export
%foreign "C:idris_sdl3_waitForGPUIdle,libsdl3-idris"
prim__waitForGPUIdle : AnyPtr -> PrimIO Bits32

||| Waits for presenting command buffers.
|||
export
%foreign "C:idris_sdl3_waitForGPUSwapchain,libsdl3-idris"
prim__waitForGPUSwapchain : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuBufferUsage,libsdl3-idris"
prim__gpuBufferUsage : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuTransferUsage,libsdl3-idris"
prim__gpuTransferUsage : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuFilter,libsdl3-idris"
prim__gpuFilter : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuMipmapMode,libsdl3-idris"
prim__gpuMipmapMode : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuAddressMode,libsdl3-idris"
prim__gpuAddressMode : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuCompareOp,libsdl3-idris"
prim__gpuCompareOp : Bits32 -> PrimIO Bits32

||| Compares two live opaque GPU pointers.
|||
export
%foreign "C:idris_sdl3_gpuPointerEqual,libsdl3-idris"
prim__gpuPointerEqual : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Returns texel bytes for uncompressed color formats supported by managed transfers.
|||
export
%foreign "C:idris_sdl3_gpuColorTexelBytes,libsdl3-idris"
prim__gpuColorTexelBytes : Bits32 -> PrimIO Bits32

||| Creates an owned GPU buffer.
|||
export
%foreign "C:idris_sdl3_createGPUBuffer,libsdl3-idris"
prim__createGPUBuffer : AnyPtr -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Releases a GPU buffer.
|||
export
%foreign "C:idris_sdl3_releaseGPUBuffer,libsdl3-idris"
prim__releaseGPUBuffer : AnyPtr -> AnyPtr -> PrimIO ()

||| Creates an upload or download transfer buffer.
|||
export
%foreign "C:idris_sdl3_createGPUTransferBuffer,libsdl3-idris"
prim__createGPUTransferBuffer : AnyPtr -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Releases a GPU transfer buffer.
|||
export
%foreign "C:idris_sdl3_releaseGPUTransferBuffer,libsdl3-idris"
prim__releaseGPUTransferBuffer : AnyPtr -> AnyPtr -> PrimIO ()

||| Maps, copies and unmaps a transfer buffer synchronously.
|||
export
%foreign "C:idris_sdl3_writeGPUTransferBuffer,libsdl3-idris"
prim__writeGPUTransferBuffer : AnyPtr -> AnyPtr -> AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Maps, copies and unmaps a transfer buffer synchronously.
|||
export
%foreign "C:idris_sdl3_readGPUTransferBuffer,libsdl3-idris"
prim__readGPUTransferBuffer : AnyPtr -> AnyPtr -> AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Creates an owned GPU texture.
|||
export
%foreign "C:idris_sdl3_createGPUTexture,libsdl3-idris"
prim__createGPUTexture : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Releases a GPU texture.
|||
export
%foreign "C:idris_sdl3_releaseGPUTexture,libsdl3-idris"
prim__releaseGPUTexture : AnyPtr -> AnyPtr -> PrimIO ()

||| Creates a GPU sampler with typed filtering and addressing.
|||
export
%foreign "C:idris_sdl3_createGPUSampler,libsdl3-idris"
prim__createGPUSampler : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Double -> Double -> Bits32 -> Bits32 -> Bits32 -> Double -> Double -> PrimIO AnyPtr

||| Releases a GPU sampler.
|||
export
%foreign "C:idris_sdl3_releaseGPUSampler,libsdl3-idris"
prim__releaseGPUSampler : AnyPtr -> AnyPtr -> PrimIO ()

||| Submits a buffer transfer and waits for its fence.
|||
export
%foreign "C:idris_sdl3_uploadGPUBuffer,libsdl3-idris"
prim__uploadGPUBuffer : AnyPtr -> AnyPtr -> Bits32 -> AnyPtr -> Bits32 -> Bits32 -> PrimIO Bits32

||| Submits a buffer transfer and waits for its fence.
|||
export
%foreign "C:idris_sdl3_downloadGPUBuffer,libsdl3-idris"
prim__downloadGPUBuffer : AnyPtr -> AnyPtr -> Bits32 -> AnyPtr -> Bits32 -> Bits32 -> PrimIO Bits32

||| Copies GPU buffers and waits for the submission fence.
|||
export
%foreign "C:idris_sdl3_copyGPUBuffer,libsdl3-idris"
prim__copyGPUBuffer : AnyPtr -> AnyPtr -> Bits32 -> AnyPtr -> Bits32 -> Bits32 -> PrimIO Bits32

||| Transfers a tightly packed texture region and waits for completion.
|||
export
%foreign "C:idris_sdl3_uploadGPUTexture,libsdl3-idris"
prim__uploadGPUTexture : AnyPtr -> AnyPtr -> Bits32 -> AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Transfers a tightly packed texture region and waits for completion.
|||
export
%foreign "C:idris_sdl3_downloadGPUTexture,libsdl3-idris"
prim__downloadGPUTexture : AnyPtr -> AnyPtr -> Bits32 -> AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Copies matching full texture subresources and waits for completion.
|||
export
%foreign "C:idris_sdl3_copyGPUTexture,libsdl3-idris"
prim__copyGPUTexture : AnyPtr -> AnyPtr -> Bits32 -> Bits32 -> AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuShaderStage,libsdl3-idris"
prim__gpuShaderStage : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuPrimitiveType,libsdl3-idris"
prim__gpuPrimitiveType : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuVertexInputRate,libsdl3-idris"
prim__gpuVertexInputRate : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuVertexElementFormat,libsdl3-idris"
prim__gpuVertexElementFormat : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuFillMode,libsdl3-idris"
prim__gpuFillMode : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuCullMode,libsdl3-idris"
prim__gpuCullMode : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuFrontFace,libsdl3-idris"
prim__gpuFrontFace : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuBlendFactor,libsdl3-idris"
prim__gpuBlendFactor : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuBlendOp,libsdl3-idris"
prim__gpuBlendOp : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuColorComponent,libsdl3-idris"
prim__gpuColorComponent : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuStencilOp,libsdl3-idris"
prim__gpuStencilOp : Bits32 -> PrimIO Bits32

||| Checks that a native format contains stencil bits.
|||
export
%foreign "C:idris_sdl3_gpuStencilFormat,libsdl3-idris"
prim__gpuStencilFormat : Bits32 -> PrimIO Bits32

||| Creates a shader from caller-owned code and resource metadata.
|||
export
%foreign "C:idris_sdl3_createGPUShader,libsdl3-idris"
prim__createGPUShader : AnyPtr -> AnyPtr -> Bits64 -> String -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Releases an owned graphics shader.
|||
export
%foreign "C:idris_sdl3_releaseGPUShader,libsdl3-idris"
prim__releaseGPUShader : AnyPtr -> AnyPtr -> PrimIO ()

||| Allocates a zero-initialized native graphics pipeline descriptor.
|||
export
%foreign "C:idris_sdl3_newGPUPipelineInfo,libsdl3-idris"
prim__newGPUPipelineInfo : PrimIO AnyPtr

||| Appends a vertex buffer description to a native descriptor.
|||
export
%foreign "C:idris_sdl3_gpuPipelineAddVertexBuffer,libsdl3-idris"
prim__gpuPipelineAddVertexBuffer : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Appends a vertex attribute to a native descriptor.
|||
export
%foreign "C:idris_sdl3_gpuPipelineAddAttribute,libsdl3-idris"
prim__gpuPipelineAddAttribute : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Appends a color target with independent blending and write-mask state.
|||
export
%foreign "C:idris_sdl3_gpuPipelineAddColorTarget,libsdl3-idris"
prim__gpuPipelineAddColorTarget : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Sets topology and rasterizer state with checked float narrowing.
|||
export
%foreign "C:idris_sdl3_gpuPipelineRasterizer,libsdl3-idris"
prim__gpuPipelineRasterizer : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Double -> Double -> Double -> Bits32 -> Bits32 -> PrimIO Bits32

||| Sets sample count and alpha-to-coverage with reserved fields zero.
|||
export
%foreign "C:idris_sdl3_gpuPipelineMultisample,libsdl3-idris"
prim__gpuPipelineMultisample : AnyPtr -> Bits32 -> Bits32 -> PrimIO ()

||| Sets target format and depth/stencil tests and masks.
|||
export
%foreign "C:idris_sdl3_gpuPipelineDepthStencil,libsdl3-idris"
prim__gpuPipelineDepthStencil : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits8 -> Bits8 -> PrimIO Bits32

||| Sets independent front/back stencil operations.
|||
export
%foreign "C:idris_sdl3_gpuPipelineStencilFace,libsdl3-idris"
prim__gpuPipelineStencilFace : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO ()

||| Creates a native pipeline from temporary descriptions and live shaders.
|||
export
%foreign "C:idris_sdl3_createGPUGraphicsPipeline,libsdl3-idris"
prim__createGPUGraphicsPipeline : AnyPtr -> AnyPtr -> AnyPtr -> AnyPtr -> PrimIO AnyPtr

||| Releases an owned graphics pipeline.
|||
export
%foreign "C:idris_sdl3_releaseGPUGraphicsPipeline,libsdl3-idris"
prim__releaseGPUGraphicsPipeline : AnyPtr -> AnyPtr -> PrimIO ()

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuLoadOp,libsdl3-idris"
prim__gpuLoadOp : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuStoreOp,libsdl3-idris"
prim__gpuStoreOp : Bits32 -> PrimIO Bits32

||| Resolves a stable GPU selector against the native headers.
|||
export
%foreign "C:idris_sdl3_gpuIndexElementSize,libsdl3-idris"
prim__gpuIndexElementSize : Bits32 -> PrimIO Bits32

||| Acquires a native GPU command buffer.
|||
export
%foreign "C:idris_sdl3_acquireGPUCommandBuffer,libsdl3-idris"
prim__acquireGPUCommandBuffer : AnyPtr -> PrimIO AnyPtr

||| Consumes a command buffer without executing it.
|||
export
%foreign "C:idris_sdl3_cancelGPUCommandBuffer,libsdl3-idris"
prim__cancelGPUCommandBuffer : AnyPtr -> PrimIO Bits32

||| Consumes a command buffer and acquires a completion fence.
|||
export
%foreign "C:idris_sdl3_submitGPUCommandBufferFence,libsdl3-idris"
prim__submitGPUCommandBufferFence : AnyPtr -> PrimIO AnyPtr

||| Queries whether a completion fence is signaled.
|||
export
%foreign "C:idris_sdl3_queryGPUFence,libsdl3-idris"
prim__queryGPUFence : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Waits for one GPU completion fence.
|||
export
%foreign "C:idris_sdl3_waitGPUFence,libsdl3-idris"
prim__waitGPUFence : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Releases a GPU fence.
|||
export
%foreign "C:idris_sdl3_releaseGPUFence,libsdl3-idris"
prim__releaseGPUFence : AnyPtr -> AnyPtr -> PrimIO ()

||| Acquires a borrowed swapchain image, which may be absent, into a temporary snapshot.
|||
export
%foreign "C:idris_sdl3_acquireGPUFrame,libsdl3-idris"
prim__acquireGPUFrame : AnyPtr -> AnyPtr -> Bits32 -> PrimIO AnyPtr

||| Returns the borrowed swapchain texture without transferring ownership.
|||
export
%foreign "C:idris_sdl3_gpuFrameTexture,libsdl3-idris"
prim__gpuFrameTexture : AnyPtr -> PrimIO AnyPtr

||| Returns acquired drawable width.
|||
export
%foreign "C:idris_sdl3_gpuFrameWidth,libsdl3-idris"
prim__gpuFrameWidth : AnyPtr -> PrimIO Bits32

||| Returns acquired drawable height.
|||
export
%foreign "C:idris_sdl3_gpuFrameHeight,libsdl3-idris"
prim__gpuFrameHeight : AnyPtr -> PrimIO Bits32

||| Allocates a temporary render pass attachment descriptor.
|||
export
%foreign "C:idris_sdl3_newGPURenderInfo,libsdl3-idris"
prim__newGPURenderInfo : PrimIO AnyPtr

||| Appends a base-level color attachment with load/store and optional multisample resolve.
|||
export
%foreign "C:idris_sdl3_gpuRenderAddColor,libsdl3-idris"
prim__gpuRenderAddColor : AnyPtr -> AnyPtr -> Double -> Double -> Double -> Double -> Bits32 -> Bits32 -> AnyPtr -> PrimIO Bits32

||| Sets base-level depth/stencil attachment and clear operations.
|||
export
%foreign "C:idris_sdl3_gpuRenderSetDepth,libsdl3-idris"
prim__gpuRenderSetDepth : AnyPtr -> AnyPtr -> Double -> Bits8 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Begins a render pass from a temporary native descriptor.
|||
export
%foreign "C:idris_sdl3_beginGPURenderPass,libsdl3-idris"
prim__beginGPURenderPass : AnyPtr -> AnyPtr -> PrimIO AnyPtr

||| Ends a native render pass.
|||
export
%foreign "C:idris_sdl3_endGPURenderPass,libsdl3-idris"
prim__endGPURenderPass : AnyPtr -> PrimIO ()

||| Binds a native graphics pipeline.
|||
export
%foreign "C:idris_sdl3_bindGPUGraphicsPipeline,libsdl3-idris"
prim__bindGPUGraphicsPipeline : AnyPtr -> AnyPtr -> PrimIO ()

||| Binds one vertex buffer at a slot.
|||
export
%foreign "C:idris_sdl3_bindGPUVertexBuffer,libsdl3-idris"
prim__bindGPUVertexBuffer : AnyPtr -> Bits32 -> AnyPtr -> Bits32 -> PrimIO ()

||| Binds a native index buffer.
|||
export
%foreign "C:idris_sdl3_bindGPUIndexBuffer,libsdl3-idris"
prim__bindGPUIndexBuffer : AnyPtr -> AnyPtr -> Bits32 -> Bits32 -> PrimIO ()

||| Binds one texture and sampler to the selected shader stage.
|||
export
%foreign "C:idris_sdl3_bindGPUSampler,libsdl3-idris"
prim__bindGPUSampler : AnyPtr -> Bits32 -> Bits32 -> AnyPtr -> AnyPtr -> PrimIO ()

||| Binds one read-only graphics storage texture.
|||
export
%foreign "C:idris_sdl3_bindGPUStorageTexture,libsdl3-idris"
prim__bindGPUStorageTexture : AnyPtr -> Bits32 -> Bits32 -> AnyPtr -> PrimIO ()

||| Binds one read-only graphics storage buffer.
|||
export
%foreign "C:idris_sdl3_bindGPUStorageBuffer,libsdl3-idris"
prim__bindGPUStorageBuffer : AnyPtr -> Bits32 -> Bits32 -> AnyPtr -> PrimIO ()

||| Copies uniform bytes into the selected command buffer slot.
|||
export
%foreign "C:idris_sdl3_pushGPUUniformData,libsdl3-idris"
prim__pushGPUUniformData : AnyPtr -> Bits32 -> Bits32 -> AnyPtr -> Bits32 -> Bits32 -> PrimIO ()

||| Validates and sets a viewport.
|||
export
%foreign "C:idris_sdl3_setGPUViewport,libsdl3-idris"
prim__setGPUViewport : AnyPtr -> Double -> Double -> Double -> Double -> Double -> Double -> PrimIO Bits32

||| Validates and sets a scissor rectangle.
|||
export
%foreign "C:idris_sdl3_setGPUScissor,libsdl3-idris"
prim__setGPUScissor : AnyPtr -> Int64 -> Int64 -> Int64 -> Int64 -> PrimIO Bits32

||| Sets checked blend constants.
|||
export
%foreign "C:idris_sdl3_setGPUBlendConstants,libsdl3-idris"
prim__setGPUBlendConstants : AnyPtr -> Double -> Double -> Double -> Double -> PrimIO Bits32

||| Sets the stencil reference value.
|||
export
%foreign "C:idris_sdl3_setGPUStencilReference,libsdl3-idris"
prim__setGPUStencilReference : AnyPtr -> Bits8 -> PrimIO ()

||| Records a nonindexed draw.
|||
export
%foreign "C:idris_sdl3_drawGPUPrimitives,libsdl3-idris"
prim__drawGPUPrimitives : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO ()

||| Records an indexed draw.
|||
export
%foreign "C:idris_sdl3_drawGPUIndexedPrimitives,libsdl3-idris"
prim__drawGPUIndexedPrimitives : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> Int64 -> Bits32 -> PrimIO ()

||| Creates a compute pipeline from caller-owned shader bytes.
|||
export
%foreign "C:idris_sdl3_createGPUComputePipeline,libsdl3-idris"
prim__createGPUComputePipeline : AnyPtr -> AnyPtr -> Bits64 -> String -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Releases an owned compute pipeline.
|||
export
%foreign "C:idris_sdl3_releaseGPUComputePipeline,libsdl3-idris"
prim__releaseGPUComputePipeline : AnyPtr -> AnyPtr -> PrimIO ()

||| Allocates a temporary compute pass descriptor.
|||
export
%foreign "C:idris_sdl3_newGPUComputeInfo,libsdl3-idris"
prim__newGPUComputeInfo : PrimIO AnyPtr

||| Appends a writable texture subresource.
|||
export
%foreign "C:idris_sdl3_gpuComputeAddTexture,libsdl3-idris"
prim__gpuComputeAddTexture : AnyPtr -> AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO Bits32

||| Appends a writable buffer.
|||
export
%foreign "C:idris_sdl3_gpuComputeAddBuffer,libsdl3-idris"
prim__gpuComputeAddBuffer : AnyPtr -> AnyPtr -> Bits32 -> PrimIO Bits32

||| Begins a compute pass from a marshalled descriptor.
|||
export
%foreign "C:idris_sdl3_beginGPUComputePass,libsdl3-idris"
prim__beginGPUComputePass : AnyPtr -> AnyPtr -> PrimIO AnyPtr

||| Ends a compute pass.
|||
export
%foreign "C:idris_sdl3_endGPUComputePass,libsdl3-idris"
prim__endGPUComputePass : AnyPtr -> PrimIO ()

||| Binds a compute pipeline.
|||
export
%foreign "C:idris_sdl3_bindGPUComputePipeline,libsdl3-idris"
prim__bindGPUComputePipeline : AnyPtr -> AnyPtr -> PrimIO ()

||| Binds a sampled texture and sampler.
|||
export
%foreign "C:idris_sdl3_bindGPUComputeSampler,libsdl3-idris"
prim__bindGPUComputeSampler : AnyPtr -> Bits32 -> AnyPtr -> AnyPtr -> PrimIO ()

||| Binds a readonly compute storage texture.
|||
export
%foreign "C:idris_sdl3_bindGPUComputeStorageTexture,libsdl3-idris"
prim__bindGPUComputeStorageTexture : AnyPtr -> Bits32 -> AnyPtr -> PrimIO ()

||| Binds a readonly compute storage buffer.
|||
export
%foreign "C:idris_sdl3_bindGPUComputeStorageBuffer,libsdl3-idris"
prim__bindGPUComputeStorageBuffer : AnyPtr -> Bits32 -> AnyPtr -> PrimIO ()

||| Copies uniform bytes into a compute slot.
|||
export
%foreign "C:idris_sdl3_pushGPUComputeUniformData,libsdl3-idris"
prim__pushGPUComputeUniformData : AnyPtr -> Bits32 -> AnyPtr -> Bits32 -> Bits32 -> PrimIO ()

||| Records direct compute dispatch.
|||
export
%foreign "C:idris_sdl3_dispatchGPUCompute,libsdl3-idris"
prim__dispatchGPUCompute : AnyPtr -> Bits32 -> Bits32 -> Bits32 -> PrimIO ()

||| Records indirect compute dispatch.
|||
export
%foreign "C:idris_sdl3_dispatchGPUComputeIndirect,libsdl3-idris"
prim__dispatchGPUComputeIndirect : AnyPtr -> AnyPtr -> Bits32 -> PrimIO ()

||| Opens a file in a checked binary mode.
|||
export
%foreign "C:idris_sdl3_ioFromFile,libsdl3-idris"
prim__ioFromFile : String -> Bits32 -> PrimIO AnyPtr

||| Borrows fixed memory without transferring ownership.
|||
export
%foreign "C:idris_sdl3_ioFromMemory,libsdl3-idris"
prim__ioFromMemory : AnyPtr -> Bits64 -> Bits32 -> PrimIO AnyPtr

||| Opens a growable SDL-owned memory stream.
|||
export
%foreign "C:idris_sdl3_ioFromDynamicMemory,libsdl3-idris"
prim__ioFromDynamicMemory : PrimIO AnyPtr

||| Closes a stream, including on flush failure.
|||
export
%foreign "C:idris_sdl3_ioClose,libsdl3-idris"
prim__ioClose : AnyPtr -> PrimIO Bits32

||| Flushes pending stream output.
|||
export
%foreign "C:idris_sdl3_ioFlush,libsdl3-idris"
prim__ioFlush : AnyPtr -> PrimIO Bits32

||| Queries stream size or a negative failure sentinel.
|||
export
%foreign "C:idris_sdl3_ioSize,libsdl3-idris"
prim__ioSize : AnyPtr -> PrimIO Int64

||| Returns the current byte position or a negative sentinel.
|||
export
%foreign "C:idris_sdl3_ioTell,libsdl3-idris"
prim__ioTell : AnyPtr -> PrimIO Int64

||| Seeks using a signed offset and stable origin tag.
|||
export
%foreign "C:idris_sdl3_ioSeek,libsdl3-idris"
prim__ioSeek : AnyPtr -> Int64 -> Bits32 -> PrimIO Int64

||| Normalizes the SDL stream status.
|||
export
%foreign "C:idris_sdl3_ioStatus,libsdl3-idris"
prim__ioStatus : AnyPtr -> PrimIO Bits32

||| Checks whether two buffers share a base pointer.
|||
export
%foreign "C:idris_sdl3_ioSameMemory,libsdl3-idris"
prim__ioSameMemory : AnyPtr -> AnyPtr -> PrimIO Bits32

||| Transfers caller-validated bytes at a bounded offset.
|||
export
%foreign "C:idris_sdl3_ioRead,libsdl3-idris"
prim__ioRead : AnyPtr -> AnyPtr -> Bits64 -> Bits64 -> Bits64 -> PrimIO Bits64

||| Transfers caller-validated bytes at a bounded offset.
|||
export
%foreign "C:idris_sdl3_ioWrite,libsdl3-idris"
prim__ioWrite : AnyPtr -> AnyPtr -> Bits64 -> Bits64 -> Bits64 -> PrimIO Bits64

||| Reads an unsigned scalar via SDL endian helpers.
|||
export
%foreign "C:idris_sdl3_ioReadScalar,libsdl3-idris"
prim__ioReadScalar : AnyPtr -> Bits32 -> Bits32 -> AnyPtr -> PrimIO Bits32

||| Extracts a scalar from its eight-byte native temporary.
|||
export
%foreign "C:idris_sdl3_ioScalarValue,libsdl3-idris"
prim__ioScalarValue : AnyPtr -> PrimIO Bits64

||| Writes an unsigned scalar via SDL endian helpers.
|||
export
%foreign "C:idris_sdl3_ioWriteScalar,libsdl3-idris"
prim__ioWriteScalar : AnyPtr -> Bits32 -> Bits32 -> Bits64 -> PrimIO Bits32

||| Copies the SDL-owned application base path.
|||
export
%foreign "C:idris_sdl3_fsBasePath,libsdl3-idris"
prim__fsBasePath : PrimIO (Ptr String)

||| Returns the allocated application preference path.
|||
export
%foreign "C:idris_sdl3_fsPrefPath,libsdl3-idris"
prim__fsPrefPath : String -> String -> PrimIO (Ptr String)

||| Returns the allocated current directory.
|||
export
%foreign "C:idris_sdl3_fsCurrentDirectory,libsdl3-idris"
prim__fsCurrentDirectory : PrimIO (Ptr String)

||| Copies a platform-provided user directory.
|||
export
%foreign "C:idris_sdl3_fsUserFolder,libsdl3-idris"
prim__fsUserFolder : Bits32 -> PrimIO (Ptr String)

||| Performs a checked filesystem mutation.
|||
export
%foreign "C:idris_sdl3_fsCreateDirectory,libsdl3-idris"
prim__fsCreateDirectory : String -> PrimIO Bits32

||| Performs a checked filesystem mutation.
|||
export
%foreign "C:idris_sdl3_fsRemovePath,libsdl3-idris"
prim__fsRemovePath : String -> PrimIO Bits32

||| Performs a checked two-path filesystem mutation.
|||
export
%foreign "C:idris_sdl3_fsRenamePath,libsdl3-idris"
prim__fsRenamePath : String -> String -> PrimIO Bits32

||| Performs a checked two-path filesystem mutation.
|||
export
%foreign "C:idris_sdl3_fsCopyFile,libsdl3-idris"
prim__fsCopyFile : String -> String -> PrimIO Bits32

||| Probes whether SDL can resolve a path.
|||
export
%foreign "C:idris_sdl3_fsPathExists,libsdl3-idris"
prim__fsPathExists : String -> PrimIO Bits32

||| Copies an SDL path information snapshot.
|||
export
%foreign "C:idris_sdl3_fsPathInfo,libsdl3-idris"
prim__fsPathInfo : String -> PrimIO AnyPtr

||| Normalizes the path kind.
|||
export
%foreign "C:idris_sdl3_fsPathType,libsdl3-idris"
prim__fsPathType : AnyPtr -> PrimIO Bits32

||| Reads the unsigned file size in bytes.
|||
export
%foreign "C:idris_sdl3_fsPathSize,libsdl3-idris"
prim__fsPathSize : AnyPtr -> PrimIO Bits64

||| Reads a signed nanosecond timestamp.
|||
export
%foreign "C:idris_sdl3_fsPathCreated,libsdl3-idris"
prim__fsPathCreated : AnyPtr -> PrimIO Int64

||| Reads a signed nanosecond timestamp.
|||
export
%foreign "C:idris_sdl3_fsPathModified,libsdl3-idris"
prim__fsPathModified : AnyPtr -> PrimIO Int64

||| Reads a signed nanosecond timestamp.
|||
export
%foreign "C:idris_sdl3_fsPathAccessed,libsdl3-idris"
prim__fsPathAccessed : AnyPtr -> PrimIO Int64

||| Copies the directory of a borrowed callback entry.
|||
export
%foreign "C:idris_sdl3_fsEntryDirectory,libsdl3-idris"
prim__fsEntryDirectory : AnyPtr -> PrimIO (Ptr String)

||| Copies the filename of a borrowed callback entry.
|||
export
%foreign "C:idris_sdl3_fsEntryName,libsdl3-idris"
prim__fsEntryName : AnyPtr -> PrimIO (Ptr String)

||| Creates an owned glob snapshot from SDL's single allocation.
|||
export
%foreign "C:idris_sdl3_fsGlob,libsdl3-idris"
prim__fsGlob : String -> String -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Returns the glob result count.
|||
export
%foreign "C:idris_sdl3_fsGlobCount,libsdl3-idris"
prim__fsGlobCount : AnyPtr -> PrimIO Bits32

||| Copies a glob match by checked index.
|||
export
%foreign "C:idris_sdl3_fsGlobAt,libsdl3-idris"
prim__fsGlobAt : AnyPtr -> Bits32 -> PrimIO (Ptr String)

||| Frees the glob snapshot and its single SDL allocation.
|||
export
%foreign "C:idris_sdl3_fsDestroyGlob,libsdl3-idris"
prim__fsDestroyGlob : AnyPtr -> PrimIO ()

||| Opens read-only title storage.
|||
export
%foreign "C:idris_sdl3_storageOpenTitle,libsdl3-idris"
prim__storageOpenTitle : String -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Opens application-specific user storage.
|||
export
%foreign "C:idris_sdl3_storageOpenUser,libsdl3-idris"
prim__storageOpenUser : String -> String -> Bits32 -> PrimIO AnyPtr

||| Opens generic local file storage.
|||
export
%foreign "C:idris_sdl3_storageOpenFile,libsdl3-idris"
prim__storageOpenFile : String -> PrimIO AnyPtr

||| Closes storage even if flushing fails.
|||
export
%foreign "C:idris_sdl3_storageClose,libsdl3-idris"
prim__storageClose : AnyPtr -> PrimIO Bits32

||| Reports whether storage is ready.
|||
export
%foreign "C:idris_sdl3_storageReady,libsdl3-idris"
prim__storageReady : AnyPtr -> PrimIO Bits32

||| Queries remaining bytes without truncating the unsigned result.
|||
export
%foreign "C:idris_sdl3_storageSpaceRemaining,libsdl3-idris"
prim__storageSpaceRemaining : AnyPtr -> PrimIO Bits64

||| Returns an owned unsigned size snapshot.
|||
export
%foreign "C:idris_sdl3_storageFileSize,libsdl3-idris"
prim__storageFileSize : AnyPtr -> String -> PrimIO AnyPtr

||| Reads the unsigned storage file size.
|||
export
%foreign "C:idris_sdl3_storageSizeValue,libsdl3-idris"
prim__storageSizeValue : AnyPtr -> PrimIO Bits64

||| Reads an exact-sized client-owned storage buffer.
|||
export
%foreign "C:idris_sdl3_storageReadFile,libsdl3-idris"
prim__storageReadFile : AnyPtr -> String -> AnyPtr -> Bits64 -> PrimIO Bits32

||| Writes an exact-sized client-owned storage buffer.
|||
export
%foreign "C:idris_sdl3_storageWriteFile,libsdl3-idris"
prim__storageWriteFile : AnyPtr -> String -> AnyPtr -> Bits64 -> PrimIO Bits32

||| Returns a copied path information snapshot.
|||
export
%foreign "C:idris_sdl3_storagePathInfo,libsdl3-idris"
prim__storagePathInfo : AnyPtr -> String -> PrimIO AnyPtr

||| Probes a storage path.
|||
export
%foreign "C:idris_sdl3_storagePathExists,libsdl3-idris"
prim__storagePathExists : AnyPtr -> String -> PrimIO Bits32

||| Mutates a writable storage container.
|||
export
%foreign "C:idris_sdl3_storageCreateDirectory,libsdl3-idris"
prim__storageCreateDirectory : AnyPtr -> String -> PrimIO Bits32

||| Mutates a writable storage container.
|||
export
%foreign "C:idris_sdl3_storageRemovePath,libsdl3-idris"
prim__storageRemovePath : AnyPtr -> String -> PrimIO Bits32

||| Performs a two-path storage mutation.
|||
export
%foreign "C:idris_sdl3_storageRenamePath,libsdl3-idris"
prim__storageRenamePath : AnyPtr -> String -> String -> PrimIO Bits32

||| Performs a two-path storage mutation.
|||
export
%foreign "C:idris_sdl3_storageCopyFile,libsdl3-idris"
prim__storageCopyFile : AnyPtr -> String -> String -> PrimIO Bits32

||| Creates a counted storage glob snapshot using the filesystem snapshot ABI.
|||
export
%foreign "C:idris_sdl3_storageGlob,libsdl3-idris"
prim__storageGlob : AnyPtr -> String -> String -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Registers an owned native event watch.
|||
export
%foreign "C:idris_sdl3_callbackOpenWatch,libsdl3-idris"
prim__callbackOpenWatch : Bits32 -> PrimIO AnyPtr

||| Captures log output in a native queue.
|||
export
%foreign "C:idris_sdl3_callbackOpenLog,libsdl3-idris"
prim__callbackOpenLog : Bits32 -> PrimIO AnyPtr

||| Registers an owned audio stream notification callback.
|||
export
%foreign "C:idris_sdl3_callbackOpenAudio,libsdl3-idris"
prim__callbackOpenAudio : AnyPtr -> Bits32 -> Bits32 -> PrimIO AnyPtr

||| Detaches and destroys a callback queue.
|||
export
%foreign "C:idris_sdl3_callbackClose,libsdl3-idris"
prim__callbackClose : AnyPtr -> PrimIO Bits32

||| Returns a borrowed main-thread scratch notice or NULL.
|||
export
%foreign "C:idris_sdl3_callbackPop,libsdl3-idris"
prim__callbackPop : AnyPtr -> PrimIO AnyPtr

||| Reads a copied event type or native log priority.
|||
export
%foreign "C:idris_sdl3_callbackCode,libsdl3-idris"
prim__callbackCode : AnyPtr -> PrimIO Bits32

||| Reads the copied event timestamp.
|||
export
%foreign "C:idris_sdl3_callbackTimestamp,libsdl3-idris"
prim__callbackTimestamp : AnyPtr -> PrimIO Bits64

||| Reads a signed notification field.
|||
export
%foreign "C:idris_sdl3_callbackFirst,libsdl3-idris"
prim__callbackFirst : AnyPtr -> PrimIO Int64

||| Reads a signed notification field.
|||
export
%foreign "C:idris_sdl3_callbackSecond,libsdl3-idris"
prim__callbackSecond : AnyPtr -> PrimIO Int64

||| Reports whether the log text was truncated.
|||
export
%foreign "C:idris_sdl3_callbackTruncated,libsdl3-idris"
prim__callbackTruncated : AnyPtr -> PrimIO Bits32

||| Copies the bounded UTF-8 log text.
|||
export
%foreign "C:idris_sdl3_callbackText,libsdl3-idris"
prim__callbackText : AnyPtr -> PrimIO (Ptr String)

||| Returns borrowed main-thread queue statistics.
|||
export
%foreign "C:idris_sdl3_callbackStats,libsdl3-idris"
prim__callbackStats : AnyPtr -> PrimIO AnyPtr

||| Reads a count or overflow statistic.
|||
export
%foreign "C:idris_sdl3_callbackStatAt,libsdl3-idris"
prim__callbackStatAt : AnyPtr -> Bits32 -> PrimIO Bits64

||| Returns process-wide contention drops modulo 2^32.
|||
export
%foreign "C:idris_sdl3_callbackContention,libsdl3-idris"
prim__callbackContention : PrimIO Bits32

||| Installs an immutable native event filter policy.
|||
export
%foreign "C:idris_sdl3_callbackFilterOpen,libsdl3-idris"
prim__callbackFilterOpen : Bits32 -> Bits32 -> PrimIO Bits32

||| Removes the binding-owned event filter.
|||
export
%foreign "C:idris_sdl3_callbackFilterClose,libsdl3-idris"
prim__callbackFilterClose : PrimIO Bits32

||| Starts a finite native status job.
|||
export
%foreign "C:idris_sdl3_threadStartStatus,libsdl3-idris"
prim__threadStartStatus : String -> Bits32 -> Int64 -> PrimIO AnyPtr

||| Starts a native-only job borrowing caller-owned memory.
|||
export
%foreign "C:idris_sdl3_threadStartJob,libsdl3-idris"
prim__threadStartJob : String -> Bits32 -> AnyPtr -> Bits32 -> Int64 -> PrimIO AnyPtr

||| Joins a native worker once and returns its cached signed result.
|||
export
%foreign "C:idris_sdl3_threadJoin,libsdl3-idris"
prim__threadJoin : AnyPtr -> PrimIO Int64

||| Joins and destroys the owned native worker control block.
|||
export
%foreign "C:idris_sdl3_threadDestroy,libsdl3-idris"
prim__threadDestroy : AnyPtr -> PrimIO ()

||| Returns a stable thread state tag including joined.
|||
export
%foreign "C:idris_sdl3_threadState,libsdl3-idris"
prim__threadState : AnyPtr -> PrimIO Bits32

||| Reads the native ID before joining.
|||
export
%foreign "C:idris_sdl3_threadID,libsdl3-idris"
prim__threadID : AnyPtr -> PrimIO Bits64

||| Copies the thread name before joining.
|||
export
%foreign "C:idris_sdl3_threadName,libsdl3-idris"
prim__threadName : AnyPtr -> PrimIO (Ptr String)

||| Reads the calling native thread ID.
|||
export
%foreign "C:idris_sdl3_currentThreadID,libsdl3-idris"
prim__currentThreadID : PrimIO Bits64

||| Copies the current thread name on SDL 3.6 or newer.
|||
export
%foreign "C:idris_sdl3_currentThreadName,libsdl3-idris"
prim__currentThreadName : PrimIO (Ptr String)

||| Sets the calling thread priority.
|||
export
%foreign "C:idris_sdl3_threadPriority,libsdl3-idris"
prim__threadPriority : Bits32 -> PrimIO Bits32

||| Sets the calling thread numeric TLS value.
|||
export
%foreign "C:idris_sdl3_tlsSetValue,libsdl3-idris"
prim__tlsSetValue : Bits64 -> PrimIO Bits32

||| Borrows a present TLS cell on the calling thread.
|||
export
%foreign "C:idris_sdl3_tlsGetCell,libsdl3-idris"
prim__tlsGetCell : PrimIO AnyPtr

||| Copies a borrowed TLS cell value.
|||
export
%foreign "C:idris_sdl3_tlsCellValue,libsdl3-idris"
prim__tlsCellValue : AnyPtr -> PrimIO Bits64

||| Clears the calling thread TLS value.
|||
export
%foreign "C:idris_sdl3_tlsClearValue,libsdl3-idris"
prim__tlsClearValue : PrimIO ()

||| Creates an owned native Mutex.
|||
export
%foreign "C:idris_sdl3_createMutex,libsdl3-idris"
prim__createMutex : PrimIO AnyPtr

||| Destroys an unused native Mutex.
|||
export
%foreign "C:idris_sdl3_destroyMutex,libsdl3-idris"
prim__destroyMutex : AnyPtr -> PrimIO ()

||| Creates an owned native RWLock.
|||
export
%foreign "C:idris_sdl3_createRWLock,libsdl3-idris"
prim__createRWLock : PrimIO AnyPtr

||| Destroys an unused native RWLock.
|||
export
%foreign "C:idris_sdl3_destroyRWLock,libsdl3-idris"
prim__destroyRWLock : AnyPtr -> PrimIO ()

||| Creates an owned native Condition.
|||
export
%foreign "C:idris_sdl3_createCondition,libsdl3-idris"
prim__createCondition : PrimIO AnyPtr

||| Destroys an unused native Condition.
|||
export
%foreign "C:idris_sdl3_destroyCondition,libsdl3-idris"
prim__destroyCondition : AnyPtr -> PrimIO ()

||| Invokes SDL LockMutex.
|||
export
%foreign "C:idris_sdl3_lockMutex,libsdl3-idris"
prim__lockMutex : AnyPtr -> PrimIO ()

||| Invokes SDL UnlockMutex.
|||
export
%foreign "C:idris_sdl3_unlockMutex,libsdl3-idris"
prim__unlockMutex : AnyPtr -> PrimIO ()

||| Invokes SDL LockRWLockForReading.
|||
export
%foreign "C:idris_sdl3_lockRead,libsdl3-idris"
prim__lockRead : AnyPtr -> PrimIO ()

||| Invokes SDL LockRWLockForWriting.
|||
export
%foreign "C:idris_sdl3_lockWrite,libsdl3-idris"
prim__lockWrite : AnyPtr -> PrimIO ()

||| Invokes SDL UnlockRWLock.
|||
export
%foreign "C:idris_sdl3_unlockRWLock,libsdl3-idris"
prim__unlockRWLock : AnyPtr -> PrimIO ()

||| Invokes SDL SignalCondition.
|||
export
%foreign "C:idris_sdl3_signalCondition,libsdl3-idris"
prim__signalCondition : AnyPtr -> PrimIO ()

||| Invokes SDL BroadcastCondition.
|||
export
%foreign "C:idris_sdl3_broadcastCondition,libsdl3-idris"
prim__broadcastCondition : AnyPtr -> PrimIO ()

||| Attempts SDL TryLockMutex without blocking.
|||
export
%foreign "C:idris_sdl3_tryLockMutex,libsdl3-idris"
prim__tryLockMutex : AnyPtr -> PrimIO Bits32

||| Attempts SDL TryLockRWLockForReading without blocking.
|||
export
%foreign "C:idris_sdl3_tryLockRead,libsdl3-idris"
prim__tryLockRead : AnyPtr -> PrimIO Bits32

||| Attempts SDL TryLockRWLockForWriting without blocking.
|||
export
%foreign "C:idris_sdl3_tryLockWrite,libsdl3-idris"
prim__tryLockWrite : AnyPtr -> PrimIO Bits32

||| Attempts SDL TryWaitSemaphore without blocking.
|||
export
%foreign "C:idris_sdl3_tryWaitSemaphore,libsdl3-idris"
prim__tryWaitSemaphore : AnyPtr -> PrimIO Bits32

||| Creates an owned counting semaphore.
|||
export
%foreign "C:idris_sdl3_createSemaphore,libsdl3-idris"
prim__createSemaphore : Bits32 -> PrimIO AnyPtr

||| Destroys an unused semaphore.
|||
export
%foreign "C:idris_sdl3_destroySemaphore,libsdl3-idris"
prim__destroySemaphore : AnyPtr -> PrimIO ()

||| Posts a semaphore permit.
|||
export
%foreign "C:idris_sdl3_signalSemaphore,libsdl3-idris"
prim__signalSemaphore : AnyPtr -> PrimIO ()

||| Waits indefinitely for a semaphore permit.
|||
export
%foreign "C:idris_sdl3_waitSemaphore,libsdl3-idris"
prim__waitSemaphore : AnyPtr -> PrimIO ()

||| Returns the current semaphore count.
|||
export
%foreign "C:idris_sdl3_semaphoreValue,libsdl3-idris"
prim__semaphoreValue : AnyPtr -> PrimIO Bits32

||| Waits for a permit with a signed millisecond timeout.
|||
export
%foreign "C:idris_sdl3_waitSemaphoreTimeout,libsdl3-idris"
prim__waitSemaphoreTimeout : AnyPtr -> Int64 -> PrimIO Bits32

||| Waits indefinitely with the mutex held exactly once.
|||
export
%foreign "C:idris_sdl3_waitCondition,libsdl3-idris"
prim__waitCondition : AnyPtr -> AnyPtr -> PrimIO ()

||| Waits with a mutex held exactly once and a signed timeout.
|||
export
%foreign "C:idris_sdl3_waitConditionTimeout,libsdl3-idris"
prim__waitConditionTimeout : AnyPtr -> AnyPtr -> Int64 -> PrimIO Bits32

||| Allocates and initializes a native AtomicInt.
|||
export
%foreign "C:idris_sdl3_createAtomicInt,libsdl3-idris"
prim__createAtomicInt : Int64 -> PrimIO AnyPtr

||| Loads a native AtomicInt.
|||
export
%foreign "C:idris_sdl3_getAtomicInt,libsdl3-idris"
prim__getAtomicInt : AnyPtr -> PrimIO Int64

||| Exchanges a native AtomicInt and returns its previous value.
|||
export
%foreign "C:idris_sdl3_setAtomicInt,libsdl3-idris"
prim__setAtomicInt : AnyPtr -> Int64 -> PrimIO Int64

||| Compares and swaps a native AtomicInt.
|||
export
%foreign "C:idris_sdl3_casAtomicInt,libsdl3-idris"
prim__casAtomicInt : AnyPtr -> Int64 -> Int64 -> PrimIO Bits32

||| Allocates and initializes a native AtomicU32.
|||
export
%foreign "C:idris_sdl3_createAtomicU32,libsdl3-idris"
prim__createAtomicU32 : Bits32 -> PrimIO AnyPtr

||| Loads a native AtomicU32.
|||
export
%foreign "C:idris_sdl3_getAtomicU32,libsdl3-idris"
prim__getAtomicU32 : AnyPtr -> PrimIO Bits32

||| Exchanges a native AtomicU32 and returns its previous value.
|||
export
%foreign "C:idris_sdl3_setAtomicU32,libsdl3-idris"
prim__setAtomicU32 : AnyPtr -> Bits32 -> PrimIO Bits32

||| Compares and swaps a native AtomicU32.
|||
export
%foreign "C:idris_sdl3_casAtomicU32,libsdl3-idris"
prim__casAtomicU32 : AnyPtr -> Bits32 -> Bits32 -> PrimIO Bits32

||| Adds to a native signed atomic and returns its previous value.
|||
export
%foreign "C:idris_sdl3_addAtomicInt,libsdl3-idris"
prim__addAtomicInt : AnyPtr -> Int64 -> PrimIO Int64

||| Adds modulo 2^32 via SDL atomic compare-and-swap.
|||
export
%foreign "C:idris_sdl3_addAtomicU32,libsdl3-idris"
prim__addAtomicU32 : AnyPtr -> Bits32 -> PrimIO Bits32

||| Allocates a native pointer cell without owning its pointee.
|||
export
%foreign "C:idris_sdl3_createAtomicPointer,libsdl3-idris"
prim__createAtomicPointer : AnyPtr -> PrimIO AnyPtr

||| Loads a native pointer without acquiring ownership.
|||
export
%foreign "C:idris_sdl3_getAtomicPointer,libsdl3-idris"
prim__getAtomicPointer : AnyPtr -> PrimIO AnyPtr

||| Exchanges a native pointer and returns the old pointer.
|||
export
%foreign "C:idris_sdl3_setAtomicPointer,libsdl3-idris"
prim__setAtomicPointer : AnyPtr -> AnyPtr -> PrimIO AnyPtr

||| Compares and swaps native pointers without ownership transfer.
|||
export
%foreign "C:idris_sdl3_casAtomicPointer,libsdl3-idris"
prim__casAtomicPointer : AnyPtr -> AnyPtr -> AnyPtr -> PrimIO Bits32

||| Allocates an initially unlocked native spinlock.
|||
export
%foreign "C:idris_sdl3_createSpinLock,libsdl3-idris"
prim__createSpinLock : PrimIO AnyPtr

||| Acquires a native spinlock.
|||
export
%foreign "C:idris_sdl3_lockSpinLock,libsdl3-idris"
prim__lockSpinLock : AnyPtr -> PrimIO ()

||| Attempts to acquire a native spinlock without blocking.
|||
export
%foreign "C:idris_sdl3_tryLockSpinLock,libsdl3-idris"
prim__tryLockSpinLock : AnyPtr -> PrimIO Bits32

||| Releases a native spinlock.
|||
export
%foreign "C:idris_sdl3_unlockSpinLock,libsdl3-idris"
prim__unlockSpinLock : AnyPtr -> PrimIO ()

||| Issues a native acquire memory barrier.
|||
export
%foreign "C:idris_sdl3_memoryBarrierAcquire,libsdl3-idris"
prim__memoryBarrierAcquire : PrimIO ()

||| Issues a native release memory barrier.
|||
export
%foreign "C:idris_sdl3_memoryBarrierRelease,libsdl3-idris"
prim__memoryBarrierRelease : PrimIO ()

||| Creates a bounded native async I/O queue.
|||
export
%foreign "C:idris_sdl3_asyncQueueCreate,libsdl3-idris"
prim__asyncQueueCreate : Bits32 -> Bits64 -> Bits32 -> PrimIO AnyPtr

||| Drains tasks and closes files before releasing native storage.
|||
export
%foreign "C:idris_sdl3_asyncQueueDestroy,libsdl3-idris"
prim__asyncQueueDestroy : AnyPtr -> PrimIO Bits32

||| Opens a queue-owned file and returns its stable ID.
|||
export
%foreign "C:idris_sdl3_asyncFileOpen,libsdl3-idris"
prim__asyncFileOpen : AnyPtr -> String -> Bits32 -> PrimIO Bits64

||| Queries the size of a live async file.
|||
export
%foreign "C:idris_sdl3_asyncFileSize,libsdl3-idris"
prim__asyncFileSize : AnyPtr -> Bits64 -> PrimIO Int64

||| Submits a read into queue-owned memory.
|||
export
%foreign "C:idris_sdl3_asyncSubmitRead,libsdl3-idris"
prim__asyncSubmitRead : AnyPtr -> Bits64 -> Bits64 -> Bits64 -> PrimIO Bits64

||| Copies a checked source range before submitting a write.
|||
export
%foreign "C:idris_sdl3_asyncSubmitWrite,libsdl3-idris"
prim__asyncSubmitWrite : AnyPtr -> Bits64 -> Bits64 -> AnyPtr -> Bits64 -> Bits64 -> Bits64 -> PrimIO Bits64

||| Submits an asynchronous close and invalidates the file ID on success.
|||
export
%foreign "C:idris_sdl3_asyncSubmitClose,libsdl3-idris"
prim__asyncSubmitClose : AnyPtr -> Bits64 -> Bits32 -> PrimIO Bits64

||| Submits an unbounded native whole-file load for trusted paths.
|||
export
%foreign "C:idris_sdl3_asyncSubmitLoad,libsdl3-idris"
prim__asyncSubmitLoad : AnyPtr -> String -> PrimIO Bits64

||| Polls or waits for one completion, returning null if none is available.
|||
export
%foreign "C:idris_sdl3_asyncTake,libsdl3-idris"
prim__asyncTake : AnyPtr -> Int64 -> PrimIO AnyPtr

||| Reports an SDL error from the last completion retrieval.
|||
export
%foreign "C:idris_sdl3_asyncTakeFailed,libsdl3-idris"
prim__asyncTakeFailed : AnyPtr -> PrimIO Bits32

||| Releases a harvested completion and its native buffer.
|||
export
%foreign "C:idris_sdl3_asyncRelease,libsdl3-idris"
prim__asyncRelease : AnyPtr -> AnyPtr -> PrimIO ()

||| Signals native waiters without canceling their tasks.
|||
export
%foreign "C:idris_sdl3_asyncSignal,libsdl3-idris"
prim__asyncSignal : AnyPtr -> PrimIO ()

||| Counts submitted and currently borrowed completions.
|||
export
%foreign "C:idris_sdl3_asyncQueueCount,libsdl3-idris"
prim__asyncQueueCount : AnyPtr -> PrimIO Bits32

||| Counts reserved bytes excluding unsafe whole-file loads.
|||
export
%foreign "C:idris_sdl3_asyncQueueBytes,libsdl3-idris"
prim__asyncQueueBytes : AnyPtr -> PrimIO Bits64

||| Copies the async outcome id field.
|||
export
%foreign "C:idris_sdl3_asyncOutcomeID,libsdl3-idris"
prim__asyncOutcomeID : AnyPtr -> PrimIO Bits64

||| Copies the async outcome file_id field.
|||
export
%foreign "C:idris_sdl3_asyncOutcomeFileID,libsdl3-idris"
prim__asyncOutcomeFileID : AnyPtr -> PrimIO Bits64

||| Copies the async outcome offset field.
|||
export
%foreign "C:idris_sdl3_asyncOutcomeOffset,libsdl3-idris"
prim__asyncOutcomeOffset : AnyPtr -> PrimIO Bits64

||| Copies the async outcome requested field.
|||
export
%foreign "C:idris_sdl3_asyncOutcomeRequested,libsdl3-idris"
prim__asyncOutcomeRequested : AnyPtr -> PrimIO Bits64

||| Copies the async outcome transferred field.
|||
export
%foreign "C:idris_sdl3_asyncOutcomeTransferred,libsdl3-idris"
prim__asyncOutcomeTransferred : AnyPtr -> PrimIO Bits64

||| Copies the async outcome kind field.
|||
export
%foreign "C:idris_sdl3_asyncOutcomeKind,libsdl3-idris"
prim__asyncOutcomeKind : AnyPtr -> PrimIO Bits32

||| Copies the async outcome result field.
|||
export
%foreign "C:idris_sdl3_asyncOutcomeResult,libsdl3-idris"
prim__asyncOutcomeResult : AnyPtr -> PrimIO Bits32

||| Copies an available completion diagnostic.
|||
export
%foreign "C:idris_sdl3_asyncOutcomeDiagnostic,libsdl3-idris"
prim__asyncOutcomeDiagnostic : AnyPtr -> PrimIO (Ptr String)

||| Copies a checked successful read completion range to caller storage.
|||
export
%foreign "C:idris_sdl3_asyncCopyRead,libsdl3-idris"
prim__asyncCopyRead : AnyPtr -> Bits64 -> AnyPtr -> Bits64 -> Bits64 -> Bits64 -> PrimIO Bits32

||| Claims the single main-thread desktop lifecycle loop.
|||
export
%foreign "C:idris_sdl3_appLoopEnter,libsdl3-idris"
prim__appLoopEnter : PrimIO Bits32

||| Releases the desktop lifecycle loop claim.
|||
export
%foreign "C:idris_sdl3_appLoopLeave,libsdl3-idris"
prim__appLoopLeave : PrimIO ()

||| Forwards a lifecycle notification from an external platform host.
|||
export
%foreign "C:idris_sdl3_hostLifecycle,libsdl3-idris"
prim__hostLifecycle : Bits32 -> PrimIO Bits32

||| Sets or clears a known application metadata property.
|||
export
%foreign "C:idris_sdl3_appMetadataSet,libsdl3-idris"
prim__appMetadataSet : Bits32 -> String -> Bits32 -> PrimIO Bits32

||| Copies a known application metadata property.
|||
export
%foreign "C:idris_sdl3_appMetadataGet,libsdl3-idris"
prim__appMetadataGet : Bits32 -> PrimIO (Ptr String)

||| Copies the SDL platform name.
|||
export
%foreign "C:idris_sdl3_platformName,libsdl3-idris"
prim__platformName : PrimIO (Ptr String)

||| Returns a stable sandbox tag with unknown fallback.
|||
export
%foreign "C:idris_sdl3_platformSandbox,libsdl3-idris"
prim__platformSandbox : PrimIO Bits32

||| Returns a stable form factor tag, using limited SDL 3.4 detection when needed.
|||
export
%foreign "C:idris_sdl3_platformFormFactor,libsdl3-idris"
prim__platformFormFactor : PrimIO Bits32

||| Queries SDL_GetNumLogicalCPUCores.
|||
export
%foreign "C:idris_sdl3_logicalCPUCores,libsdl3-idris"
prim__logicalCPUCores : PrimIO Int64

||| Queries SDL_GetCPUCacheLineSize.
|||
export
%foreign "C:idris_sdl3_cpuCacheLineSize,libsdl3-idris"
prim__cpuCacheLineSize : PrimIO Int64

||| Queries SDL_GetSystemRAM.
|||
export
%foreign "C:idris_sdl3_systemRAM,libsdl3-idris"
prim__systemRAM : PrimIO Int64

||| Queries SDL_GetSystemPageSize.
|||
export
%foreign "C:idris_sdl3_systemPageSize,libsdl3-idris"
prim__systemPageSize : PrimIO Int64

||| Queries the native SIMD byte alignment.
|||
export
%foreign "C:idris_sdl3_simdAlignment,libsdl3-idris"
prim__simdAlignment : PrimIO Bits64

||| Queries a named CPU instruction-set feature.
|||
export
%foreign "C:idris_sdl3_cpuFeature,libsdl3-idris"
prim__cpuFeature : Bits32 -> PrimIO Bits32

||| Returns an owned normalized power information snapshot.
|||
export
%foreign "C:idris_sdl3_platformPower,libsdl3-idris"
prim__platformPower : PrimIO AnyPtr

||| Obtains a bounded preferred locale list.
|||
export
%foreign "C:idris_sdl3_platformLocales,libsdl3-idris"
prim__platformLocales : Bits32 -> PrimIO AnyPtr

||| Frees one native locale list and its wrapper.
|||
export
%foreign "C:idris_sdl3_platformLocalesFree,libsdl3-idris"
prim__platformLocalesFree : AnyPtr -> PrimIO ()

||| Counts preferred locales.
|||
export
%foreign "C:idris_sdl3_platformLocaleCount,libsdl3-idris"
prim__platformLocaleCount : AnyPtr -> PrimIO Bits32

||| Copies the language of a preferred locale.
|||
export
%foreign "C:idris_sdl3_platformLocaleLanguage,libsdl3-idris"
prim__platformLocaleLanguage : AnyPtr -> Bits32 -> PrimIO (Ptr String)

||| Tests whether a preferred locale includes its country.
|||
export
%foreign "C:idris_sdl3_platformLocaleHasCountry,libsdl3-idris"
prim__platformLocaleHasCountry : AnyPtr -> Bits32 -> PrimIO Bits32

||| Copies an available preferred locale country.
|||
export
%foreign "C:idris_sdl3_platformLocaleCountry,libsdl3-idris"
prim__platformLocaleCountry : AnyPtr -> Bits32 -> PrimIO (Ptr String)

||| Requests the system open a URL or URI.
|||
export
%foreign "C:idris_sdl3_platformOpenURL,libsdl3-idris"
prim__platformOpenURL : String -> PrimIO Bits32

||| Sets UTF-8 clipboard or primary-selection text.
|||
export
%foreign "C:idris_sdl3_platformClipboardSet,libsdl3-idris"
prim__platformClipboardSet : Bits32 -> String -> PrimIO Bits32

||| Copies owned UTF-8 clipboard or primary-selection text.
|||
export
%foreign "C:idris_sdl3_platformClipboardGet,libsdl3-idris"
prim__platformClipboardGet : Bits32 -> PrimIO (Ptr String)

||| Checks for text in clipboard or primary selection.
|||
export
%foreign "C:idris_sdl3_platformClipboardHas,libsdl3-idris"
prim__platformClipboardHas : Bits32 -> PrimIO Bits32

||| Shows an unparented simple modal dialog.
|||
export
%foreign "C:idris_sdl3_platformMessageBox,libsdl3-idris"
prim__platformMessageBox : Bits32 -> String -> String -> PrimIO Bits32

||| Shows a simple modal dialog with a live parent window.
|||
export
%foreign "C:idris_sdl3_platformWindowMessageBox,libsdl3-idris"
prim__platformWindowMessageBox : Bits32 -> String -> String -> AnyPtr -> PrimIO Bits32

||| Reports whether the shim was compiled for Android.
|||
export
%foreign "C:idris_sdl3_platformAndroidSupported,libsdl3-idris"
prim__platformAndroidSupported : PrimIO Bits32

||| Queries the Android SDK level only on Android.
|||
export
%foreign "C:idris_sdl3_platformAndroidSDK,libsdl3-idris"
prim__platformAndroidSDK : PrimIO Int64

||| Copies an Android application storage path, guarded at compile time.
|||
export
%foreign "C:idris_sdl3_platformAndroidPath,libsdl3-idris"
prim__platformAndroidPath : Bits32 -> PrimIO (Ptr String)

||| Returns stable Android external-storage permission flags.
|||
export
%foreign "C:idris_sdl3_platformAndroidStorage,libsdl3-idris"
prim__platformAndroidStorage : PrimIO Bits32

||| Counts compiled camera drivers.
|||
export
%foreign "C:idris_sdl3_cameraDriverCount,libsdl3-idris"
prim__cameraDriverCount : PrimIO Int64

||| Copies one camera driver name.
|||
export
%foreign "C:idris_sdl3_cameraDriver,libsdl3-idris"
prim__cameraDriver : Int64 -> PrimIO (Ptr String)

||| Copies the current camera driver name.
|||
export
%foreign "C:idris_sdl3_cameraCurrentDriver,libsdl3-idris"
prim__cameraCurrentDriver : PrimIO (Ptr String)

||| Obtains an owned zero-terminated camera ID list.
|||
export
%foreign "C:idris_sdl3_cameraIDs,libsdl3-idris"
prim__cameraIDs : PrimIO AnyPtr

||| Reads an ID from a live camera list.
|||
export
%foreign "C:idris_sdl3_cameraIDAt,libsdl3-idris"
prim__cameraIDAt : AnyPtr -> Bits32 -> PrimIO Bits32

||| Copies a camera name.
|||
export
%foreign "C:idris_sdl3_cameraName,libsdl3-idris"
prim__cameraName : Bits32 -> PrimIO (Ptr String)

||| Normalizes the position of a camera.
|||
export
%foreign "C:idris_sdl3_cameraPosition,libsdl3-idris"
prim__cameraPosition : Bits32 -> PrimIO Bits32

||| Obtains a bounded owned camera format list.
|||
export
%foreign "C:idris_sdl3_cameraFormats,libsdl3-idris"
prim__cameraFormats : Bits32 -> Bits32 -> PrimIO AnyPtr

||| Releases the camera format list.
|||
export
%foreign "C:idris_sdl3_cameraFormatsFree,libsdl3-idris"
prim__cameraFormatsFree : AnyPtr -> PrimIO ()

||| Counts camera format snapshots.
|||
export
%foreign "C:idris_sdl3_cameraFormatCount,libsdl3-idris"
prim__cameraFormatCount : AnyPtr -> PrimIO Bits32

||| Copies a camera format into a normalized snapshot.
|||
export
%foreign "C:idris_sdl3_cameraFormatAt,libsdl3-idris"
prim__cameraFormatAt : AnyPtr -> Bits32 -> PrimIO AnyPtr

||| Opens a camera in a native default format.
|||
export
%foreign "C:idris_sdl3_cameraOpenDefault,libsdl3-idris"
prim__cameraOpenDefault : Bits32 -> PrimIO AnyPtr

||| Opens a camera with a requested output format.
|||
export
%foreign "C:idris_sdl3_cameraOpenSpec,libsdl3-idris"
prim__cameraOpenSpec : Bits32 -> Bits32 -> Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> PrimIO AnyPtr

||| Closes an opened camera.
|||
export
%foreign "C:idris_sdl3_cameraClose,libsdl3-idris"
prim__cameraClose : AnyPtr -> PrimIO ()

||| Queries the camera permission state.
|||
export
%foreign "C:idris_sdl3_cameraPermission,libsdl3-idris"
prim__cameraPermission : AnyPtr -> PrimIO Int64

||| Returns the camera instance identifier.
|||
export
%foreign "C:idris_sdl3_cameraGetID,libsdl3-idris"
prim__cameraGetID : AnyPtr -> PrimIO Bits32

||| Copies the negotiated camera format.
|||
export
%foreign "C:idris_sdl3_cameraGetFormat,libsdl3-idris"
prim__cameraGetFormat : AnyPtr -> PrimIO AnyPtr

||| Polls and duplicates a camera frame before releasing the original.
|||
export
%foreign "C:idris_sdl3_cameraCopy,libsdl3-idris"
prim__cameraCopy : AnyPtr -> PrimIO AnyPtr

||| Disposes an untaken frame copy and its wrapper.
|||
export
%foreign "C:idris_sdl3_cameraCopyFree,libsdl3-idris"
prim__cameraCopyFree : AnyPtr -> PrimIO ()

||| Checks whether a video frame was available.
|||
export
%foreign "C:idris_sdl3_cameraCopyHasFrame,libsdl3-idris"
prim__cameraCopyHasFrame : AnyPtr -> PrimIO Bits32

||| Reads the original camera frame timestamp.
|||
export
%foreign "C:idris_sdl3_cameraCopyTimestamp,libsdl3-idris"
prim__cameraCopyTimestamp : AnyPtr -> PrimIO Bits64

||| Transfers ownership of the duplicated surface.
|||
export
%foreign "C:idris_sdl3_cameraCopyTake,libsdl3-idris"
prim__cameraCopyTake : AnyPtr -> PrimIO AnyPtr

||| Copies the signed wall clock nanoseconds since the Unix epoch.
|||
export
%foreign "C:idris_sdl3_timeCurrent,libsdl3-idris"
prim__timeCurrent : PrimIO AnyPtr

||| Copies a native calendar date snapshot.
|||
export
%foreign "C:idris_sdl3_timeToDate,libsdl3-idris"
prim__timeToDate : Int64 -> Bits32 -> PrimIO AnyPtr

||| Converts validated calendar components into signed nanoseconds.
|||
export
%foreign "C:idris_sdl3_dateToTime,libsdl3-idris"
prim__dateToTime : Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> PrimIO AnyPtr

||| Queries the days in a calendar month.
|||
export
%foreign "C:idris_sdl3_timeDaysInMonth,libsdl3-idris"
prim__timeDaysInMonth : Int64 -> Int64 -> PrimIO Int64

||| Queries the zero-based day of the year.
|||
export
%foreign "C:idris_sdl3_timeDayOfYear,libsdl3-idris"
prim__timeDayOfYear : Int64 -> Int64 -> Int64 -> PrimIO Int64

||| Queries the weekday with Sunday indexed zero.
|||
export
%foreign "C:idris_sdl3_timeDayOfWeek,libsdl3-idris"
prim__timeDayOfWeek : Int64 -> Int64 -> Int64 -> PrimIO Int64

||| Copies native date and time format preferences.
|||
export
%foreign "C:idris_sdl3_timeLocalePreferences,libsdl3-idris"
prim__timeLocalePreferences : PrimIO AnyPtr

||| Creates an owned environment.
|||
export
%foreign "C:idris_sdl3_environmentCreate,libsdl3-idris"
prim__environmentCreate : Bits32 -> PrimIO AnyPtr

||| Destroys an owned private environment.
|||
export
%foreign "C:idris_sdl3_environmentDestroy,libsdl3-idris"
prim__environmentDestroy : AnyPtr -> PrimIO ()

||| Copies a named environment value.
|||
export
%foreign "C:idris_sdl3_environmentGet,libsdl3-idris"
prim__environmentGet : AnyPtr -> String -> PrimIO (Ptr String)

||| Sets a private environment variable.
|||
export
%foreign "C:idris_sdl3_environmentSet,libsdl3-idris"
prim__environmentSet : AnyPtr -> String -> String -> Bits32 -> PrimIO Bits32

||| Removes a private environment variable.
|||
export
%foreign "C:idris_sdl3_environmentUnset,libsdl3-idris"
prim__environmentUnset : AnyPtr -> String -> PrimIO Bits32

||| Copies an owned bounded environment listing.
|||
export
%foreign "C:idris_sdl3_environmentList,libsdl3-idris"
prim__environmentList : AnyPtr -> Bits32 -> PrimIO AnyPtr

||| Frees the environment snapshot.
|||
export
%foreign "C:idris_sdl3_environmentListFree,libsdl3-idris"
prim__environmentListFree : AnyPtr -> PrimIO ()

||| Returns the environment entry count.
|||
export
%foreign "C:idris_sdl3_environmentListCount,libsdl3-idris"
prim__environmentListCount : AnyPtr -> PrimIO Bits32

||| Copies a variable assignment.
|||
export
%foreign "C:idris_sdl3_environmentListAt,libsdl3-idris"
prim__environmentListAt : AnyPtr -> Bits32 -> PrimIO (Ptr String)

||| Allocates a bounded native argument vector.
|||
export
%foreign "C:idris_sdl3_argvCreate,libsdl3-idris"
prim__argvCreate : Bits32 -> PrimIO AnyPtr

||| Copies an argument into the vector.
|||
export
%foreign "C:idris_sdl3_argvSet,libsdl3-idris"
prim__argvSet : AnyPtr -> Bits32 -> String -> PrimIO Bits32

||| Releases every copied argument and the vector.
|||
export
%foreign "C:idris_sdl3_argvFree,libsdl3-idris"
prim__argvFree : AnyPtr -> PrimIO ()

||| Starts a program with inherited environment and no redirected pipes.
|||
export
%foreign "C:idris_sdl3_processStart,libsdl3-idris"
prim__processStart : AnyPtr -> PrimIO AnyPtr

||| Starts a program with a private environment.
|||
export
%foreign "C:idris_sdl3_processStartEnv,libsdl3-idris"
prim__processStartEnv : AnyPtr -> AnyPtr -> PrimIO AnyPtr

||| Destroys the process tracking object without terminating the child.
|||
export
%foreign "C:idris_sdl3_processDestroy,libsdl3-idris"
prim__processDestroy : AnyPtr -> PrimIO ()

||| Copies a running or exited status snapshot.
|||
export
%foreign "C:idris_sdl3_processStatus,libsdl3-idris"
prim__processStatus : AnyPtr -> Bits32 -> PrimIO AnyPtr

||| Requests graceful or forced process termination.
|||
export
%foreign "C:idris_sdl3_processKill,libsdl3-idris"
prim__processKill : AnyPtr -> Bits32 -> PrimIO Bits32

||| Loads an owned shared object.
|||
export
%foreign "C:idris_sdl3_sharedLoad,libsdl3-idris"
prim__sharedLoad : String -> PrimIO AnyPtr

||| Unloads a shared object.
|||
export
%foreign "C:idris_sdl3_sharedUnload,libsdl3-idris"
prim__sharedUnload : AnyPtr -> PrimIO ()

||| Looks up a function in a native function-pointer slot.
|||
export
%foreign "C:idris_sdl3_sharedSymbol,libsdl3-idris"
prim__sharedSymbol : AnyPtr -> String -> PrimIO AnyPtr

||| Computes a noncryptographic checksum over a checked buffer range.
|||
export
%foreign "C:idris_sdl3_checksumCRC16,libsdl3-idris"
prim__checksumCRC16 : AnyPtr -> Bits64 -> Bits64 -> Bits64 -> Bits32 -> PrimIO AnyPtr

||| Computes a noncryptographic checksum over a checked buffer range.
|||
export
%foreign "C:idris_sdl3_checksumCRC32,libsdl3-idris"
prim__checksumCRC32 : AnyPtr -> Bits64 -> Bits64 -> Bits64 -> Bits32 -> PrimIO AnyPtr

||| Computes a noncryptographic checksum over a checked buffer range.
|||
export
%foreign "C:idris_sdl3_checksumMurmur3,libsdl3-idris"
prim__checksumMurmur3 : AnyPtr -> Bits64 -> Bits64 -> Bits64 -> Bits32 -> PrimIO AnyPtr

||| Obtains a bounded MIME type list.
|||
export
%foreign "C:idris_sdl3_clipboardTypes,libsdl3-idris"
prim__clipboardTypes : Bits32 -> PrimIO AnyPtr

||| Releases the MIME type list.
|||
export
%foreign "C:idris_sdl3_clipboardTypesFree,libsdl3-idris"
prim__clipboardTypesFree : AnyPtr -> PrimIO ()

||| Counts available clipboard MIME types.
|||
export
%foreign "C:idris_sdl3_clipboardTypesCount,libsdl3-idris"
prim__clipboardTypesCount : AnyPtr -> PrimIO Bits32

||| Copies a clipboard MIME type.
|||
export
%foreign "C:idris_sdl3_clipboardTypesAt,libsdl3-idris"
prim__clipboardTypesAt : AnyPtr -> Bits32 -> PrimIO (Ptr String)

||| Checks for a clipboard MIME type.
|||
export
%foreign "C:idris_sdl3_clipboardHasMime,libsdl3-idris"
prim__clipboardHasMime : String -> PrimIO Bits32

||| Clears all clipboard data.
|||
export
%foreign "C:idris_sdl3_clipboardClear,libsdl3-idris"
prim__clipboardClear : PrimIO Bits32

||| Retrieves clipboard data within a caller limit.
|||
export
%foreign "C:idris_sdl3_clipboardData,libsdl3-idris"
prim__clipboardData : String -> Bits64 -> PrimIO AnyPtr

||| Releases a clipboard data snapshot.
|||
export
%foreign "C:idris_sdl3_clipboardDataFree,libsdl3-idris"
prim__clipboardDataFree : AnyPtr -> PrimIO ()

||| Returns the exact copied clipboard byte count.
|||
export
%foreign "C:idris_sdl3_clipboardDataSize,libsdl3-idris"
prim__clipboardDataSize : AnyPtr -> PrimIO Bits64

||| Copies clipboard data into a checked destination buffer.
|||
export
%foreign "C:idris_sdl3_clipboardDataCopy,libsdl3-idris"
prim__clipboardDataCopy : AnyPtr -> AnyPtr -> Bits64 -> Bits64 -> PrimIO Bits32

||| Round trips a validated hexadecimal GUID.
|||
export
%foreign "C:idris_sdl3_guidNormalize,libsdl3-idris"
prim__guidNormalize : String -> PrimIO (Ptr String)

||| Copies hardware metadata encoded in a joystick GUID.
|||
export
%foreign "C:idris_sdl3_guidJoystickInfo,libsdl3-idris"
prim__guidJoystickInfo : String -> PrimIO AnyPtr

||| Generates pseudo-random bits and returns the successor state.
|||
export
%foreign "C:idris_sdl3_randomBits,libsdl3-idris"
prim__randomBits : Bits64 -> PrimIO AnyPtr

||| Generates a bounded pseudo-random value and returns the successor state.
|||
export
%foreign "C:idris_sdl3_randomBelow,libsdl3-idris"
prim__randomBelow : Bits64 -> Bits32 -> PrimIO AnyPtr

||| Reads an unsigned random state snapshot.
|||
export
%foreign "C:idris_sdl3_randomSnapshot,libsdl3-idris"
prim__randomSnapshot : AnyPtr -> Bits32 -> PrimIO Bits64

||| Enumerates synchronously using a non-retained borrowed entry callback.
|||
export
%foreign "C:idris_sdl3_fsEnumerateDirectory,libsdl3-idris"
prim__fsEnumerateDirectory : String -> (AnyPtr -> PrimIO Bits32) -> PrimIO Bits32

||| Enumerates storage entries synchronously using a borrowed callback.
|||
export
%foreign "C:idris_sdl3_storageEnumerateDirectory,libsdl3-idris"
prim__storageEnumerateDirectory : AnyPtr -> String -> (AnyPtr -> PrimIO Bits32) -> PrimIO Bits32

||| Invokes a non-retained callback synchronously on the calling thread.
|||
export
%foreign "C:idris_sdl3_callbackProbe,libsdl3-idris"
prim__callbackProbe : (Bits32 -> PrimIO Bits32) -> Bits32 -> PrimIO Bits32

||| Reads nanosecond ticks in the real-world linear state thread.
|||
export
ticksNS1 : F1 World Bits64
ticksNS1 = ffi prim__ticksNS

||| Identifies the matching generated native shim and selector tables.
|||
export
expectedShimABIFingerprint : Bits64
expectedShimABIFingerprint = 17474836807337392697

||| Release label independent of Idris package version syntax.
|||
export
generatedReleaseLabel : String
generatedReleaseLabel = "1.0.0-rc.1"

||| Numeric package version used by Pack.
|||
export
generatedPackageVersion : String
generatedPackageVersion = "0.99.0"

||| Minimum encoded SDL version for this release.
|||
export
generatedMinimumSDLVersion : Bits32
generatedMinimumSDLVersion = 3004000

||| Exclusive maximum encoded SDL version for this release.
|||
export
generatedMaximumSDLVersion : Bits32
generatedMaximumSDLVersion = 4000000
