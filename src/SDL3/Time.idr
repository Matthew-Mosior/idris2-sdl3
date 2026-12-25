module SDL3.Time

import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Video
import SDL3.Raw

%default total

||| Signed nanoseconds relative to 1970-01-01 UTC, not monotonic ticks.
|||
public export
record WallTime where
  constructor MkWallTime
  nanoseconds : Int64

public export
Eq WallTime where
  x == y = x.nanoseconds == y.nanoseconds

||| Convert to UTC or to the operating system's current local time zone.
|||
public export
data CalendarZone = CalendarUTC | CalendarLocal

||| Calendar components and the offset in seconds east of UTC.
||| Weekday is zero-based with Sunday at zero and ignored when encoding.
|||
public export
record CalendarTime where
  constructor MkCalendarTime
  year : Int32
  month : Int32
  day : Int32
  hour : Int32
  minute : Int32
  second : Int32
  nanosecond : Int32
  dayOfWeek : Int32
  utcOffset : Int32

||| Preferred date item order.
|||
public export
data DateOrder = YearMonthDay | DayMonthYear | MonthDayYear | DateOrderUnknown

||| Preferred clock display convention.
|||
public export
data ClockFormat = Clock24Hour | Clock12Hour | ClockFormatUnknown

||| Current date and clock display preferences.
|||
public export
record DateTimePreferences where
  constructor MkDateTimePreferences
  dateOrder : DateOrder
  clockFormat : ClockFormat

||| Decodes a signed nanosecond timestamp.
|||
readWallTime : AnyPtr -> IO WallTime
readWallTime ptr = MkWallTime <$> primIO (prim__snapshotInt ptr 0)

||| Reads the realtime clock. Use Timer for measuring elapsed time.
|||
export
getCurrentTime : IO (Either SDLError WallTime)
getCurrentTime = withSnapshot "SDL_GetCurrentTime" prim__timeCurrent readWallTime

||| Decodes a calendar snapshot in native field order.
|||
readCalendar : AnyPtr -> IO CalendarTime
readCalendar ptr = do
  y <- primIO (prim__snapshotInt ptr 0)
  m <- primIO (prim__snapshotInt ptr 1)
  d <- primIO (prim__snapshotInt ptr 2)
  h <- primIO (prim__snapshotInt ptr 3)
  min <- primIO (prim__snapshotInt ptr 4)
  sec <- primIO (prim__snapshotInt ptr 5)
  ns <- primIO (prim__snapshotInt ptr 6)
  dow <- primIO (prim__snapshotInt ptr 7)
  off <- primIO (prim__snapshotInt ptr 8)
  pure (MkCalendarTime (cast y) (cast m) (cast d) (cast h) (cast min) (cast sec)
                       (cast ns) (cast dow) (cast off))

||| Converts a signed realtime timestamp to calendar time.
|||
export
timeToCalendar : CalendarZone -> WallTime -> IO (Either SDLError CalendarTime)
timeToCalendar zone (MkWallTime value) =
  withSnapshot "SDL_TimeToDateTime" (prim__timeToDate value (case zone of CalendarUTC => 0; CalendarLocal => 1)) readCalendar

||| Restricts the native Gregorian helper inputs to a portable calendar.
|||
validYearMonth : Int32 -> Int32 -> Bool
validYearMonth year month = year >= 1 && year <= 9999 && month >= 1 && month <= 12

||| Reads the exact number of days in a Gregorian month.
|||
export
daysInMonth : Int32 -> Int32 -> IO (Either SDLError Nat)
daysInMonth year month =
  if validYearMonth year month then checkedCount "SDL_GetDaysInMonth" (prim__timeDaysInMonth (cast year) (cast month))
     else pure (Left (MkSDLError "SDL_GetDaysInMonth" "Invalid year or month"))

||| Checks a day before invoking a native calendar calculation.
|||
withValidDate : Int32 -> Int32 -> Int32 -> IO (Either SDLError a) -> IO (Either SDLError a)
withValidDate year month day action = do
  size <- daysInMonth year month
  case size of
    Left err => pure (Left err)
    Right count =>
      if day < 1 || cast day > count then pure (Left (MkSDLError "calendar" "Invalid day"))
         else action

||| Returns the zero-based ordinal day of a valid calendar date.
|||
export
calendarDayOfYear : Int32 -> Int32 -> Int32 -> IO (Either SDLError Nat)
calendarDayOfYear year month day = withValidDate year month day $
  checkedCount "SDL_GetDayOfYear" (prim__timeDayOfYear (cast year) (cast month) (cast day))

||| Returns the weekday with Sunday at zero.
|||
export
calendarDayOfWeek : Int32 -> Int32 -> Int32 -> IO (Either SDLError Nat)
calendarDayOfWeek year month day = withValidDate year month day $
  checkedCount "SDL_GetDayOfWeek" (prim__timeDayOfWeek (cast year) (cast month) (cast day))

||| Days before January 1 of a positive proleptic Gregorian year.
|||
daysBeforeYear : Integer -> Integer
daysBeforeYear year =
  let y = year - 1 in 365 * y + div y 4 - div y 100 + div y 400

||| Converts a calendar date with explicit offset to a signed wall-clock time.
||| Leap seconds are rejected and the signed nanosecond range is checked.
|||
export
calendarToTime : CalendarTime -> IO (Either SDLError WallTime)
calendarToTime dt =
  if dt.year < 1677 || dt.year > 2262 || dt.hour < 0 || dt.hour > 23 ||
     dt.minute < 0 || dt.minute > 59 || dt.second < 0 || dt.second > 59 ||
     dt.nanosecond < 0 || dt.nanosecond > 999999999 ||
     dt.utcOffset < -86399 || dt.utcOffset > 86399
     then pure (Left (MkSDLError "SDL_DateTimeToTime" "Invalid or unsupported calendar fields"))
     else do
       ordinal <- calendarDayOfYear dt.year dt.month dt.day
       case ordinal of
         Left err => pure (Left err)
         Right day => do
           let days = daysBeforeYear (cast dt.year) - daysBeforeYear 1970 + cast day
           let nanos : Integer = (days * 86400 + cast dt.hour * 3600 + cast dt.minute * 60 +
                                    cast dt.second - cast dt.utcOffset) * 1000000000 + cast dt.nanosecond
           if nanos < -9223372036854775808 || nanos > 9223372036854775807
              then pure (Left (MkSDLError "SDL_DateTimeToTime" "Time is outside signed nanosecond range"))
              else withSnapshot "SDL_DateTimeToTime"
                     (prim__dateToTime (cast dt.year) (cast dt.month) (cast dt.day)
                       (cast dt.hour) (cast dt.minute) (cast dt.second) (cast dt.nanosecond) (cast dt.utcOffset))
                     readWallTime

||| Queries the locale's preferred date ordering and clock format.
|||
export
getDateTimePreferences : IO (Either SDLError DateTimePreferences)
getDateTimePreferences = withSnapshot "SDL_GetDateTimeLocalePreferences" prim__timeLocalePreferences $ \ptr => do
  date <- primIO (prim__snapshotInt ptr 0)
  time <- primIO (prim__snapshotInt ptr 1)
  pure (MkDateTimePreferences
    (case date of 0 => YearMonthDay; 1 => DayMonthYear; 2 => MonthDayYear; _ => DateOrderUnknown)
    (case time of 0 => Clock24Hour; 1 => Clock12Hour; _ => ClockFormatUnknown))
