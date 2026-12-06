import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:solokey/features/credentials/infrastructure/qr_image_decoder.dart';

void main() {
  group('decodeQrFromImageBytes', () {
    test('decodes an otpauth QR from a PNG fixture', () {
      // Fixture: un QR con este enlace (SHA-1, 6 digitos y 30 s).
      final bytes = File('test/fixtures/totp_qr.png').readAsBytesSync();

      final text = decodeQrFromImageBytes(bytes);

      expect(text, isNotNull, reason: 'the fixture QR should decode');
      // El enlace lo lee el nucleo (NUC-10, `importer::parse_link`); aqui solo el QR.
      expect(
        text,
        'otpauth://totp/SoloKey:tester@example.com?secret=JBSWY3DPEHPK3PXP'
        '&issuer=SoloKey&algorithm=SHA1&digits=6&period=30',
      );
    });

    test('returns null for an image that contains no QR code', () {
      final blank = img.Image(width: 200, height: 200);
      final png = img.encodePng(blank);

      expect(decodeQrFromImageBytes(png), isNull);
    });

    test('returns null for bytes that are not a decodable image', () {
      expect(
        decodeQrFromImageBytes(Uint8List.fromList([0, 1, 2, 3, 4, 5])),
        isNull,
      );
    });

    test('returns null for empty bytes', () {
      expect(decodeQrFromImageBytes(Uint8List(0)), isNull);
    });
  });
}
