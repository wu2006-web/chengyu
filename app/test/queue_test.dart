import 'package:flutter_test/flutter_test.dart';
import 'package:ziyouchengyu/core/queue.dart';

void main() {
  group('学习队列顺序', () {
    test('空队列没有下一条', () {
      expect(nextInQueue(const [], 1), isNull);
      expect(nextInQueue(null, 1), isNull);
    });

    test('当前项不在队列中则没有下一条', () {
      expect(nextInQueue(const [1, 2, 3], 9), isNull);
    });

    test('最后一项没有下一条', () {
      expect(nextInQueue(const [1, 2, 3], 3), isNull);
    });

    test('中间项的下一条正确', () {
      expect(nextInQueue(const [1, 2, 3], 1), 2);
      expect(nextInQueue(const [1, 2, 3], 2), 3);
    });

    test('单项队列没有下一条', () {
      expect(nextInQueue(const [7], 7), isNull);
    });

    test('位置序号从 1 开始', () {
      expect(positionInQueue(const [1, 2, 3], 1), 1);
      expect(positionInQueue(const [1, 2, 3], 3), 3);
      expect(positionInQueue(const [1, 2, 3], 9), isNull);
      expect(positionInQueue(null, 1), isNull);
    });
  });
}