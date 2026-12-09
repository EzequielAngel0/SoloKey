//! CBOR minimo (RFC 8949) para lo que WebAuthn pide: enteros, bytes, texto y mapas, en la forma determinista de
//! CTAP2 (llaves de mapa ordenadas por largo y luego por bytes). Solo codifica: nada de lo que llega de fuera es CBOR.

/// Un valor CBOR de los que usa el autenticador.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Cbor {
    Int(i64),
    Bool(bool),
    Bytes(Vec<u8>),
    Text(String),
    Map(Vec<(Cbor, Cbor)>),
}

impl Cbor {
    pub fn text(s: &str) -> Cbor {
        Cbor::Text(s.to_owned())
    }

    pub fn encode(&self) -> Vec<u8> {
        let mut out = Vec::new();
        self.write(&mut out);
        out
    }

    fn write(&self, out: &mut Vec<u8>) {
        match self {
            Cbor::Int(n) if *n >= 0 => head(out, 0, *n as u64),
            Cbor::Int(n) => head(out, 1, (-1 - *n) as u64),
            Cbor::Bool(b) => out.push(if *b { 0xf5 } else { 0xf4 }),
            Cbor::Bytes(b) => {
                head(out, 2, b.len() as u64);
                out.extend_from_slice(b);
            }
            Cbor::Text(s) => {
                head(out, 3, s.len() as u64);
                out.extend_from_slice(s.as_bytes());
            }
            Cbor::Map(pairs) => {
                head(out, 5, pairs.len() as u64);
                let mut enc: Vec<(Vec<u8>, &Cbor)> =
                    pairs.iter().map(|(k, v)| (k.encode(), v)).collect();
                enc.sort_by(|a, b| a.0.len().cmp(&b.0.len()).then_with(|| a.0.cmp(&b.0)));
                for (k, v) in enc {
                    out.extend_from_slice(&k);
                    v.write(out);
                }
            }
        }
    }
}

/// Tipo mayor y argumento en su forma mas corta.
fn head(out: &mut Vec<u8>, major: u8, n: u64) {
    let m = major << 5;
    match n {
        0..=23 => out.push(m | n as u8),
        24..=0xff => out.extend_from_slice(&[m | 24, n as u8]),
        0x100..=0xffff => {
            out.push(m | 25);
            out.extend_from_slice(&(n as u16).to_be_bytes());
        }
        0x1_0000..=0xffff_ffff => {
            out.push(m | 26);
            out.extend_from_slice(&(n as u32).to_be_bytes());
        }
        _ => {
            out.push(m | 27);
            out.extend_from_slice(&n.to_be_bytes());
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hex(b: &[u8]) -> String {
        b.iter().map(|x| format!("{x:02x}")).collect()
    }

    /// Apendice A de RFC 8949.
    #[test]
    fn rfc8949_apendice_a() {
        let casos: [(Cbor, &str); 11] = [
            (Cbor::Int(0), "00"),
            (Cbor::Int(23), "17"),
            (Cbor::Int(24), "1818"),
            (Cbor::Int(1000), "1903e8"),
            (Cbor::Int(1_000_000), "1a000f4240"),
            (Cbor::Int(1_000_000_000_000), "1b000000e8d4a51000"),
            (Cbor::Int(-1), "20"),
            (Cbor::Int(-10), "29"),
            (Cbor::Int(-1000), "3903e7"),
            (Cbor::Bytes(vec![1, 2, 3, 4]), "4401020304"),
            (Cbor::text("IETF"), "6449455446"),
        ];
        for (v, want) in casos {
            assert_eq!(hex(&v.encode()), want, "{v:?}");
        }
        assert_eq!(hex(&Cbor::Map(vec![]).encode()), "a0");
        assert_eq!(hex(&Cbor::Bool(true).encode()), "f5");
        assert_eq!(hex(&Cbor::Bool(false).encode()), "f4");
        // {1: 2, 3: 4}
        let m = Cbor::Map(vec![
            (Cbor::Int(3), Cbor::Int(4)),
            (Cbor::Int(1), Cbor::Int(2)),
        ]);
        assert_eq!(hex(&m.encode()), "a201020304");
        // {"a": 1, "b": [2, 3]} sin listas aqui: {"a": 1, "b": 2}
        let m = Cbor::Map(vec![
            (Cbor::text("b"), Cbor::Int(2)),
            (Cbor::text("a"), Cbor::Int(1)),
        ]);
        assert_eq!(hex(&m.encode()), "a2616101616202");
    }

    /// El orden canonico de CTAP2: por largo de la llave codificada y luego por bytes.
    #[test]
    fn llaves_en_orden_ctap2() {
        let m = Cbor::Map(vec![
            (Cbor::text("authData"), Cbor::Int(0)),
            (Cbor::text("fmt"), Cbor::Int(0)),
            (Cbor::text("attStmt"), Cbor::Int(0)),
        ]);
        let b = m.encode();
        let pos = |s: &str| {
            b.windows(s.len())
                .position(|w| w == s.as_bytes())
                .expect("esta")
        };
        assert!(pos("fmt") < pos("attStmt") && pos("attStmt") < pos("authData"));
        // Llave COSE: 1, 3, -1, -2, -3
        let k = Cbor::Map(vec![
            (Cbor::Int(-3), Cbor::Int(0)),
            (Cbor::Int(-1), Cbor::Int(0)),
            (Cbor::Int(3), Cbor::Int(0)),
            (Cbor::Int(-2), Cbor::Int(0)),
            (Cbor::Int(1), Cbor::Int(0)),
        ]);
        assert_eq!(hex(&k.encode()), "a5010003002000210022 00".replace(' ', ""));
    }
}
