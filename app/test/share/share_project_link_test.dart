// The fork's share cards and plugin share text point at this fork, not upstream.

import 'package:dsh_app/ui/share/share_content.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the default card link follows the fork repository', () {
    expect(dshGoProjectUrl, 'https://github.com/sctale/dsh-Go');
    expect(dshGoProjectUrl, isNot(contains('ccch1mneyyy')));
    const content = ShareContent(blocks: []);
    expect(content.link, dshGoProjectUrl);
  });
}
