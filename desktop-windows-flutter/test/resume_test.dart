// SPDX-License-Identifier: GPL-3.0-only
import 'package:flutter_test/flutter_test.dart';
import 'package:hgtv_windows/models.dart';

/// 首页「继续观看」只取本机历史里最近的一条，文案要能直接回答「哪部、第几集、看到哪」。
/// 这些断言守住四件事：按更新时间取、集号从 1 开始、已看完指向下一集、空历史不占位。
WatchRecord _record(
  int id,
  int updatedAt, {
  bool completed = false,
  double position = 0,
  double duration = 300,
  String? episodeId,
  int? index,
}) => WatchRecord(
  series: Series(id: '$id', title: '第 $id 部'),
  episodeId: episodeId ?? '$id-1',
  episodeIndex: index ?? id,
  position: position,
  duration: duration,
  completed: completed,
  updatedAt: updatedAt,
);

void main() {
  test('账户历史按云端集号定位，ID 不同也能兜底', () {
    // 官网分集 ID 与云端 episodeID 常不一致，卡片显示了正确集数，详情也要落到同一集。
    final target = resumeTarget(
      ['v1', 'v2', 'v3', 'v4'],
      cloud: CloudEntry(
        series: Series(id: '7', title: '剧'),
        episodeId: 'cloud-old-id',
        episodeIndex: 2,
        position: 45,
        duration: 90,
      ),
      // 本机记录更新，也不该盖掉「明确点账户历史」这条云端记录。
      local: _record(7, 9000, position: 12, duration: 300),
    );
    expect(target.index, 2);
    expect(target.position, 45);
  });

  test('账户历史云端 ID 命中时优先按 ID 定位，忽略 episodeIndex', () {
    final target = resumeTarget(
      ['v1', 'v2', 'v3'],
      cloud: CloudEntry(
        series: Series(id: '7', title: '剧'),
        episodeId: 'v1',
        episodeIndex: 2, // 故意与 ID 冲突，ID 命中时以 ID 为准
        position: 30,
        duration: 90,
      ),
    );
    expect(target.index, 0);
    expect(target.position, 30);
  });

  test('账户历史显示看完时指向下一集，且不带入旧进度', () {
    final target = resumeTarget(
      ['v1', 'v2', 'v3'],
      cloud: CloudEntry(
        series: Series(id: '7', title: '剧'),
        episodeId: 'v2',
        episodeIndex: 1,
        position: 90,
        duration: 90,
      ),
    );
    expect(target.index, 2);
    expect(target.position, 0);
  });

  test('没有账户历史时仍用本机记录', () {
    final target = resumeTarget(
      ['7-1', '7-2'],
      local: _record(7, 100, episodeId: '7-2', index: 1, position: 65),
    );
    expect(target.index, 1);
    expect(target.position, 65);
  });

  test('云端集号越界时退回本机记录，而不是停在第 1 集', () {
    final target = resumeTarget(
      ['7-1', '7-2'],
      cloud: CloudEntry(
        series: Series(id: '7', title: '剧'),
        episodeId: 'unknown',
        episodeIndex: 99,
        position: 45,
        duration: 90,
      ),
      local: _record(7, 100, episodeId: '7-2', index: 1, position: 20),
    );
    expect(target.index, 1);
    expect(target.position, 20);
  });

  test('按更新时间取最近一条，不依赖写入顺序', () {
    final latest = latestHistory([
      _record(1, 1000, position: 65),
      _record(2, 9000, position: 125),
      _record(3, 5000, position: 30),
    ]);
    expect(latest, isNotNull);
    expect(latest!.series.title, '第 2 部');
    expect(latest.resumeWhere, '第 3 集 · 02:05');
  });

  test('整集看完时指向下一集，而不是停在 00:00', () {
    final latest = latestHistory([
      _record(1, 100, completed: true, position: 300, duration: 300),
    ]);
    expect(latest!.resumeWhere, '接着看下一集');
    expect(latest.label, '第 2 集 · 已看完');
  });

  test('没有记录时返回 null，首页不显示入口', () {
    expect(latestHistory(const []), isNull);
  });

  test('旧数据没有更新时间时退回第一条', () {
    final latest = latestHistory([_record(1, 0, position: 10), _record(2, 0, position: 20)]);
    expect(latest!.series.title, '第 1 部');
  });

  test('进度按总时长换算并夹在 0..1', () {
    expect(_record(1, 1, position: 150, duration: 300).progress, 0.5);
    expect(_record(1, 1, position: 400, duration: 300).progress, 1.0);
    expect(_record(1, 1, position: 10, duration: 0).progress, 0.0);
  });

  test('位置异常时不写出负时间', () {
    expect(_record(1, 1, position: -5).clock, '00:00');
  });
}
