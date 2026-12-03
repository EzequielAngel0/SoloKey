//! La DEK de la boveda abierta, en una pagina propia bloqueada en RAM (SEC-014).
//!
//! Bloqueada (`mlock` en Linux y Android, `VirtualLock` en Windows) no va al archivo de intercambio; en Linux y
//! Android ademas queda fuera de un volcado del proceso (`MADV_DONTDUMP`). Es lo mejor que deje el SO: si no deja
//! (limite de memoria bloqueada, conjunto de trabajo chico), la clave sigue funcionando sin bloquear y la boveda
//! abre igual. No cubre la hibernacion ni el volcado de Windows, ni los buffers de Argon2id, ni lo que ya esta en
//! Dart.
//!
//! La pagina es solo de esta clave: desbloquear no se cuenta por llamada, y si dos claves compartieran pagina,
//! soltar una desbloquearia la otra. Al soltarse: cero, desbloquear, liberar.
#![allow(unsafe_code)]

use std::alloc::{alloc_zeroed, dealloc, Layout};
use std::ptr::NonNull;

use zeroize::Zeroize;

use crate::crypto::{SecretKey, KEY_LEN};

pub struct LockedKey {
    ptr: NonNull<u8>,
    layout: Layout,
    locked: bool,
}

// SAFETY: la pagina es propia y solo se lee por `&self`; nada la comparte.
unsafe impl Send for LockedKey {}
// SAFETY: igual; no hay mutacion interior.
unsafe impl Sync for LockedKey {}

impl LockedKey {
    pub fn new(key: &SecretKey) -> Self {
        let page = os::page_size().max(KEY_LEN);
        let layout = Layout::from_size_align(page, page).expect("tamano de pagina valido");
        // SAFETY: `layout` no mide cero.
        let raw = unsafe { alloc_zeroed(layout) };
        let ptr = NonNull::new(raw).unwrap_or_else(|| std::alloc::handle_alloc_error(layout));
        let locked = os::lock(ptr.as_ptr(), page);
        // SAFETY: `ptr` apunta a `page >= KEY_LEN` bytes propios que no se solapan con `key`.
        unsafe { std::ptr::copy_nonoverlapping(key.as_ptr(), ptr.as_ptr(), KEY_LEN) };
        LockedKey {
            ptr,
            layout,
            locked,
        }
    }

    /// Si el SO dejo bloquearla.
    pub fn is_locked(&self) -> bool {
        self.locked
    }
}

impl AsRef<[u8]> for LockedKey {
    fn as_ref(&self) -> &[u8] {
        // SAFETY: los primeros `KEY_LEN` bytes de la pagina son la clave y viven lo que `self`.
        unsafe { std::slice::from_raw_parts(self.ptr.as_ptr(), KEY_LEN) }
    }
}

impl Drop for LockedKey {
    fn drop(&mut self) {
        let len = self.layout.size();
        // SAFETY: la pagina es propia y nadie mas la tiene prestada al soltarse.
        unsafe { std::slice::from_raw_parts_mut(self.ptr.as_ptr(), len) }.zeroize();
        if self.locked {
            os::unlock(self.ptr.as_ptr(), len);
        }
        // SAFETY: se pidio con este mismo `layout`.
        unsafe { dealloc(self.ptr.as_ptr(), self.layout) };
    }
}

impl std::fmt::Debug for LockedKey {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("LockedKey")
            .field("locked", &self.locked)
            .finish_non_exhaustive()
    }
}

#[cfg(unix)]
mod os {
    pub fn page_size() -> usize {
        // SAFETY: `sysconf` solo lee una constante del sistema.
        let n = unsafe { libc::sysconf(libc::_SC_PAGESIZE) };
        if n > 0 {
            n as usize
        } else {
            4096
        }
    }

    pub fn lock(p: *mut u8, len: usize) -> bool {
        #[cfg(any(target_os = "linux", target_os = "android"))]
        // SAFETY: `p..p+len` es una pagina propia. Si falla, solo queda dentro de un volcado.
        unsafe {
            libc::madvise(p.cast(), len, libc::MADV_DONTDUMP);
        }
        // SAFETY: `p..p+len` es una pagina propia y viva.
        unsafe { libc::mlock(p.cast(), len) == 0 }
    }

    pub fn unlock(p: *mut u8, len: usize) {
        // SAFETY: la misma pagina que se bloqueo.
        unsafe {
            libc::munlock(p.cast(), len);
        }
    }
}

#[cfg(windows)]
mod os {
    use windows_sys::Win32::System::Memory::{VirtualLock, VirtualUnlock};
    use windows_sys::Win32::System::SystemInformation::{GetSystemInfo, SYSTEM_INFO};

    pub fn page_size() -> usize {
        // SAFETY: `GetSystemInfo` llena la estructura que se le pasa; cero es un valor valido para ella.
        let info = unsafe {
            let mut info: SYSTEM_INFO = std::mem::zeroed();
            GetSystemInfo(&mut info);
            info
        };
        (info.dwPageSize as usize).max(4096)
    }

    pub fn lock(p: *mut u8, len: usize) -> bool {
        // SAFETY: `p..p+len` es una pagina propia y viva.
        unsafe { VirtualLock(p.cast(), len) != 0 }
    }

    pub fn unlock(p: *mut u8, len: usize) {
        // SAFETY: la misma pagina que se bloqueo.
        unsafe {
            VirtualUnlock(p.cast(), len);
        }
    }
}

#[cfg(not(any(unix, windows)))]
mod os {
    pub fn page_size() -> usize {
        4096
    }

    pub fn lock(_p: *mut u8, _len: usize) -> bool {
        false
    }

    pub fn unlock(_p: *mut u8, _len: usize) {}
}
