import 'package:flutter_test/flutter_test.dart';
import 'package:rankumi/core/cover_url.dart';

void main() {
  test('Bangumi 封面按宽度走 /r 缩放前缀', () {
    const url = 'https://lain.bgm.tv/pic/cover/l/ab/cd/253.jpg';
    expect(
      coverUrlForWidth(url, 200),
      'https://lain.bgm.tv/r/200/pic/cover/l/ab/cd/253.jpg',
    );
    expect(
      coverUrlForWidth(url, 96),
      'https://lain.bgm.tv/r/100/pic/cover/l/ab/cd/253.jpg',
    );
    expect(
      coverUrlForWidth(url, 600),
      'https://lain.bgm.tv/r/800/pic/cover/l/ab/cd/253.jpg',
    );
  });

  test('Bangumi 已有 /r 前缀时不重复叠加', () {
    const url = 'https://lain.bgm.tv/r/400/pic/cover/l/ab/cd/253.jpg';
    expect(
      coverUrlForWidth(url, 200),
      'https://lain.bgm.tv/r/200/pic/cover/l/ab/cd/253.jpg',
    );
  });

  test('B 站封面拼 @宽w.webp，并去掉旧后缀', () {
    const url =
        'https://i0.hdslb.com/bfs/bangumi/image/abc.png@1000w_1000h_1c.webp';
    expect(
      coverUrlForWidth(url, 240),
      'https://i0.hdslb.com/bfs/bangumi/image/abc.png@240w.webp',
    );
  });

  test('B 站 URL 带 query 时后缀插在 query 前', () {
    const url = 'https://i0.hdslb.com/bfs/bangumi/image/abc.png?x=1';
    expect(
      coverUrlForWidth(url, 120),
      'https://i0.hdslb.com/bfs/bangumi/image/abc.png@120w.webp?x=1',
    );
  });

  test('不认识的域名原样返回', () {
    const url = 'https://example.com/a.jpg';
    expect(coverUrlForWidth(url, 200), url);
  });
}
