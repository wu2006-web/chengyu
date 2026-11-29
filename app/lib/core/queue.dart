/// 学习队列的顺序计算（纯函数，便于单元测试）。
library;

/// 返回队列中 [currentId] 的下一项 id。
///
/// - [queue] 为空或为 null 时返回 null
/// - [currentId] 不在队列中时返回 null
/// - [currentId] 已是最后一项时返回 null
int? nextInQueue(List<int>? queue, int currentId) {
  if (queue == null || queue.isEmpty) return null;
  final idx = queue.indexOf(currentId);
  if (idx < 0 || idx + 1 >= queue.length) return null;
  return queue[idx + 1];
}

/// 队列中 [currentId] 的下一项序号（从 1 开始），用于显示「第 3 / 8 条」。
///
/// 当前项在队列中的位置 + 1；不在队列中返回 null。
int? positionInQueue(List<int>? queue, int currentId) {
  if (queue == null) return null;
  final idx = queue.indexOf(currentId);
  if (idx < 0) return null;
  return idx + 1;
}