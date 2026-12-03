import '../models/anime_ref.dart';

/// 标题归一化与跨源匹配。
///
/// Bangumi 的 name_cn 和 B 站标题经常只差季数、剧场版后缀、全半角或标点，
/// 只有归一化后的完整标题相同才自动匹配；模糊标题交给用户确认。
class TitleMatcher {
  static String normalize(String input) {
    var text = input.toLowerCase();
    // 全角转半角
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      if (rune >= 0xFF01 && rune <= 0xFF5E) {
        buffer.writeCharCode(rune - 0xFEE0);
      } else if (rune == 0x3000) {
        buffer.write(' ');
      } else {
        buffer.writeCharCode(rune);
      }
    }
    text = buffer.toString();

    text = text.replaceAll(RegExp(r'<[^>]*>'), '');
    // 标点与空白
    text = text.replaceAll(RegExp(r'''[\s\-_:：·・,，.。!！?？/\\|~～"“”'‘’]'''), '');
    return text;
  }

  static bool isLikelySame(String a, String b) {
    final na = normalize(a);
    final nb = normalize(b);
    if (na.isEmpty || nb.isEmpty) return false;
    if (na == nb) return true;
    // 季数、年份、剧场版等区分信息必须保留；模糊候选不自动关联。
    return false;
  }

  static AnimeRef? findMatch(AnimeRef target, Iterable<AnimeRef> candidates) {
    final targetTitles = [
      target.title,
      if (target.titleCn != null) target.titleCn!,
      ...target.aliases,
    ];
    AnimeRef? best;
    for (final candidate in candidates) {
      if (identical(candidate, target)) continue;
      final candidateTitles = [
        candidate.title,
        if (candidate.titleCn != null) candidate.titleCn!,
        ...candidate.aliases,
      ];
      for (final a in targetTitles) {
        for (final b in candidateTitles) {
          if (isLikelySame(a, b)) {
            // 已经有 Bangumi 关联的优先
            if (candidate.bangumiId != null) return candidate;
            best ??= candidate;
          }
        }
      }
    }
    return best;
  }
}
