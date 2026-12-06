#ifndef RUNNER_SCREEN_CLIP_H_
#define RUNNER_SCREEN_CLIP_H_

#include <flutter/binary_messenger.h>

// Captura de una region de la pantalla para leer un QR (pla-10, sustituye a screen_capturer).
// Canal "solokey/screen_clip":
//   begin()   abre el recorte de Windows (ms-screenclip) y devuelve el numero de secuencia del
//             portapapeles de antes.
//   poll(seq) si el portapapeles cambio y trae una imagen: la devuelve como BMP de 24 bits y VACIA
//             el portapapeles (la captura puede llevar un secreto). Si no: true mientras el recorte
//             siga en primer plano, false cuando ya se cerro.
void RegisterScreenClip(flutter::BinaryMessenger* messenger);

#endif  // RUNNER_SCREEN_CLIP_H_
