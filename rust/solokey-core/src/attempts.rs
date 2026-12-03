//! Intentos fallidos de la maestra y plazo de espera (SEC-015), en el nucleo.
//!
//! La cuenta de fallos va en un archivo junto a la boveda (`intentos`): sobrevive a cerrar la app y existe antes de
//! migrar la v1. El plazo NO se mide con la hora del sistema (atrasarla lo acortaba en la v1): vive en memoria como
//! un `Instant` (reloj monotono). Si el proceso arranca con fallos ya contados, el plazo entero empieza de nuevo:
//! reiniciar la app nunca acorta la espera. El fallo se cuenta ANTES de Argon2id (matar la app a media derivacion no
//! lo borra) y todo va bajo un candado, asi dos aperturas a la vez no leen la misma cuenta.
//!
//! En Android el reloj monotono se detiene con el equipo dormido: la espera puede durar mas, nunca menos.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, MutexGuard, OnceLock};
use std::time::{Duration, Instant};

use crate::error::CoreError;

/// Intentos sin castigo antes del primer plazo.
pub const FREE_ATTEMPTS: u32 = 4;
/// Primer plazo; se dobla con cada fallo.
pub const BASE_LOCKOUT_SECS: u64 = 15;
/// Tope del plazo (15 minutos).
pub const MAX_LOCKOUT_SECS: u64 = 900;

const FILE_NAME: &str = "intentos";

/// Plazo tras `failed` fallos seguidos: 1 a 4 nada, el 5.o 15 s, el 6.o 30 s... hasta 15 min (el de la v1).
pub fn lockout_for(failed: u32) -> Duration {
    if failed <= FREE_ATTEMPTS {
        return Duration::ZERO;
    }
    let steps = failed - FREE_ATTEMPTS - 1;
    if steps >= 6 {
        return Duration::from_secs(MAX_LOCKOUT_SECS);
    }
    Duration::from_secs((BASE_LOCKOUT_SECS << steps).min(MAX_LOCKOUT_SECS))
}

/// Fallos seguidos y lo que falta del plazo.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Attempts {
    pub failed: u32,
    pub lockout_remaining: Duration,
}

/// Plazos en memoria por directorio de datos. El del proceso es [`global`]; las pruebas crean el suyo (uno nuevo
/// equivale a reiniciar la app).
#[derive(Default)]
pub struct Guard {
    deadlines: Mutex<HashMap<PathBuf, Instant>>,
}

/// El del proceso, con el reloj monotono.
pub fn global() -> &'static Guard {
    static G: OnceLock<Guard> = OnceLock::new();
    G.get_or_init(Guard::default)
}

impl Guard {
    fn lock(&self) -> MutexGuard<'_, HashMap<PathBuf, Instant>> {
        self.deadlines.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Fallos y plazo restante, para la pantalla de desbloqueo.
    pub fn state(&self, dir: &Path, now: Instant) -> Attempts {
        let mut map = self.lock();
        let failed = read_count(dir);
        let deadline = deadline(&mut map, dir, failed, now);
        Attempts {
            failed,
            lockout_remaining: deadline.saturating_duration_since(now),
        }
    }

    /// Corre `open` (una apertura con la maestra) si no hay plazo: `LockedOut` sin derivar si lo hay. Cuenta el
    /// intento antes de `open`; `WrongPassword` lo deja contado y pone el plazo, el exito borra la cuenta y otro
    /// error (no fue un intento de adivinar) la devuelve a como estaba.
    pub fn guarded<T>(
        &self,
        dir: &Path,
        clock: impl Fn() -> Instant,
        open: impl FnOnce() -> Result<T, CoreError>,
    ) -> Result<T, CoreError> {
        let mut map = self.lock();
        let failed = read_count(dir);
        let now = clock();
        if deadline(&mut map, dir, failed, now) > now {
            return Err(CoreError::LockedOut);
        }
        let counted = failed.saturating_add(1);
        write_count(dir, counted)?;
        match open() {
            Ok(v) => {
                map.remove(dir);
                write_count(dir, 0)?;
                Ok(v)
            }
            Err(CoreError::WrongPassword) => {
                map.insert(dir.to_path_buf(), clock() + lockout_for(counted));
                Err(CoreError::WrongPassword)
            }
            Err(e) => {
                // Si no se puede devolver, la cuenta queda uno arriba: el lado seguro.
                let _ = write_count(dir, failed);
                Err(e)
            }
        }
    }

    /// Borra la cuenta y el plazo: al crear o borrar la boveda, recuperarla con el codigo o abrirla con el
    /// celular emparejado.
    pub fn reset(&self, dir: &Path) -> Result<(), CoreError> {
        let mut map = self.lock();
        map.remove(dir);
        write_count(dir, 0)
    }
}

/// El plazo en memoria; sin fallos en el disco no hay (alguien borro la carpeta de datos por fuera del nucleo).
fn deadline(map: &mut HashMap<PathBuf, Instant>, dir: &Path, failed: u32, now: Instant) -> Instant {
    if failed == 0 {
        map.remove(dir);
        return now;
    }
    *map.entry(dir.to_path_buf())
        .or_insert_with(|| now + lockout_for(failed))
}

/// Sin archivo, cero. Ilegible tambien: no se le cierra la boveda al dueno por un archivo danado.
fn read_count(dir: &Path) -> u32 {
    std::fs::read_to_string(dir.join(FILE_NAME))
        .ok()
        .and_then(|s| s.trim().parse().ok())
        .unwrap_or(0)
}

fn write_count(dir: &Path, n: u32) -> Result<(), CoreError> {
    let p = dir.join(FILE_NAME);
    let r = if n == 0 {
        match std::fs::remove_file(&p) {
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
            r => r,
        }
    } else {
        std::fs::create_dir_all(dir).and_then(|_| std::fs::write(&p, n.to_string()))
    };
    r.map_err(|e| CoreError::Io(e.to_string()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;

    /// Reloj de prueba: solo avanza cuando la prueba lo dice.
    struct Reloj(Cell<Instant>);

    impl Reloj {
        fn new() -> Self {
            Reloj(Cell::new(Instant::now()))
        }
        fn ahora(&self) -> Instant {
            self.0.get()
        }
        fn avanzar(&self, s: u64) {
            self.0.set(self.0.get() + Duration::from_secs(s));
        }
    }

    fn fallar(g: &Guard, dir: &Path, r: &Reloj) -> Result<(), CoreError> {
        g.guarded(dir, || r.ahora(), || Err::<(), _>(CoreError::WrongPassword))
    }

    #[test]
    fn el_plazo_escala_como_en_la_v1() {
        for i in 0..=FREE_ATTEMPTS {
            assert_eq!(lockout_for(i), Duration::ZERO);
        }
        let s = |n| Duration::from_secs(n);
        assert_eq!(lockout_for(5), s(15));
        assert_eq!(lockout_for(6), s(30));
        assert_eq!(lockout_for(7), s(60));
        assert_eq!(lockout_for(8), s(120));
        assert_eq!(lockout_for(9), s(240));
        assert_eq!(lockout_for(10), s(480));
        assert_eq!(lockout_for(11), s(MAX_LOCKOUT_SECS));
        assert_eq!(lockout_for(u32::MAX), s(MAX_LOCKOUT_SECS));
        for i in 1..60 {
            assert!(lockout_for(i) >= lockout_for(i - 1));
        }
    }

    /// Con el plazo puesto ni la maestra buena entra, y no se deriva (Argon2id no corre).
    #[test]
    fn cinco_fallos_bloquean_aunque_la_maestra_sea_buena() {
        let d = tempfile::tempdir().unwrap();
        let (g, r) = (Guard::default(), Reloj::new());
        for _ in 0..FREE_ATTEMPTS {
            assert_eq!(fallar(&g, d.path(), &r), Err(CoreError::WrongPassword));
            assert_eq!(
                g.state(d.path(), r.ahora()).lockout_remaining,
                Duration::ZERO
            );
        }
        assert_eq!(fallar(&g, d.path(), &r), Err(CoreError::WrongPassword));
        assert_eq!(
            g.state(d.path(), r.ahora()),
            Attempts {
                failed: 5,
                lockout_remaining: Duration::from_secs(15)
            }
        );

        let derivo = Cell::new(false);
        let buena = || {
            derivo.set(true);
            Ok(())
        };
        assert_eq!(
            g.guarded(d.path(), || r.ahora(), buena),
            Err(CoreError::LockedOut)
        );
        assert!(!derivo.get());

        r.avanzar(15);
        assert_eq!(g.guarded(d.path(), || r.ahora(), || Ok(())), Ok(()));
        assert_eq!(g.state(d.path(), r.ahora()).failed, 0);
    }

    /// Reiniciar la app (un `Guard` nuevo) no acorta la espera: el plazo entero empieza de nuevo.
    #[test]
    fn reiniciar_no_acorta_la_espera() {
        let d = tempfile::tempdir().unwrap();
        let r = Reloj::new();
        let antes = Guard::default();
        for _ in 0..6 {
            let _ = fallar(&antes, d.path(), &r);
            r.avanzar(60);
        }
        r.avanzar(20); // quedaban 10 de los 30 s
        drop(antes);

        let despues = Guard::default();
        assert_eq!(
            despues.state(d.path(), r.ahora()),
            Attempts {
                failed: 6,
                lockout_remaining: Duration::from_secs(30)
            }
        );
        assert_eq!(fallar(&despues, d.path(), &r), Err(CoreError::LockedOut));
    }

    /// El plazo no depende de la hora del sistema: el modulo no la lee (en la v1 atrasarla acortaba la espera).
    #[test]
    fn no_usa_la_hora_del_sistema() {
        let fuente = include_str!("attempts.rs");
        for prohibido in [concat!("System", "Time"), concat!("UNIX_", "EPOCH")] {
            assert!(!fuente.contains(prohibido), "{prohibido}");
        }
    }

    /// Matar la app a media derivacion no borra el intento: ya estaba contado.
    #[test]
    fn el_fallo_se_cuenta_antes_de_derivar() {
        let d = tempfile::tempdir().unwrap();
        let (g, r) = (Guard::default(), Reloj::new());
        let _ = fallar(&g, d.path(), &r);
        let visto = Cell::new(0);
        let _ = g.guarded(
            d.path(),
            || r.ahora(),
            || {
                visto.set(read_count(d.path()));
                Err::<(), _>(CoreError::WrongPassword)
            },
        );
        assert_eq!(visto.get(), 2);
    }

    /// Un error que no es de la maestra (archivo, formato) no cuenta como intento.
    #[test]
    fn otro_error_no_cuenta() {
        let d = tempfile::tempdir().unwrap();
        let (g, r) = (Guard::default(), Reloj::new());
        let _ = fallar(&g, d.path(), &r);
        let _ = g.guarded(d.path(), || r.ahora(), || Err::<(), _>(CoreError::NotFound));
        assert_eq!(g.state(d.path(), r.ahora()).failed, 1);
    }

    /// Borrar o crear la boveda deja la cuenta en cero, tambien en memoria.
    #[test]
    fn reiniciar_la_cuenta() {
        let d = tempfile::tempdir().unwrap();
        let (g, r) = (Guard::default(), Reloj::new());
        for _ in 0..7 {
            let _ = fallar(&g, d.path(), &r);
        }
        g.reset(d.path()).unwrap();
        assert_eq!(
            g.state(d.path(), r.ahora()),
            Attempts {
                failed: 0,
                lockout_remaining: Duration::ZERO
            }
        );
        assert!(!d.path().join(FILE_NAME).exists());

        // Borrar la carpeta por fuera del nucleo (sin `reset`) tampoco deja un plazo colgado en memoria.
        for _ in 0..7 {
            let _ = fallar(&g, d.path(), &r);
        }
        std::fs::remove_file(d.path().join(FILE_NAME)).unwrap();
        assert_eq!(
            g.state(d.path(), r.ahora()).lockout_remaining,
            Duration::ZERO
        );
    }
}
