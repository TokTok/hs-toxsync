{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE LambdaCase    #-}
{-# LANGUAGE StrictData    #-}
-- | Account and conversation settings, the same on all the account's
-- devices.
module Tox.Sync.Setting
  ( Scope (..)
  , Setting (..)
  , Pictures (..)
  , PictureEncoding (..)
  , Time
  , time
  , nearestTime
  , timeMillis
  , maxTime
  , Kept (..)
  , kept
  , settingKind
  , maxSetting
  , withSetting
  ) where

import           Data.Int          (Int64)
import           Data.Schema.Codec (HasCodec (..), Kept (..), Lenience (..),
                                    SumOptions (..), Unrecognised (..),
                                    defaultSumOptions, genericCodecWith, kept,
                                    keptWith, refine)
import           Data.Word         (Word64)
import           GHC.Generics      (Generic)

import           Tox.Sync.Id

data Scope
  = AccountScope
  | ConversationScope GraphId
  | UnknownScope Unrecognised
    -- ^ From a newer version. Applies to nothing here.
  deriving (Eq, Ord, Show, Generic)

instance HasCodec Scope

data PictureEncoding = Original | Qoi
  deriving (Eq, Show, Enum, Bounded, Generic)

instance HasCodec PictureEncoding

-- | The format to send pictures in.
data Pictures = Pictures PictureEncoding
  deriving (Eq, Show, Generic)

instance HasCodec Pictures

-- | Each kind holds a record. Records can gain fields.
data Setting
  = Mute (Maybe Time) Bool
    -- ^ No notifications until the time, or forever if 'Nothing'. With the
    -- flag, messages that name the account still notify.
  | PictureFormat Pictures
  | UnknownSetting Unrecognised
    -- ^ An unknown kind, or one that doesn't decode. We keep such a setting
    -- and pass it on, but don't act on it.
  deriving (Eq, Show, Generic)

instance HasCodec Setting where
  codec = genericCodecWith defaultSumOptions { sumLenience = AnyError }

-- | Milliseconds since the epoch, up to 'maxTime' either way.
newtype Time = Time Int64
  deriving (Eq, Ord, Show)

time :: Int64 -> Maybe Time
time ms
  | abs ms <= maxTime = Just (Time ms)
  | otherwise         = Nothing

-- | Clamp clock readings to the times we can write.
nearestTime :: Int64 -> Time
nearestTime = Time . max (-maxTime) . min maxTime

timeMillis :: Time -> Int64
timeMillis (Time ms) = ms

instance HasCodec Time where
  codec = refine "Not a time" time timeMillis codec

settingKind :: Setting -> Word64
settingKind = \case
  Mute _ _ -> 0
  PictureFormat _ -> 1
  UnknownSetting (Unrecognised kind _) -> kind

-- | The max encoding length. Every device keeps all settings.
maxSetting :: Int
maxSetting = 1024

-- | Max milliseconds from the epoch either way (as far as ECMAScript and
-- Dart dates go).
maxTime :: Int64
maxTime = 8640000000000000

-- | Replace a kept setting. Unknown fields after the ones we know stay as they
-- came.
withSetting :: Setting -> Kept Setting -> Kept Setting
withSetting = keptWith
