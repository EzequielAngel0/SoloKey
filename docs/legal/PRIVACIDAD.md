# Aviso de privacidad de SoloKey

**Última actualización:** 6 de diciembre de 2026 (versión 2.0.0)

## Resumen en una línea

SoloKey no recopila, no transmite al desarrollador y no vende ningún dato tuyo. Tu bóveda vive cifrada en tus dispositivos.

## 1. Responsable

SoloKey es una aplicación de código abierto desarrollada por **Ángel Ezequiel Barbosa Lomelí** ("el desarrollador"). El
contacto está en la sección 8.

## 2. Qué datos recopilamos

**Ninguno.** SoloKey:

- No requiere crear una cuenta ni dar datos personales.
- No incluye telemetría, analítica, identificadores de publicidad ni rastreo.
- No envía tu bóveda, tus contraseñas ni tus archivos a ningún servidor. No existe ningún servidor de SoloKey.

## 3. Dónde viven tus datos

- Todo (credenciales, códigos TOTP, archivos seguros) se guarda **en tu dispositivo**, cifrado con AES-256-GCM. La clave se
  protege con tu contraseña maestra por medio de Argon2id; la contraseña no se guarda.
- Los respaldos que exportes quedan donde tú los guardes.
- El desarrollador **no puede** abrir ni recuperar tu bóveda. Si pierdes la contraseña maestra y el código de recuperación, los
  datos son irrecuperables por diseño.

## 4. Funciones que usan la red

SoloKey funciona sin internet. Solo estas funciones usan la red, y solo si las activas:

| Función | De fábrica | Qué viaja y a dónde |
|---|---|---|
| Sincronización entre tus dispositivos (incluye desbloquear la computadora desde el celular) | Apagada hasta que emparejas | Tus datos van **directo de un dispositivo al otro por tu red local**, en un canal cifrado de extremo a extremo (protocolo Noise). No pasan por internet ni por servidores de nadie |
| Búsqueda de filtraciones (Have I Been Pwned) | Apagada | A `api.pwnedpasswords.com` se envían solo **5 caracteres** del hash SHA-1 de cada contraseña (k-anonimato). La contraseña no sale del dispositivo |

La búsqueda de filtraciones queda sujeta a la política de privacidad de Have I Been Pwned. SoloKey no añade ningún
identificador tuyo.

## 5. Permisos que usa la app

| Permiso | Para qué |
|---|---|
| Huella, rostro o Windows Hello | Abrir la bóveda. Lo valida el sistema operativo; SoloKey nunca ve tu huella ni tu rostro |
| Cámara (Android) | Leer códigos QR (emparejar y TOTP). Las imágenes no se guardan ni se envían |
| Notificaciones | Recordatorios de cambio de contraseña y avisos de sincronización, generados en el dispositivo |
| Red | La sincronización en tu red local y la búsqueda de filtraciones |
| Autocompletar (Android) | Rellenar usuario y contraseña en otras apps, solo si eliges a SoloKey como servicio del sistema |

## 6. Menores de edad

SoloKey no recopila datos de nadie, incluidos menores de edad.

## 7. Cambios a este aviso

Los cambios se publican en este documento, con la fecha del encabezado actualizada.

## 8. Contacto

Preguntas sobre privacidad: abre un [issue en GitHub](https://github.com/EzequielAngel0/SoloKey/issues) (es público, no pongas
datos sensibles) o escribe por los datos de contacto del [perfil del desarrollador](https://github.com/EzequielAngel0).
