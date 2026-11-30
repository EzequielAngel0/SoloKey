//! Lo que guarda el campo de un TOTP (NUC-8): semilla base32 o enlace `otpauth://`, escrito o importado por el
//! usuario. No entra en panico con cualquier texto y, si se lee, el codigo tiene los digitos que pide y le queda
//! entre 1 y el periodo.
#![no_main]

use libfuzzer_sys::fuzz_target;
use solokey_core::totp::{parse_field, totp};

fuzz_target!(|data: &[u8]| {
    let Ok(texto) = std::str::from_utf8(data) else {
        return;
    };
    let Some((semilla, p)) = parse_field(texto) else {
        return;
    };
    if let Some(c) = totp(&semilla, p, 1_794_752_903_340) {
        assert_eq!(c.code.len(), p.digits as usize, "digitos");
        assert!(c.code.bytes().all(|b| b.is_ascii_digit()), "solo digitos");
        assert!((1..=p.period).contains(&c.seconds_left), "segundos que quedan");
    }
});
