//! Zero-allocation, SIMD-accelerated (`memchr`/`memchr2`) field-skipping JSON parser for
//! Homebrew's `formula.json` and `cask.json`.

use memchr::{memchr, memchr2};
use std::borrow::Cow;

pub(crate) struct FastFormula {
    pub name: String,
    pub desc: String,
    pub homepage: String,
    pub stable: String,
    pub revision: u32,
}

pub(crate) struct FastCask {
    pub token: String,
    pub desc: String,
    pub version: String,
    pub homepage: String,
}

struct JsonScanner<'a> {
    b: &'a [u8],
    pos: usize,
    unescape_buf: Vec<u8>,
}

impl<'a> JsonScanner<'a> {
    #[inline]
    fn new(b: &'a [u8]) -> Self {
        Self {
            b,
            pos: 0,
            unescape_buf: Vec::with_capacity(256),
        }
    }

    #[inline]
    fn skip_ws(&mut self) {
        while self.pos < self.b.len() {
            match self.b[self.pos] {
                b' ' | b'\n' | b'\r' | b'\t' => self.pos += 1,
                _ => break,
            }
        }
    }

    #[inline]
    fn peek(&self) -> Option<u8> {
        self.b.get(self.pos).copied()
    }

    #[inline]
    fn skip_string(&mut self) -> bool {
        if self.peek() != Some(b'"') {
            return false;
        }
        self.pos += 1;
        while self.pos < self.b.len() {
            let Some(rel) = memchr2(b'"', b'\\', &self.b[self.pos..]) else {
                return false;
            };
            self.pos += rel;
            if self.b[self.pos] == b'"' {
                self.pos += 1;
                return true;
            }
            self.pos += 2;
        }
        false
    }

    fn read_string_cow(&mut self) -> Option<Cow<'a, str>> {
        if self.peek() != Some(b'"') {
            return None;
        }
        self.pos += 1;
        let start = self.pos;
        let first_special = memchr2(b'"', b'\\', &self.b[start..])?;
        if self.b[start + first_special] == b'"' {
            let s = std::str::from_utf8(&self.b[start..start + first_special]).ok()?;
            self.pos = start + first_special + 1;
            return Some(Cow::Borrowed(s));
        }

        self.unescape_buf.clear();
        self.unescape_buf
            .extend_from_slice(&self.b[start..start + first_special]);
        self.pos = start + first_special;

        while self.pos < self.b.len() {
            let ch = self.b[self.pos];
            if ch == b'"' {
                self.pos += 1;
                let s = String::from_utf8(self.unescape_buf.clone()).ok()?;
                return Some(Cow::Owned(s));
            }
            if ch == b'\\' {
                self.pos += 1;
                let esc = *self.b.get(self.pos)?;
                self.pos += 1;
                match esc {
                    b'"' => self.unescape_buf.push(b'"'),
                    b'\\' => self.unescape_buf.push(b'\\'),
                    b'/' => self.unescape_buf.push(b'/'),
                    b'b' => self.unescape_buf.push(0x08),
                    b'f' => self.unescape_buf.push(0x0C),
                    b'n' => self.unescape_buf.push(b'\n'),
                    b'r' => self.unescape_buf.push(b'\r'),
                    b't' => self.unescape_buf.push(b'\t'),
                    b'u' => {
                        if self.pos + 4 > self.b.len() {
                            return None;
                        }
                        let hex = std::str::from_utf8(&self.b[self.pos..self.pos + 4]).ok()?;
                        let code = u16::from_str_radix(hex, 16).ok()?;
                        self.pos += 4;
                        let scalar = if (0xD800..=0xDBFF).contains(&code)
                            && self.pos + 6 <= self.b.len()
                            && self.b[self.pos] == b'\\'
                            && self.b[self.pos + 1] == b'u'
                        {
                            let hex2 =
                                std::str::from_utf8(&self.b[self.pos + 2..self.pos + 6]).ok()?;
                            let low = u16::from_str_radix(hex2, 16).ok()?;
                            if (0xDC00..=0xDFFF).contains(&low) {
                                self.pos += 6;
                                let cp = 0x10000
                                    + (((code as u32 - 0xD800) << 10) | (low as u32 - 0xDC00));
                                char::from_u32(cp).unwrap_or('\u{FFFD}')
                            } else {
                                '\u{FFFD}'
                            }
                        } else {
                            char::from_u32(code as u32).unwrap_or('\u{FFFD}')
                        };
                        let mut tmp = [0u8; 4];
                        self.unescape_buf
                            .extend_from_slice(scalar.encode_utf8(&mut tmp).as_bytes());
                    }
                    _ => return None,
                }
            } else {
                let next_special = memchr2(b'"', b'\\', &self.b[self.pos..])?;
                self.unescape_buf
                    .extend_from_slice(&self.b[self.pos..self.pos + next_special]);
                self.pos += next_special;
            }
        }
        None
    }

    #[inline]
    fn read_u32(&mut self) -> Option<u32> {
        self.skip_ws();
        let start = self.pos;
        let mut val: u32 = 0;
        while self.pos < self.b.len() && self.b[self.pos].is_ascii_digit() {
            val = val
                .saturating_mul(10)
                .saturating_add((self.b[self.pos] - b'0') as u32);
            self.pos += 1;
        }
        if self.pos == start {
            None
        } else {
            Some(val)
        }
    }

    fn skip_value(&mut self) -> bool {
        self.skip_ws();
        let Some(ch) = self.peek() else {
            return false;
        };
        match ch {
            b'"' => self.skip_string(),
            b'{' | b'[' => {
                let mut depth: usize = 1;
                self.pos += 1;
                while self.pos < self.b.len() && depth > 0 {
                    match self.b[self.pos] {
                        b'"' => {
                            if !self.skip_string() {
                                return false;
                            }
                        }
                        b'{' | b'[' => {
                            depth += 1;
                            self.pos += 1;
                        }
                        b'}' | b']' => {
                            depth -= 1;
                            self.pos += 1;
                        }
                        _ => self.pos += 1,
                    }
                }
                depth == 0
            }
            _ => {
                while self.pos < self.b.len() {
                    match self.b[self.pos] {
                        b',' | b'}' | b']' | b' ' | b'\n' | b'\r' | b'\t' => break,
                        _ => self.pos += 1,
                    }
                }
                true
            }
        }
    }

    fn read_opt_string(&mut self) -> Option<Option<String>> {
        self.skip_ws();
        if self.peek() == Some(b'n') {
            if self.b[self.pos..].starts_with(b"null") {
                self.pos += 4;
                return Some(None);
            }
            return None;
        }
        let s = self.read_string_cow()?;
        Some(Some(s.into_owned()))
    }

    fn read_versions_stable(&mut self) -> Option<String> {
        self.skip_ws();
        if self.peek() == Some(b'n') && self.b[self.pos..].starts_with(b"null") {
            self.pos += 4;
            return Some(String::new());
        }
        if self.peek() != Some(b'{') {
            return None;
        }
        self.pos += 1;
        let mut stable = String::new();
        loop {
            self.skip_ws();
            if self.peek() == Some(b'}') {
                self.pos += 1;
                return Some(stable);
            }
            let key = self.read_string_cow()?;
            self.skip_ws();
            if self.peek() != Some(b':') {
                return None;
            }
            self.pos += 1;
            if key == "stable" {
                if let Some(val) = self.read_opt_string()? {
                    stable = val;
                }
            } else if !self.skip_value() {
                return None;
            }
            self.skip_ws();
            match self.peek() {
                Some(b',') => self.pos += 1,
                Some(b'}') => {
                    self.pos += 1;
                    return Some(stable);
                }
                _ => return None,
            }
        }
    }
}

pub(crate) fn parse_formulae_fast(bytes: &[u8]) -> Option<Vec<FastFormula>> {
    let mut sc = JsonScanner::new(bytes);
    sc.skip_ws();
    if sc.peek() != Some(b'[') {
        return None;
    }
    sc.pos += 1;
    let mut out = Vec::with_capacity(8_000);

    loop {
        sc.skip_ws();
        if sc.peek() == Some(b']') {
            return Some(out);
        }
        if sc.peek() != Some(b'{') {
            return None;
        }
        sc.pos += 1;

        let mut name = String::new();
        let mut desc = String::new();
        let mut homepage = String::new();
        let mut stable = String::new();
        let mut revision: u32 = 0;

        loop {
            sc.skip_ws();
            if sc.peek() == Some(b'}') {
                sc.pos += 1;
                break;
            }
            let key = sc.read_string_cow()?;
            sc.skip_ws();
            if sc.peek() != Some(b':') {
                return None;
            }
            sc.pos += 1;

            match key.as_ref() {
                "name" => {
                    if let Some(v) = sc.read_opt_string()? {
                        name = v;
                    }
                }
                "desc" => {
                    if let Some(v) = sc.read_opt_string()? {
                        desc = v;
                    }
                }
                "homepage" => {
                    if let Some(v) = sc.read_opt_string()? {
                        homepage = v;
                    }
                }
                "versions" => {
                    stable = sc.read_versions_stable()?;
                }
                "revision" => {
                    revision = sc.read_u32().unwrap_or(0);
                }
                _ => {
                    if !sc.skip_value() {
                        return None;
                    }
                }
            }

            sc.skip_ws();
            match sc.peek() {
                Some(b',') => sc.pos += 1,
                Some(b'}') => {
                    sc.pos += 1;
                    break;
                }
                _ => return None,
            }
        }

        if !name.is_empty() {
            out.push(FastFormula {
                name,
                desc,
                homepage,
                stable,
                revision,
            });
        }

        sc.skip_ws();
        match sc.peek() {
            Some(b',') => sc.pos += 1,
            Some(b']') => return Some(out),
            _ => return None,
        }
    }
}

pub(crate) fn parse_casks_fast(bytes: &[u8]) -> Option<Vec<FastCask>> {
    let mut sc = JsonScanner::new(bytes);
    sc.skip_ws();
    if sc.peek() != Some(b'[') {
        return None;
    }
    sc.pos += 1;
    let mut out = Vec::with_capacity(8_000);

    loop {
        sc.skip_ws();
        if sc.peek() == Some(b']') {
            return Some(out);
        }
        if sc.peek() != Some(b'{') {
            return None;
        }
        sc.pos += 1;

        let mut token = String::new();
        let mut desc = String::new();
        let mut version = String::new();
        let mut homepage = String::new();

        loop {
            sc.skip_ws();
            if sc.peek() == Some(b'}') {
                sc.pos += 1;
                break;
            }
            let key = sc.read_string_cow()?;
            sc.skip_ws();
            if sc.peek() != Some(b':') {
                return None;
            }
            sc.pos += 1;

            match key.as_ref() {
                "token" => {
                    if let Some(v) = sc.read_opt_string()? {
                        token = v;
                    }
                }
                "desc" => {
                    if let Some(v) = sc.read_opt_string()? {
                        desc = v;
                    }
                }
                "version" => {
                    if let Some(v) = sc.read_opt_string()? {
                        version = v;
                    }
                }
                "homepage" => {
                    if let Some(v) = sc.read_opt_string()? {
                        homepage = v;
                    }
                }
                _ => {
                    if !sc.skip_value() {
                        return None;
                    }
                }
            }

            sc.skip_ws();
            match sc.peek() {
                Some(b',') => sc.pos += 1,
                Some(b'}') => {
                    sc.pos += 1;
                    break;
                }
                _ => return None,
            }
        }

        if !token.is_empty() {
            out.push(FastCask {
                token,
                desc,
                version,
                homepage,
            });
        }

        sc.skip_ws();
        match sc.peek() {
            Some(b',') => sc.pos += 1,
            Some(b']') => return Some(out),
            _ => return None,
        }
    }
}

#[cfg_attr(not(test), allow(dead_code))]
pub(crate) fn extract_receipt_tap(bytes: &[u8]) -> Option<String> {
    let needle = b"\"tap\"";
    let mut offset = 0;
    while offset < bytes.len() {
        let rel = memchr(b'"', &bytes[offset..])?;
        let idx = offset + rel;
        if bytes[idx..].starts_with(needle) {
            let mut sc = JsonScanner::new(&bytes[idx + needle.len()..]);
            sc.skip_ws();
            if sc.peek() == Some(b':') {
                sc.pos += 1;
                if let Some(Some(tap)) = sc.read_opt_string() {
                    return Some(tap);
                }
            }
        }
        offset = idx + 1;
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fast_formula_and_cask_parsers_skip_heavy_fields_and_unescape() {
        let formulae = br#"[
            {
                "name": "ripgrep",
                "desc": "Search tool like \"grep\" & friends",
                "homepage": "https://burntsushi.net",
                "versions": {"stable": "14.1.0", "head": "HEAD", "bottle": true},
                "bottle": {"stable": {"files": {"arm64": {"sha256": "abc"}}}},
                "dependencies": ["pcre2"],
                "revision": 2
            }
        ]"#;
        let parsed = parse_formulae_fast(formulae).unwrap();
        assert_eq!(parsed.len(), 1);
        assert_eq!(parsed[0].name, "ripgrep");
        assert_eq!(parsed[0].desc, "Search tool like \"grep\" & friends");
        assert_eq!(parsed[0].stable, "14.1.0");
        assert_eq!(parsed[0].revision, 2);

        let casks = br#"[
            {
                "token": "visual-studio-code",
                "desc": "Open-source code editor",
                "version": "1.95.0",
                "homepage": "https://code.visualstudio.com",
                "artifacts": [{"app": ["Visual Studio Code.app"]}]
            }
        ]"#;
        let parsed_c = parse_casks_fast(casks).unwrap();
        assert_eq!(parsed_c.len(), 1);
        assert_eq!(parsed_c[0].token, "visual-studio-code");
        assert_eq!(parsed_c[0].version, "1.95.0");

        let receipt = br#"{"homebrew_version":"4.4.0","source":{"tap":"homebrew/core","spec":"stable"}}"#;
        assert_eq!(extract_receipt_tap(receipt).as_deref(), Some("homebrew/core"));
    }
}
