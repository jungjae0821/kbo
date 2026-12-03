import 'package:flutter/material.dart';

import '../state/labels.dart';
import '../state/record_book.dart';
import '../theme/kbo_theme.dart';
import '../widgets/frame.dart';

/// 사용 안내: 게임 방법, 채점, 경기 규칙, 기록 저장, 데이터 출처.
/// 홈 띠 오른쪽의 안내 버튼으로 들어온다.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppFrame(
      band: const BandTitle(title: '사용 안내', back: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 16),
        children: const [
          _Section(
            title: '게임 방법',
            child: _Steps([
              '시뮬레이션 시작을 누르고 원정팀과 홈팀을 고릅니다. 같은 팀끼리는 대결할 수 없습니다.',
              '선발투수, 불펜, 라인업을 확인합니다. 바꾸지 않으면 시즌 기록으로 짠 기본값으로 나갑니다.',
              '이길 팀을 골라 예측을 확정합니다. 확정한 뒤에는 바꿀 수 없습니다. 예측 없이 경기만 돌려볼 수도 있습니다.',
              '경기는 한 타석씩 진행됩니다. 예측한 팀은 타석 사이에 투수 교체와 대타를 할 수 있습니다.',
              '경기가 끝나면 적중 여부와 받은 점수를 확인합니다.',
            ]),
          ),
          _Section(
            title: '채점',
            child: _Pairs([
              ('적중', '+${RecordBook.pointsPerHit}점'),
              ('빗나감', '0점, 연속 적중이 끊깁니다'),
              ('무승부', '0점, 적중률 계산에서 빠지고 연속 적중은 이어집니다'),
              ('돌려보기', '경기 결과만 기록에 남고 점수·적중률에는 들어가지 않습니다'),
            ]),
          ),
          _Section(
            title: '경기 규칙',
            child: _Paragraphs([
              '2026 KBO 정규시즌 팀·선수 기록으로 타석마다 결과 확률을 계산합니다. 실제 경기를 다시 보여 주는 것이 아니라 새로운 가상 경기를 만듭니다.',
              '9회까지 진행하고, 동점이면 최대 11회까지 연장한 뒤에도 동점이면 무승부입니다.',
              '결과는 게임 안의 결과이며 실제 경기의 승패를 예측하는 수치가 아닙니다.',
            ]),
          ),
          _Section(
            title: '기록 저장',
            child: _Paragraphs([
              '개인 기록과 진행 중인 경기는 이 기기에만 저장됩니다. 앱을 다시 켜면 홈에서 멈춘 경기를 이어할 수 있습니다.',
              '앱을 삭제하거나 앱 데이터를 지우면 기록도 함께 사라지며 되살릴 수 없습니다.',
            ]),
          ),
          _Section(
            title: '데이터 출처',
            child: _Pairs([
              ('경기 기록', 'KBO 공식 기록(2026 정규시즌)과 Sportradar API 수집 데이터를 대조해 만들었습니다'),
              ('선수 사진', 'KBO 공식 사이트'),
              ('팀 엠블럼', '각 구단. 권리는 해당 구단에 있습니다'),
            ]),
          ),
          _Section(
            title: '알림',
            child: _Paragraphs([
              '이 앱은 수업 과제로 만든 비상업 프로젝트이며 KBO 및 각 구단과 관계가 없습니다.',
            ]),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(title, padding: const EdgeInsets.fromLTRB(8, 4, 8, 6)),
          Panel(child: child),
        ],
      ),
    );
  }
}

/// 번호 붙은 단계.
class _Steps extends StatelessWidget {
  const _Steps(this.items);

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme.bodyMedium!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in items.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 24, child: Text('${i + 1}', style: text.copyWith(color: k.inkSub, fontWeight: FontWeight.w700))),
                Expanded(child: Text(keepAll(s), style: text)),
              ],
            ),
          ),
      ],
    );
  }
}

/// 왼쪽 고정 폭 이름 + 오른쪽 설명.
class _Pairs extends StatelessWidget {
  const _Pairs(this.items);

  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    final k = context.kbo;
    final text = Theme.of(context).textTheme.bodyMedium!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (label, value)) in items.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 76,
                  child: Text(label, style: text.copyWith(color: k.inkSub, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Expanded(child: Text(keepAll(value), style: text)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Paragraphs extends StatelessWidget {
  const _Paragraphs(this.items);

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.bodyMedium!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in items.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Text(keepAll(s), style: text),
          ),
      ],
    );
  }
}
