#![no_std]
/// One attention word. Its producer defines ID and kind semantics.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Attention(u32);
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DecodeError {
    MissingValidBit,
}
impl Attention {
    pub const fn new(id: u16, kind: u8, flags: u8) -> Option<Self> {
        if flags > 127 {
            None
        } else {
            Some(Self(
                0x8000_0000 | ((flags as u32) << 24) | ((kind as u32) << 16) | id as u32,
            ))
        }
    }
    pub const fn word(self) -> u32 {
        self.0
    }
    pub const fn id(self) -> u16 {
        self.0 as u16
    }
    pub const fn kind(self) -> u8 {
        (self.0 >> 16) as u8
    }
    pub const fn flags(self) -> u8 {
        ((self.0 >> 24) & 127) as u8
    }
    pub const fn decode(word: u32) -> Result<Option<Self>, DecodeError> {
        if word == 0 {
            Ok(None)
        } else if word & 0x8000_0000 == 0 {
            Err(DecodeError::MissingValidBit)
        } else {
            Ok(Some(Self(word)))
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn fixed_wire_layout() {
        let n = Attention::new(0x1234, 0x56, 0x27).unwrap();
        assert_eq!(n.word(), 0xa756_1234);
        assert_eq!(n.word().to_le_bytes(), [0x34, 0x12, 0x56, 0xa7]);
        assert_eq!(Attention::decode(n.word()), Ok(Some(n)));
    }
    #[test]
    fn zero_payload_is_not_empty() {
        assert_eq!(Attention::decode(0), Ok(None));
        let n = Attention::new(0, 0, 0).unwrap();
        assert_eq!(n.word(), 0x8000_0000);
        assert_eq!(Attention::decode(n.word()), Ok(Some(n)));
    }
    #[test]
    fn invalid_words_and_flags_rejected() {
        for bit in 0..31 {
            assert_eq!(
                Attention::decode(1u32 << bit),
                Err(DecodeError::MissingValidBit)
            );
        }
        for flags in 128..=255 {
            assert_eq!(Attention::new(1, 1, flags), None);
        }
    }
    #[test]
    fn all_ids_preserved() {
        for id in 0..=u16::MAX {
            let n = Attention::new(id, 0xa5, 0x5a).unwrap();
            let d = Attention::decode(n.word()).unwrap().unwrap();
            assert_eq!((d.id(), d.kind(), d.flags()), (id, 0xa5, 0x5a));
        }
    }
    #[test]
    fn all_kinds_and_flags_preserved() {
        for kind in 0..=255 {
            for flags in 0..=127 {
                let n = Attention::new(0xbeef, kind, flags).unwrap();
                assert_eq!((n.id(), n.kind(), n.flags()), (0xbeef, kind, flags));
            }
        }
    }
}
