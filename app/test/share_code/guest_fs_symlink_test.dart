// GuestFs resolves guest paths inside the rootfs only: a symlink/junction
// planted under root's skills/agents homes cannot read or delete host files.

import 'dart:io';

import 'package:dsh_app/share_code/guest_fs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a guest junction/symlink leaving rootfs is rejected and cannot delete host files', () async {
    final temp = Directory.systemTemp.createTempSync('guest-fs-link-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final root = Directory('${temp.path}/rootfs')..createSync();
    final outside = Directory('${temp.path}/outside')..createSync();
    final secret = File('${outside.path}/AGENTS.md')..writeAsStringSync('outside secret');
    Directory('${root.path}/root').createSync(recursive: true);

    final linkPath = '${root.path}/root/.agents';
    if (Platform.isWindows) {
      final result = Process.runSync('cmd', [
        '/c',
        'mklink',
        '/J',
        linkPath.replaceAll('/', r'\'),
        outside.path.replaceAll('/', r'\'),
      ]);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    } else {
      Link(linkPath).createSync(outside.path);
    }

    final fs = GuestFs(root);
    expect(() => fs.dir('/root/.agents'), throwsA(isA<FileSystemException>()));
    expect(() => fs.file('/root/.agents/AGENTS.md'), throwsA(isA<FileSystemException>()));
    expect(await fs.readImportedAgentsMd(), isNull);
    expect(await fs.readUserSkills(), isEmpty);
    await fs.deleteImportedAgentsMd();
    expect(secret.existsSync(), isTrue);
    expect(secret.readAsStringSync(), 'outside secret');

    if (!Platform.isWindows) {
      final fileLink = Link('${root.path}/root/.dsh/leak.txt');
      Directory('${root.path}/root/.dsh').createSync(recursive: true);
      fileLink.createSync(secret.path);
      expect(() => fs.file('/root/.dsh/leak.txt'), throwsA(isA<FileSystemException>()));
    }
  });

  test('dot segments stay inside the guest rootfs', () {
    final temp = Directory.systemTemp.createTempSync('guest-fs-dot-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final root = Directory('${temp.path}/rootfs')..createSync();
    final fs = GuestFs(root);
    final base = root.resolveSymbolicLinksSync().toLowerCase();
    final resolved = fs.file('/root/../root/./AGENTS.md').path.replaceAll('\\', '/').toLowerCase();
    expect(resolved, startsWith('$base/'.replaceAll('\\', '/').toLowerCase()));
    expect(resolved.endsWith('/root/agents.md'), isTrue);
  });
}
