import 'package:flutter_test/flutter_test.dart';
import 'package:scan_anything/scan_anything.dart';

void main() {
  group('SecretDetector', () {
    test('detects 12-word and 24-word recovery phrases', () {
      const twelve =
          'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
      const twentyFour =
          'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon '
          'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon art';

      expect(SecretDetector.detect(twelve), DetectedSecretKind.recoveryPhrase);
      expect(
        SecretDetector.detect(twentyFour),
        DetectedSecretKind.recoveryPhrase,
      );
    });

    test('detects numbered recovery phrases', () {
      const numbered =
          '1. abandon 2. ability 3. able 4. about 5. above 6. absent '
          '7. absorb 8. abstract 9. absurd 10. abuse 11. access 12. accident';

      expect(
        SecretDetector.detect(numbered),
        DetectedSecretKind.recoveryPhrase,
      );
    });

    test('detects extended private keys', () {
      const xprv =
          'xprv9s21ZrQH143K3QTDL4LXw2F7HEK3wJUD2nW2nRk4stbPy6cq3jPPqjiChkVvvNKmPGJxWUtg6LnF5kejMRNNU3TGtRBeJgk33yuGBxrMPHi';
      const tprv =
          'tprv8ZgxMBicQKsPd7Uf69XL1XwhmjHopUGep8GuEiJDZmbQz6o58LninorQAfcKZWARbtRtfnLcJ5MQ2AtHcQJCCRUcMRvmDUjyEmNUWwx8UbK';

      expect(SecretDetector.detect(xprv), DetectedSecretKind.privateKey);
      expect(SecretDetector.detect(tprv), DetectedSecretKind.privateKey);
    });

    test('detects WIF private keys', () {
      const wifCompressed =
          'KwDiBf89QgGbjEhKnhXJuH7LrciVrZi3qYjgd9M7rFU73sVHnoWn';
      const wifTestnet = 'cMahea7zqjxrtgAbB7LSGbcQUr1uX1ojuat9jZodMN87JcbXMTcA';

      expect(
        SecretDetector.detect(wifCompressed),
        DetectedSecretKind.privateKey,
      );
      expect(SecretDetector.detect(wifTestnet), DetectedSecretKind.privateKey);
    });

    test('does not flag public keys, addresses, or regular sentences', () {
      const xpub =
          'xpub661MyMwAqRbcFtXgS5sYJABqqG9YLmC4Q1Rdap9gSE8NqtwybGhePY2gZ29ESFjqJoCu1Rupje8YtGqsefD265TMg7usUDFdp6W1EGMcet8';
      expect(SecretDetector.detect(xpub), isNull);
      expect(
        SecretDetector.detect('bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh'),
        isNull,
      );
      expect(
        SecretDetector.detect('ssl://electrum.bullbitcoin.com:50002'),
        isNull,
      );
      expect(SecretDetector.detect('hello world'), isNull);
    });
  });
}
