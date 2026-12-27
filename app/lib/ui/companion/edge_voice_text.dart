// Edge TTS 声音与语速的显示文案：设置页声音列表与朗读声音行共用。

import '../../l10n/l10n.dart';

String edgeVoiceName(L10n l10n, String id) => switch (id) {
  'zh-CN-XiaoyiNeural' => l10n.companionEdgeVoiceXiaoyi,
  'zh-CN-YunxiNeural' => l10n.companionEdgeVoiceYunxi,
  'zh-CN-YunyangNeural' => l10n.companionEdgeVoiceYunyang,
  'zh-CN-YunjianNeural' => l10n.companionEdgeVoiceYunjian,
  'zh-CN-YunxiaNeural' => l10n.companionEdgeVoiceYunxia,
  _ => l10n.companionEdgeVoiceXiaoxiao,
};

String edgeVoiceHint(L10n l10n, String id) => switch (id) {
  'zh-CN-XiaoyiNeural' => l10n.companionEdgeVoiceXiaoyiHint,
  'zh-CN-YunxiNeural' => l10n.companionEdgeVoiceYunxiHint,
  'zh-CN-YunyangNeural' => l10n.companionEdgeVoiceYunyangHint,
  'zh-CN-YunjianNeural' => l10n.companionEdgeVoiceYunjianHint,
  'zh-CN-YunxiaNeural' => l10n.companionEdgeVoiceYunxiaHint,
  _ => l10n.companionEdgeVoiceXiaoxiaoHint,
};

String edgeRateLabel(int percent) => switch (percent) {
  -20 => '0.8×',
  25 => '1.25×',
  50 => '1.5×',
  100 => '2.0×',
  _ => '1.0×',
};
