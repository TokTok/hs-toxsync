{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE StrictData        #-}
-- | Group history (HS2, spec_ngc_hs2.md): a peer asks for the messages of a
-- time range with an FT1 REQUEST, and gets them back as a file transfer of
-- a MessagePack chatlog, newest first.
module Tox.Share.History
  ( Range (..)
  , Entry (..)
  , Body (..)
  , lastTwoDays
  , encodeRange
  , decodeRange
  , encodeLog
  , decodeLog
  ) where

import           Control.Monad           (guard, replicateM, when)
import           Data.Binary.Get         (Get, runGetOrFail)
import           Data.Binary.Put         (Put, runPut)
import qualified Data.ByteString         as BS
import qualified Data.ByteString.Builder as B
import qualified Data.ByteString.Lazy    as BL
import           Data.Either             (rights)
import qualified Data.MessagePack        as MP
import           Data.Text               (Text)
import qualified Data.Vector             as V
import           Data.Word               (Word32, Word64)

import           Tox.Share.Packet        (FileKind (..))

-- | Seconds since the Unix epoch, the newest first.
data Range = Range
  { newest :: Word64
  , oldest :: Word64
  } deriving (Eq, Ord, Show)

data Entry = Entry
  { time      :: Word64
    -- ^ Deciseconds since the Unix epoch.
  , peer      :: BS.ByteString
    -- ^ The sender's key in the group.
  , messageId :: Word32
  , body      :: Body
  } deriving (Eq, Show)

data Body
  = Text Bool Text
    -- ^ Whether it's an action, and the text.
  | Shared FileKind BS.ByteString
    -- ^ A file shared with FT1_MESSAGE.
  deriving (Eq, Show)

-- | Get the range to ask each peer for: the last two days.
lastTwoDays :: Word64 -> Range
lastTwoDays now = Range now (now - 48 * 60 * 60)

-- | Encode the range as the ID of the REQUEST and of the transfer that answers
-- it.
encodeRange :: Range -> BS.ByteString
encodeRange (Range n o) = BL.toStrict (B.toLazyByteString (B.word64LE n <> B.word64LE o))

decodeRange :: BS.ByteString -> Maybe Range
decodeRange bytes = do
  guard (BS.length bytes == 16)
  let r = Range (le (BS.take 8 bytes)) (le (BS.drop 8 bytes))
  r <$ guard (oldest r < newest r)
  where le = BS.foldr (\b n -> fromIntegral b + 256 * n) 0

encodeLog :: [Entry] -> BS.ByteString
encodeLog = BL.toStrict . runPut . MP.putArray entry . V.fromList
  where
    -- Keys in alphabetical order, as other clients write them.
    entry e = object $ case body e of
      Text action text ->
        [("action", MP.putBool True) | action] <> [("mid", mid e), ("ppk", MP.putBin (peer e)), ("text", MP.putStr text), ("ts", MP.putWord (time e))]
      Shared (FileKind kind) fid ->
        [("fid", MP.putBin fid), ("fkind", MP.putWord (fromIntegral kind)), ("mid", mid e), ("ppk", MP.putBin (peer e)), ("ts", MP.putWord (time e))]
    mid = MP.putWord . fromIntegral . messageId
    object :: [(Text, Put)] -> Put
    object = MP.putMap MP.putStr id . V.fromList

-- | Decode a chatlog. Leave out entries that don't decode, as other clients
-- do.
decodeLog :: BS.ByteString -> Maybe [Entry]
decodeLog = either (const Nothing) (Just . rights . map (exact entry)) . exact (MP.getArrayHeader >>= (`replicateM` MP.getRawObject))
  where
    entry = do
      n <- MP.getMapHeader
      pairs <- replicateM n ((,) <$> MP.getStr <*> MP.getRawObject)
      let get key g = maybe (fail ("No " <> show key)) (either fail pure . exact g) (lookup key pairs)
          has key = key `elem` map fst pairs
      t <- get "ts" MP.getWord
      p <- get "ppk" MP.getBin
      m <- get "mid" MP.getWord
      when (m > fromIntegral (maxBound :: Word32)) (fail "Message ID out of range")
      b <- if has "text"
        then Text <$> (if has "action" then get "action" MP.getBool else pure False) <*> get "text" MP.getStr
        else Shared <$> (FileKind . fromIntegral <$> get "fkind" MP.getWord) <*> get "fid" MP.getBin
      pure (Entry t p (fromIntegral m) b)

-- | Read all of the bytes.
exact :: Get a -> BS.ByteString -> Either String a
exact g bs = case runGetOrFail g (BL.fromStrict bs) of
  Right (rest, _, x) | BL.null rest -> Right x
  Right _                           -> Left "Trailing bytes after value"
  Left (_, _, err)                  -> Left err
