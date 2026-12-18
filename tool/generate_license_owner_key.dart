import 'dart:convert';
import 'dart:io';

import 'package:nfc_attendance/features/license/domain/license_crypto.dart';

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln(
      'Usage: dart run tool/generate_license_owner_key.dart <private-key-file>',
    );
    exitCode = 64;
    return;
  }
  final File output = File(args.single);
  if (output.existsSync()) {
    stderr.writeln('Refusing to overwrite an existing owner key.');
    exitCode = 73;
    return;
  }
  final P256KeyPair pair = LicenseCrypto.generateKeyPair();
  output.writeAsStringSync(
    'NFCA_OWNER_P256_V1.${base64Url.encode(pair.privateKey).replaceAll('=', '')}\n',
    flush: true,
  );
  stdout.writeln(
    'OWNER_PUBLIC_KEY=${base64Url.encode(pair.publicKey).replaceAll('=', '')}',
  );
  stdout.writeln(
    'Keep the private key offline and never include it in the app.',
  );
}
